// Mise à jour forcée du site web.
//
// Cause corrigée : l'ancien service worker Flutter servait
// flutter_bootstrap.js et main.dart.js depuis son cache (cacheFirst).
// Le bootstrap en cache référençait l'ancienne version du service
// worker, donc le navigateur ne cherchait jamais la nouvelle version
// et l'ancien écran restait affiché après un déploiement.
//
// Ici, avant de charger Flutter, on désinscrit uniquement le service
// worker Flutter et on vide uniquement ses caches. Le stockage local
// (session connectée) et la route dans l'URL ne sont pas touchés.
// Le service worker de notifications (firebase-messaging-sw.js)
// est gardé intact.
(function () {
  function chargerBootstrap() {
    var script = document.createElement('script');
    script.src = 'flutter_bootstrap.js';
    script.async = true;
    document.body.appendChild(script);
  }

  async function nettoyerAncienCache() {
    var nettoye = false;
    if ('serviceWorker' in navigator) {
      var inscriptions = await navigator.serviceWorker.getRegistrations();
      for (var i = 0; i < inscriptions.length; i++) {
        var inscription = inscriptions[i];
        var travailleur =
          inscription.active || inscription.waiting || inscription.installing;
        var url = travailleur ? travailleur.scriptURL : '';
        if (url.indexOf('flutter_service_worker.js') !== -1) {
          await inscription.unregister();
          nettoye = true;
        }
      }
    }
    if ('caches' in window) {
      var noms = await caches.keys();
      for (var j = 0; j < noms.length; j++) {
        if (noms[j].indexOf('flutter') === 0) {
          await caches.delete(noms[j]);
          nettoye = true;
        }
      }
    }
    return nettoye;
  }

  nettoyerAncienCache()
    .then(function (nettoye) {
      // Un seul rechargement, seulement si un ancien cache existait.
      // Le rechargement garde l'URL complète, route comprise, et la
      // session stockée localement reste connectée.
      if (nettoye && !sessionStorage.getItem('esc_maj_cache')) {
        sessionStorage.setItem('esc_maj_cache', '1');
        window.location.reload();
        return;
      }
      chargerBootstrap();
    })
    .catch(function () {
      chargerBootstrap();
    });
})();
