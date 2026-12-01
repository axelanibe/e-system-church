-- 048_drive_connexions.sql — Synchronisation Google Drive (tranche T7,
-- maquette admin ESC, 30 novembre 2026).
--
-- Chaque église connecte son propre compte Google (OAuth, portée
-- `drive.file` seulement : uniquement les fichiers créés par
-- l'application). Le serveur envoie sur ce Drive la sauvegarde
-- chiffrée (envoi manuel par sauvegarde, et automatique à chaque
-- sauvegarde programmée si Drive est connecté).
--
-- Le jeton de rafraîchissement est chiffré AES-256-GCM avec la clé
-- serveur existante (PAYMENT_SECRETS_KEY), par le même mécanisme que
-- les clés marchandes (`server/src/paiements_crypto.ts`) : colonnes
-- valeur chiffrée / IV / tag, jamais le jeton en clair.
--
-- Aucun identifiant Google n'est stocké ici : l'identifiant client et
-- le secret OAuth sont créés dans Google Cloud et saisis par la
-- structure dans Render (GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET),
-- jamais en base ni dans le code.
--
-- Idempotente (IF NOT EXISTS). Miroir : aucune, le schéma initial ne
-- reflète pas les migrations (voir db/migrations/README.md).

CREATE TABLE IF NOT EXISTS drive_connexions (
  church_id UUID PRIMARY KEY REFERENCES churches(id) ON DELETE CASCADE,
  jeton_chiffre TEXT NOT NULL,
  jeton_iv TEXT NOT NULL,
  jeton_tag TEXT NOT NULL,
  email_compte TEXT NOT NULL,
  dossier_id TEXT,
  connecte_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  derniere_synchro_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
