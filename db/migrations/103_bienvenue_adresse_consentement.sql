-- Migration 103, Bienvenue église lot 1, 20 décembre 2026.
-- Adresse, consentement annuaire, revendication fiche map, qualité,
-- WhatsApp église consenti. Aucun annuaire public dans ce lot.
-- Masqué par défaut. Tutelle décide seule sa visibilité.
-- Coordonnées existantes migration 091 réutilisées. Idempotente.

ALTER TABLE churches ADD COLUMN IF NOT EXISTS annuaire_visibilite TEXT
    NOT NULL DEFAULT 'masque'
    CHECK (annuaire_visibilite IN ('masque', 'approximatif', 'exact'));
ALTER TABLE churches ADD COLUMN IF NOT EXISTS bienvenue_active BOOLEAN
    NOT NULL DEFAULT FALSE;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS bienvenue_rayon_metres INTEGER
    NOT NULL DEFAULT 150 CHECK (bienvenue_rayon_metres BETWEEN 50 AND 500);
ALTER TABLE churches ADD COLUMN IF NOT EXISTS annuaire_visibilite_demandee TEXT
    CHECK (annuaire_visibilite_demandee IS NULL OR annuaire_visibilite_demandee IN
        ('masque', 'approximatif', 'exact'));
ALTER TABLE churches ADD COLUMN IF NOT EXISTS annuaire_consentement_at TIMESTAMPTZ;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS annuaire_consentement_par UUID
    REFERENCES users (id) ON DELETE SET NULL;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_source TEXT
    CHECK (adresse_source IS NULL OR adresse_source IN
        ('manuel', 'localise_moi', 'lien_map'));
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_precision_metres INTEGER
    CHECK (adresse_precision_metres IS NULL
           OR adresse_precision_metres BETWEEN 1 AND 100000);
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_lien_map TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_place_id TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_revendication_statut TEXT
    NOT NULL DEFAULT 'non_demandee'
    CHECK (adresse_revendication_statut IN
        ('non_demandee', 'en_attente', 'verifiee', 'refusee'));
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_revendication_at TIMESTAMPTZ;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_revendication_par UUID
    REFERENCES users (id) ON DELETE SET NULL;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS whatsapp_numero TEXT
    CHECK (whatsapp_numero IS NULL OR whatsapp_numero ~ '^[1-9][0-9]{7,14}$');
ALTER TABLE churches ADD COLUMN IF NOT EXISTS whatsapp_consentement BOOLEAN
    NOT NULL DEFAULT FALSE;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS whatsapp_consentement_at TIMESTAMPTZ;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS whatsapp_consentement_par UUID
    REFERENCES users (id) ON DELETE SET NULL;

-- Une fiche map revendiquée vérifiée ne peut appartenir à deux églises.
CREATE UNIQUE INDEX IF NOT EXISTS idx_churches_adresse_place_id_verifie
    ON churches (adresse_place_id)
    WHERE adresse_place_id IS NOT NULL
      AND adresse_revendication_statut = 'verifiee';
CREATE INDEX IF NOT EXISTS idx_churches_annuaire_visibilite
    ON churches (annuaire_visibilite)
    WHERE annuaire_visibilite <> 'masque';
