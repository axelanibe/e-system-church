// Mise à jour forcée du site web : l'ancien service worker Flutter
// ne doit plus servir l'ancien écran après un déploiement.
// La session locale et le service worker notifications sont gardés.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const racine = new URL('..', import.meta.url);
const scriptApp = readFileSync(new URL('app/web/mise_a_jour.js', racine), 'utf8');
const scriptSite = readFileSync(new URL('website/mise_a_jour.js', racine), 'utf8');
assert.equal(scriptApp, scriptSite, 'copies app et website identiques');
assert.ok(!scriptApp.includes('localStorage'), 'session locale jamais touchée');

for (const chemin of ['app/web/index.html', 'website/app/index.html']) {
  const html = readFileSync(new URL(chemin, racine), 'utf8');
  assert.ok(html.includes('src="mise_a_jour.js"'), `${chemin} charge mise_a_jour.js`);
  assert.ok(
    !html.includes('src="flutter_bootstrap.js"'),
    `${chemin} ne charge plus le bootstrap en direct`,
  );
}

async function simuler({ ancienCache, dejaRecharge }) {
  const evenements = [];
  const session = new Map(dejaRecharge ? [['esc_maj_cache', '1']] : []);
  const contexte = {
    navigator: {
      serviceWorker: {
        getRegistrations: async () => (!ancienCache ? [] : [
          {
            active: { scriptURL: 'https://exemple/flutter_service_worker.js?v=ancien' },
            unregister: async () => evenements.push('flutter-desinscrit'),
          },
          {
            active: { scriptURL: 'https://exemple/firebase-messaging-sw.js' },
            unregister: async () => evenements.push('firebase-desinscrit'),
          },
        ]),
      },
    },
    window: {
      caches: {
        keys: async () => (ancienCache ? ['flutter-app-cache', 'autre-cache'] : []),
        delete: async (nom) => evenements.push(`cache-supprime:${nom}`),
      },
      location: { reload: () => evenements.push('recharge') },
    },
    caches: undefined,
    sessionStorage: {
      getItem: (cle) => session.get(cle) ?? null,
      setItem: (cle, valeur) => session.set(cle, valeur),
    },
    document: {
      createElement: () => ({}),
      body: { appendChild: (s) => evenements.push(`charge:${s.src}`) },
    },
  };
  contexte.caches = contexte.window.caches;
  vm.createContext(contexte);
  vm.runInContext(scriptApp, contexte);
  await new Promise((r) => setTimeout(r, 20));
  return evenements;
}

// Ancien cache présent, premier passage : nettoyage puis un rechargement.
let evenements = await simuler({ ancienCache: true, dejaRecharge: false });
assert.ok(evenements.includes('flutter-desinscrit'), 'service worker Flutter désinscrit');
assert.ok(!evenements.includes('firebase-desinscrit'), 'notifications gardées');
assert.ok(evenements.includes('cache-supprime:flutter-app-cache'), 'cache Flutter vidé');
assert.ok(!evenements.includes('cache-supprime:autre-cache'), 'autres caches gardés');
assert.ok(evenements.includes('recharge'), 'rechargement unique');
assert.ok(!evenements.includes('charge:flutter_bootstrap.js'), 'bootstrap après rechargement');

// Après rechargement : bootstrap chargé, aucun second rechargement.
evenements = await simuler({ ancienCache: true, dejaRecharge: true });
assert.ok(!evenements.includes('recharge'), 'pas de boucle de rechargement');
assert.ok(evenements.includes('charge:flutter_bootstrap.js'), 'bootstrap chargé');

// Aucun ancien cache : chargement direct, aucun rechargement.
evenements = await simuler({ ancienCache: false, dejaRecharge: false });
assert.ok(!evenements.includes('recharge'), 'aucun rechargement inutile');
assert.ok(evenements.includes('charge:flutter_bootstrap.js'), 'chargement direct');

console.log('test-mise-a-jour-web : OK');
