-- Migration 072, code fidèle aléatoire, 15 décembre 2026.
-- Lot 1 sécurité. Rotation des codes fidèles prévisibles.
-- Ancien modèle dérivé du tutelle, ESC-F- plus chiffres seulement.
-- Nouveau modèle aléatoire indépendant, six caractères, lettre en tête.
-- Idempotente, aucun code aléatoire existant touché.
DO $$
DECLARE
  r RECORD;
  candidat TEXT;
  alphabet CONSTANT TEXT := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  lettres CONSTANT TEXT := 'ABCDEFGHJKMNPQRSTUVWXYZ';
BEGIN
  FOR r IN
    SELECT id FROM churches
     WHERE code_fidele ~ '^ESC-F-[0-9]+$'
  LOOP
    LOOP
      candidat := 'ESC-F-' ||
        substr(lettres, 1 + floor(random() * length(lettres))::int, 1) ||
        (SELECT string_agg(
                  substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1),
                  '')
           FROM generate_series(1, 5));
      EXIT WHEN NOT EXISTS (
        SELECT 1 FROM churches
         WHERE upper(code_fidele) = candidat
            OR upper(code) = candidat
      );
    END LOOP;
    UPDATE churches SET code_fidele = candidat WHERE id = r.id;
  END LOOP;
END $$;
