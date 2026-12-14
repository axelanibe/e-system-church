-- Migration 060 — enseignements audio (lot 9), 13 décembre 2026.
-- Idempotente. Locale seulement, ne pas appliquer sans le mot
-- d'Axel nommant la base et le contrôle.
--
-- Les enseignements audio vivent dans `predications` (module 9).
-- Le fichier audio lui-même va dans Cloudflare R2 (stockage objet
-- durable), jamais en base. La ligne garde la clé de stockage, le
-- type, la taille et la durée. Le statut porte la modération :
-- en_attente (publié par un responsable, à approuver), publie
-- (visible des membres), retire (masqué, fichier gardé).
-- Les prédications anciennes, en URL externe, restent publie.
ALTER TABLE predications ADD COLUMN IF NOT EXISTS audio_cle_stockage TEXT;
ALTER TABLE predications ADD COLUMN IF NOT EXISTS audio_mime TEXT;
ALTER TABLE predications ADD COLUMN IF NOT EXISTS audio_taille_octets BIGINT
  CHECK (audio_taille_octets IS NULL OR audio_taille_octets > 0);
ALTER TABLE predications ADD COLUMN IF NOT EXISTS duree_secondes INT
  CHECK (duree_secondes IS NULL OR duree_secondes > 0);
ALTER TABLE predications ADD COLUMN IF NOT EXISTS statut TEXT NOT NULL DEFAULT 'publie'
  CHECK (statut IN ('en_attente', 'publie', 'retire'));
ALTER TABLE predications ADD COLUMN IF NOT EXISTS publie_par UUID
  REFERENCES users (id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_predications_audio_statut
  ON predications (church_id, statut, date_predication DESC);

-- Espace enseignements, modèle validé par Axel le 13 décembre 2026.
-- Base 2 Go en pool partagé, église mère et toutes ses annexes.
-- Packs supplémentaires 5, 10 et 25 Go, portés par la mère,
-- cumulables, actifs jusqu'à leur expiration. Limite par annexe
-- optionnelle, posée par l'admin de la mère, jamais par l'annexe.
-- Prix des packs par pays et devise de la mère, dans une grille
-- configurée par la plateforme. Aucun prix semé ici, aucun prix
-- inventé. Grille absente, l'application affiche prix à configurer.
CREATE TABLE IF NOT EXISTS enseignements_audio_packs (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    taille_go       INT NOT NULL CHECK (taille_go IN (5, 10, 25)),
    statut          TEXT NOT NULL DEFAULT 'en_attente_paiement'
                    CHECK (statut IN ('en_attente_paiement', 'actif',
                                      'expire', 'annule')),
    origine         TEXT NOT NULL DEFAULT 'paiement'
                    CHECK (origine IN ('inscription', 'paiement')),
    prix_montant    NUMERIC(14, 2) CHECK (prix_montant IS NULL OR prix_montant >= 0),
    prix_devise     TEXT,
    pays            TEXT,
    -- Total figé au moment du paiement seulement. Prix, taux et
    -- devise du paiement sont copiés ici et ne bougent plus.
    -- Changer de pack après exige un nouveau paiement.
    taux_change     NUMERIC(18, 8) CHECK (taux_change IS NULL OR taux_change > 0),
    total_fige_montant NUMERIC(14, 2)
                    CHECK (total_fige_montant IS NULL OR total_fige_montant >= 0),
    total_fige_devise  TEXT,
    paye_le         TIMESTAMPTZ,
    date_debut      DATE NOT NULL DEFAULT CURRENT_DATE,
    date_expiration DATE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_enseignements_audio_packs_church
  ON enseignements_audio_packs (church_id, statut);

CREATE TABLE IF NOT EXISTS enseignements_audio_grille_prix (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    pays         TEXT NOT NULL,
    devise       TEXT NOT NULL,
    taille_go    INT NOT NULL CHECK (taille_go IN (5, 10, 25)),
    montant      NUMERIC(14, 2) NOT NULL CHECK (montant >= 0),
    actif        BOOLEAN NOT NULL DEFAULT true,
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (pays, devise, taille_go)
);

CREATE TABLE IF NOT EXISTS enseignements_audio_limites (
    church_id     UUID PRIMARY KEY REFERENCES churches (id) ON DELETE CASCADE,
    limite_octets BIGINT NOT NULL CHECK (limite_octets > 0),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
