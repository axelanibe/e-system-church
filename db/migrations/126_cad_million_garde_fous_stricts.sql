-- Canada CAD et garde-fous stricts, décisions Axel 26 décembre 2026.
-- Prix CAD taxes en sus. Million dès 8 000 000 FCFA ou 20 000 CAD,
-- seuils exposés par le serveur sur le plan Sur mesure.
-- Aucune donnée réelle supprimée, existants gardés.

ALTER TABLE plans_abonnement
  ADD COLUMN IF NOT EXISTS prix_annuel_cad NUMERIC(14,2) NOT NULL DEFAULT 0
  CHECK (prix_annuel_cad >= 0);

UPDATE plans_abonnement SET prix_annuel_cad = CASE code
  WHEN 'gratuit' THEN 0
  WHEN 'mission' THEN 348
  WHEN 'base' THEN 708
  WHEN 'croissance' THEN 1188
  WHEN 'grande' THEN 2148
  WHEN 'reseau' THEN 4188
  WHEN 'sur_mesure' THEN 7500
  ELSE prix_annuel_cad END
WHERE code IN ('gratuit','mission','base','croissance','grande','reseau','sur_mesure');

-- Packs Canada annuels taxes en sus. Personnalisation existante gardée.
INSERT INTO enseignements_audio_grille_prix
  (pays, devise, taille_go, montant, actif, updated_at)
VALUES
  ('CA', 'CAD', 5, 60, true, now()),
  ('CA', 'CAD', 10, 100, true, now()),
  ('CA', 'CAD', 25, 200, true, now())
ON CONFLICT (pays, devise, taille_go) DO NOTHING;

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_church_created
  ON refresh_tokens (church_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_church_users_church_role
  ON church_users (church_id, role);

-- Administrateurs distincts, mère et descendants ensemble.
-- Nouvelle nomination seulement, administrateurs existants gardés.
-- Mouvement, cellule et association exemptés, grille non validée.
CREATE OR REPLACE FUNCTION verrouiller_plafond_administrateur()
RETURNS trigger AS $$
DECLARE
  lim RECORD;
  limite INTEGER;
  total BIGINT;
  deja BOOLEAN;
  type_org TEXT;
BEGIN
  IF NEW.role <> 'admin_eglise' THEN
    RETURN NEW;
  END IF;

  SELECT * INTO lim FROM limites_abonnement(NEW.church_id);
  IF lim.racine IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(type_organisation, 'eglise') INTO type_org
    FROM churches WHERE id = lim.racine;
  IF type_org <> 'eglise' THEN
    RETURN NEW;
  END IF;

  limite := CASE lim.plan_code
    WHEN 'gratuit' THEN 2
    WHEN 'mission' THEN 5
    WHEN 'base' THEN 15
    WHEN 'croissance' THEN 40
    WHEN 'grande' THEN 100
    WHEN 'reseau' THEN 250
    ELSE NULL END;
  IF limite IS NULL THEN
    RETURN NEW;
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('garde-fous:' || lim.racine::text));

  WITH RECURSIVE descendantes AS (
    SELECT id FROM churches WHERE id = lim.racine
    UNION ALL
    SELECT c.id FROM churches c
      JOIN descendantes d ON c.parent_church_id = d.id
  )
  SELECT
    EXISTS (
      SELECT 1 FROM church_users cu
       WHERE cu.church_id IN (SELECT id FROM descendantes)
         AND cu.role = 'admin_eglise'
         AND cu.user_id = NEW.user_id
    ),
    count(DISTINCT cu.user_id)
    INTO deja, total
    FROM church_users cu
   WHERE cu.church_id IN (SELECT id FROM descendantes)
     AND cu.role = 'admin_eglise';

  IF deja THEN
    RETURN NEW;
  END IF;
  IF total >= limite THEN
    RAISE EXCEPTION 'Plafond administrateurs du forfait atteint. Choisissez un forfait supérieur.'
      USING ERRCODE = 'P0001', DETAIL = 'plafond_garde_fous_administrateurs';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_plafond_administrateur ON church_users;
CREATE TRIGGER trg_plafond_administrateur
BEFORE INSERT OR UPDATE OF role, user_id, church_id ON church_users
FOR EACH ROW EXECUTE FUNCTION verrouiller_plafond_administrateur();
