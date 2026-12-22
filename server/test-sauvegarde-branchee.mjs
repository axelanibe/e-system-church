// Données fictives. Aucun appel Google, aucune base réelle.
process.env.PAYMENT_SECRETS_KEY = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
process.env.JWT_SECRET = 'secret-test-sauvegarde-branchee';
const { sauvegardeAutomatiqueDue, minutesLocalesFuseau } = await import('./dist/routes/confiance.js');
const { creerEnveloppeDrive, lireEnveloppeDrive, verifierEnveloppeDrive, MESSAGE_DRIVE_NON_CONFIGURE } = await import('./dist/routes/drive.js');
const { encryptSecret } = await import('./dist/paiements_crypto.js');
const { createHash } = await import('node:crypto');
let echecs = 0;
const verifier = (nom, ok) => { console.log(`${ok ? 'OK' : 'ECHEC'} ${nom}`); if (!ok) echecs++; };
// 05:30 UTC = 00:30 Toronto hiver, 05:30 Abidjan.
const maintenant = new Date('2026-12-22T05:30:00Z');
verifier('fuseau Toronto', minutesLocalesFuseau(maintenant, 'America/Toronto') === 30);
verifier('fuseau Abidjan', minutesLocalesFuseau(maintenant, 'Africa/Abidjan') === 330);
verifier('due Abidjan', sauvegardeAutomatiqueDue({ frequence:'quotidienne', heure:'05:00', fuseau:'Africa/Abidjan', derniere:new Date('2026-12-20T00:00:00Z'), maintenant }));
verifier('pas due Toronto avant heure', !sauvegardeAutomatiqueDue({ frequence:'quotidienne', heure:'05:00', fuseau:'America/Toronto', derniere:new Date('2026-12-21T00:00:00Z'), maintenant }));
verifier('rattrapage après période plus jour', sauvegardeAutomatiqueDue({ frequence:'quotidienne', heure:'23:00', fuseau:'America/Toronto', derniere:new Date('2026-12-18T00:00:00Z'), maintenant }));
verifier('jamais non due', !sauvegardeAutomatiqueDue({ frequence:'jamais', heure:'00:00', fuseau:'Africa/Abidjan', derniere:null, maintenant }));
const clair = JSON.stringify({ churches:[{id:'eglise-fictive'}], members:[] });
const chiffre = encryptSecret(clair);
const enveloppe = lireEnveloppeDrive(creerEnveloppeDrive({
  type:'eglise', proprietaire_id:'eglise-fictive', sauvegarde_id:'00000000-0000-4000-8000-000000000001',
  created_at:maintenant.toISOString(), taille_octets:Buffer.byteLength(clair),
  empreinte:createHash('sha256').update(clair).digest('hex'), nb_tables:2,
  tables:['churches','members'], contenu_chiffre:chiffre.valeur_chiffree, iv:chiffre.iv, tag:chiffre.tag,
}));
verifier('enveloppe export import empreinte', verifierEnveloppeDrive(enveloppe) === clair);
let corrompue = false;
try { verifierEnveloppeDrive({ ...enveloppe, empreinte:'0'.repeat(64) }); } catch { corrompue = true; }
verifier('empreinte corrompue refusée', corrompue);
verifier('statut Drive clair', MESSAGE_DRIVE_NON_CONFIGURE.includes('non branché') && MESSAGE_DRIVE_NON_CONFIGURE.includes('locale disponible'));
if (echecs) process.exit(1);
