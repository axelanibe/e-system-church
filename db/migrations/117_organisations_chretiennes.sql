-- Migration 117, organisations chrétiennes, 23 décembre 2026.
-- Base exacte main 30689b4. Tenant interne churches réutilisé.
-- Types église, mouvement, cellule, association. Défaut église,
-- existant inchangé. Niveau racine ou satellite, repris du parent.
-- Isolation par type, un satellite garde le type de sa racine.
-- Cellules gratuites, stockage payé seulement. Association,
-- facturation désactivée sans montant. Mouvements, zéro
-- gigaoctet inclus, facturation désactivée avant confirmation Axel.
-- Aucun plafond membres ou satellites pendant cette désactivation.
-- Idempotente. Miroir en fin de db/schema.sql.

ALTER TABLE churches
  ADD COLUMN IF NOT EXISTS type_organisation TEXT NOT NULL DEFAULT 'eglise',
  ADD COLUMN IF NOT EXISTS niveau_organisation TEXT NOT NULL DEFAULT 'racine';

ALTER TABLE churches DROP CONSTRAINT IF EXISTS churches_type_organisation_check;
ALTER TABLE churches ADD CONSTRAINT churches_type_organisation_check
  CHECK (type_organisation IN ('eglise', 'mouvement', 'cellule', 'association'));

ALTER TABLE churches DROP CONSTRAINT IF EXISTS churches_niveau_organisation_check;
ALTER TABLE churches ADD CONSTRAINT churches_niveau_organisation_check
  CHECK (niveau_organisation IN ('racine', 'satellite'));

UPDATE churches
   SET niveau_organisation = CASE
         WHEN parent_church_id IS NULL THEN 'racine'
         ELSE 'satellite'
       END;

CREATE INDEX IF NOT EXISTS idx_churches_type_organisation
  ON churches (type_organisation, niveau_organisation);

-- Demande pare-feu, type choisi gardé jusqu'à la décision.
ALTER TABLE demandes_pare_feu_ministere
  ADD COLUMN IF NOT EXISTS type_organisation TEXT NOT NULL DEFAULT 'eglise';
ALTER TABLE demandes_pare_feu_ministere
  DROP CONSTRAINT IF EXISTS demandes_pare_feu_type_organisation_check;
ALTER TABLE demandes_pare_feu_ministere
  ADD CONSTRAINT demandes_pare_feu_type_organisation_check
  CHECK (type_organisation IN ('eglise', 'mouvement', 'cellule', 'association'));

-- Cohérence type et niveau, garde serveur base de données.
-- Création satellite par la racine, type hérité de la racine.
-- Rattachement d'une organisation existante, types identiques exigés,
-- refus net si différents. Détachement, niveau racine repris.
-- Satellite en attente d'acceptation, parent nul, niveau satellite
-- gardé tant que le parent ne change pas.
CREATE OR REPLACE FUNCTION synchroniser_organisation() RETURNS trigger AS $$
DECLARE type_parent TEXT;
BEGIN
  IF NEW.parent_church_id IS NOT NULL THEN
    SELECT type_organisation INTO type_parent
      FROM churches WHERE id = NEW.parent_church_id;
    IF type_parent IS NULL THEN
      RAISE EXCEPTION 'Organisation racine introuvable.'
        USING ERRCODE = 'P0001', DETAIL = 'organisation_racine_introuvable';
    END IF;
    IF NEW.type_organisation = 'cellule' OR type_parent = 'cellule' THEN
      RAISE EXCEPTION 'Cellule locale, aucun satellite.'
        USING ERRCODE = 'P0001', DETAIL = 'cellule_sans_satellite';
    END IF;
    IF TG_OP = 'INSERT' THEN
      NEW.type_organisation := type_parent;
    ELSIF NEW.type_organisation <> type_parent THEN
      RAISE EXCEPTION 'Types d''organisation différents, rattachement refusé.'
        USING ERRCODE = 'P0001', DETAIL = 'type_organisation_different';
    END IF;
    NEW.niveau_organisation := 'satellite';
  ELSIF TG_OP = 'UPDATE' AND OLD.parent_church_id IS NOT NULL THEN
    NEW.niveau_organisation := 'racine';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_organisation_coherence ON churches;
CREATE TRIGGER trg_organisation_coherence
  BEFORE INSERT OR UPDATE OF parent_church_id, type_organisation ON churches
  FOR EACH ROW EXECUTE FUNCTION synchroniser_organisation();

-- Limites par type. Église, grille historique inchangée.
-- Mouvement et cellule, membres et satellites sans plafond tant que
-- la facturation reste désactivée. Stockage inclus zéro, packs payés
-- ajoutés par le déclencheur enseignements existant. Publication
-- ouverte, seul le stockage payé borne les fichiers.
CREATE OR REPLACE FUNCTION limites_abonnement(church UUID)
RETURNS TABLE(racine UUID, plan_code TEXT, membres_max INTEGER, annexes_max INTEGER,
              stockage_octets BIGINT, publication_enseignements BOOLEAN) AS $$
DECLARE
  r UUID := racine_abonnement(church);
  type_racine TEXT;
