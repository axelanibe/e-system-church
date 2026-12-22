-- Migration 113 — secret de sortie enfant + limitation des essais
-- (tranche sécurité 1 du 20/12/2026, audit défensif run-2).
-- Le code enfant KIDS-XXXX et le matricule parent sont des identifiants,
-- pas des secrets : la sortie exige désormais un secret aléatoire généré
-- par le serveur à l'arrivée, remis au parent par le personnel, stocké
-- uniquement sous forme de hachage SHA-256. Les essais de sortie ratés
-- sont comptés ; au 5e, la sortie est verrouillée 15 minutes.
-- Idempotent : rejouable sans effet.
ALTER TABLE checkins_enfants
  ADD COLUMN IF NOT EXISTS secret_sortie_hash TEXT,
  ADD COLUMN IF NOT EXISTS essais_sortie INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS verrou_sortie_jusqua TIMESTAMPTZ;
