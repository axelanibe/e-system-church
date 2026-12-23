-- Migration 117, carte géocodage Bienvenue, 22 décembre 2026.
-- Provenance, confiance, précisions séparées, épingle confirmée admin.
-- Place ID conservable, coordonnées confirmées provenance séparée.

ALTER TABLE churches
  ADD COLUMN IF NOT EXISTS adresse_fournisseur TEXT
    CHECK (adresse_fournisseur IS NULL OR adresse_fournisseur IN
      ('google_places', 'google_geocoding', 'openstreetmap', 'manuel')),
  ADD COLUMN IF NOT EXISTS adresse_confiance TEXT
    CHECK (adresse_confiance IS NULL OR adresse_confiance IN
      ('exact', 'probable', 'secteur')),
  ADD COLUMN IF NOT EXISTS adresse_precision_gps_metres INTEGER
    CHECK (adresse_precision_gps_metres IS NULL
      OR adresse_precision_gps_metres BETWEEN 1 AND 100000),
  ADD COLUMN IF NOT EXISTS adresse_precision_fournisseur_metres INTEGER
    CHECK (adresse_precision_fournisseur_metres IS NULL
      OR adresse_precision_fournisseur_metres BETWEEN 1 AND 100000),
  ADD COLUMN IF NOT EXISTS adresse_confirmee_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS adresse_confirmee_par UUID
    REFERENCES users (id) ON DELETE SET NULL;

-- Ancienne précision Localise-moi devient précision GPS séparée.
UPDATE churches
   SET adresse_precision_gps_metres = adresse_precision_metres
 WHERE adresse_precision_gps_metres IS NULL
   AND adresse_source = 'localise_moi'
   AND adresse_precision_metres IS NOT NULL;

ALTER TABLE churches DROP CONSTRAINT IF EXISTS churches_adresse_source_check;
ALTER TABLE churches ADD CONSTRAINT churches_adresse_source_check
  CHECK (adresse_source IS NULL OR adresse_source IN
    ('manuel', 'localise_moi', 'lien_map', 'google_places',
     'google_geocoding'));