BEGIN
  SELECT type_organisation INTO type_racine FROM churches WHERE id = r;
  IF type_racine IS NOT NULL AND type_racine <> 'eglise' THEN
    RETURN QUERY
    SELECT r, COALESCE(a.plan_code, 'gratuit'), NULL::INTEGER, NULL::INTEGER,
           0::BIGINT, true
      FROM (SELECT 1) AS un
      LEFT JOIN abonnements a ON a.church_id = r;
    RETURN;
  END IF;
  RETURN QUERY
  SELECT r, COALESCE(a.plan_code,'base'),
    CASE WHEN a.plan_code='gratuit' THEN p.membres_max ELSE COALESCE(a.membres_max,p.membres_max) END,
    CASE WHEN a.plan_code='gratuit' THEN p.annexes_max ELSE COALESCE(a.annexes_max,p.annexes_max) END,
    CASE WHEN a.plan_code='gratuit' THEN p.stockage_octets ELSE COALESCE(a.stockage_octets,p.stockage_octets) END,
    CASE WHEN a.plan_code='gratuit' THEN false ELSE COALESCE(a.publication_enseignements,p.publication_enseignements) END
  FROM plans_abonnement p
  LEFT JOIN abonnements a ON a.church_id=r
  WHERE p.code=COALESCE(a.plan_code,'base');
END;
$$ LANGUAGE plpgsql STABLE;

-- Fonctions selon configuration séparée, garde base de données.
-- Église inchangée, fonctions libres historiques. Mouvement, Leader
-- seul dans tout le mouvement, racine et satellites. Cellule locale, Président et responsables.
-- Association racine, Président et Vice-président. Satellite, président simple,
-- aucun Vice-président, aucun Bureau national en fonction.
CREATE OR REPLACE FUNCTION verifier_fonction_organisation() RETURNS trigger AS $$
DECLARE
  type_org TEXT;
  niveau_org TEXT;
  racine_id UUID;
  autres_leaders BIGINT;
BEGIN
  IF NEW.fonction IS NULL OR NEW.fonction = 'Aucun' THEN
    RETURN NEW;
  END IF;
  SELECT type_organisation, niveau_organisation
    INTO type_org, niveau_org
    FROM churches WHERE id = NEW.church_id;
  IF type_org IS NULL OR type_org = 'eglise' THEN
    RETURN NEW;
  END IF;
  IF type_org = 'mouvement' THEN
    IF niveau_org = 'racine' THEN
      IF NEW.fonction NOT IN ('Leader', 'Secrétaire', 'Responsable', 'Membre') THEN
        RAISE EXCEPTION 'Fonction hors configuration du mouvement.'
          USING ERRCODE = 'P0001', DETAIL = 'fonction_organisation_invalide';
      END IF;
    ELSIF NEW.fonction NOT IN ('Responsable', 'Secrétaire', 'Membre') THEN
      RAISE EXCEPTION 'Fonction hors configuration du satellite.'
        USING ERRCODE = 'P0001', DETAIL = 'fonction_organisation_invalide';
    END IF;
    IF NEW.fonction = 'Leader' THEN
      racine_id := racine_abonnement(NEW.church_id);
      WITH RECURSIVE ensemble AS (
        SELECT id FROM churches WHERE id = racine_id
        UNION ALL
        SELECT c.id FROM churches c JOIN ensemble e ON c.parent_church_id = e.id
      )
      SELECT count(*) INTO autres_leaders
        FROM members m
       WHERE m.church_id IN (SELECT id FROM ensemble)
         AND m.fonction = 'Leader'
         AND m.id <> NEW.id
         AND m.status IN ('actif', 'nouveau_converti');
      IF autres_leaders > 0 THEN
        RAISE EXCEPTION 'Leader seul dans le mouvement, fonction déjà occupée.'
          USING ERRCODE = 'P0001', DETAIL = 'leader_mouvement_unique';
      END IF;
    END IF;
  ELSIF type_org = 'cellule' THEN
    IF niveau_org <> 'racine' OR NEW.fonction NOT IN ('Président', 'Secrétaire', 'Responsable', 'Membre') THEN
      RAISE EXCEPTION 'Fonction hors configuration de la cellule.'
        USING ERRCODE = 'P0001', DETAIL = 'fonction_organisation_invalide';
    END IF;
  ELSIF type_org = 'association' THEN
    IF niveau_org = 'racine' THEN
      IF NEW.fonction NOT IN ('Président', 'Vice-président', 'Secrétaire', 'Responsable', 'Membre') THEN
        RAISE EXCEPTION 'Fonction hors configuration du Bureau national.'
          USING ERRCODE = 'P0001', DETAIL = 'fonction_organisation_invalide';
      END IF;
    ELSIF NEW.fonction NOT IN ('Président', 'Secrétaire', 'Responsable', 'Membre') THEN
      RAISE EXCEPTION 'Fonction hors configuration du satellite.'
        USING ERRCODE = 'P0001', DETAIL = 'fonction_organisation_invalide';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_fonction_organisation ON members;
CREATE TRIGGER trg_fonction_organisation
  BEFORE INSERT OR UPDATE OF fonction, church_id, status ON members
  FOR EACH ROW EXECUTE FUNCTION verifier_fonction_organisation();
