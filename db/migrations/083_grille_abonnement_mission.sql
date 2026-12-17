-- Migration 083, grille abonnement mission validée par Axel.
-- Gratuit 50 membres, publication enseignements fermée.
-- Base 200 000 FCFA jusqu’à 5 000 membres.
-- Non renouvellement, grâce 5 jours.
-- Plafond atteint, ajouts verrouillés côté serveur.
CREATE TABLE IF NOT EXISTS plans_abonnement (
  code TEXT PRIMARY KEY CHECK (code IN ('gratuit','mission','base','croissance','grande','reseau','sur_mesure')),
  nom TEXT NOT NULL,
  membres_max INTEGER CHECK (membres_max IS NULL OR membres_max >= 0),
  annexes_max INTEGER CHECK (annexes_max IS NULL OR annexes_max >= 0),
  stockage_octets BIGINT CHECK (stockage_octets IS NULL OR stockage_octets >= 0),
  prix_annuel_fcfa INTEGER NOT NULL CHECK (prix_annuel_fcfa >= 0),
  publication_enseignements BOOLEAN NOT NULL DEFAULT true,
  ordre INTEGER NOT NULL,
  actif BOOLEAN NOT NULL DEFAULT true,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_by UUID REFERENCES users(id) ON DELETE SET NULL
);
INSERT INTO plans_abonnement(code,nom,membres_max,annexes_max,stockage_octets,prix_annuel_fcfa,publication_enseignements,ordre) VALUES
 ('gratuit','Gratuit',50,0,536870912,0,false,1),
 ('mission','Mission',500,2,2147483648,60000,true,2),
 ('base','Base',5000,10,10737418240,200000,true,3),
 ('croissance','Croissance',15000,25,26843545600,350000,true,4),
 ('grande','Grande église',50000,60,64424509440,700000,true,5),
 ('reseau','Réseau',150000,150,161061273600,1500000,true,6),
 ('sur_mesure','Sur mesure',NULL,NULL,NULL,2500000,true,7)
ON CONFLICT(code) DO NOTHING;

ALTER TABLE abonnements ADD COLUMN IF NOT EXISTS plan_code TEXT NOT NULL DEFAULT 'base'
  CHECK(plan_code IN ('gratuit','mission','base','croissance','grande','reseau','sur_mesure'));
ALTER TABLE abonnements ADD COLUMN IF NOT EXISTS membres_max INTEGER;
ALTER TABLE abonnements ADD COLUMN IF NOT EXISTS annexes_max INTEGER;
ALTER TABLE abonnements ADD COLUMN IF NOT EXISTS stockage_octets BIGINT;
ALTER TABLE abonnements ADD COLUMN IF NOT EXISTS publication_enseignements BOOLEAN NOT NULL DEFAULT true;
ALTER TABLE factures_abonnement ADD COLUMN IF NOT EXISTS plan_code TEXT NOT NULL DEFAULT 'base'
  CHECK(plan_code IN ('gratuit','mission','base','croissance','grande','reseau','sur_mesure'));

ALTER TABLE abonnements DROP CONSTRAINT IF EXISTS abonnements_statut_check;
ALTER TABLE abonnements ADD CONSTRAINT abonnements_statut_check
  CHECK(statut IN ('gratuit','essai','actif','grace','expire','annule'));

-- Conditions déjà payées gardées. Ancien plan annuel devient Base.
UPDATE abonnements a SET plan_code='base', membres_max=p.membres_max,
 annexes_max=p.annexes_max, stockage_octets=p.stockage_octets,
 publication_enseignements=p.publication_enseignements
FROM plans_abonnement p WHERE p.code='base' AND a.membres_max IS NULL;

-- Églises existantes sans ligne : ancien défaut actif annuel, donc Base.
INSERT INTO abonnements(church_id,plan,plan_code,duree_annees,montant_fcfa,statut,
  date_debut,date_expiration,membres_max,annexes_max,stockage_octets,publication_enseignements)
SELECT c.id,'base','base',1,p.prix_annuel_fcfa,'actif',CURRENT_DATE,
       CURRENT_DATE + INTERVAL '1 year',p.membres_max,p.annexes_max,
       p.stockage_octets,p.publication_enseignements
  FROM churches c CROSS JOIN plans_abonnement p
 WHERE c.parent_church_id IS NULL AND p.code='base'
   AND NOT EXISTS (SELECT 1 FROM abonnements a WHERE a.church_id=c.id)
ON CONFLICT(church_id) DO NOTHING;

UPDATE reglages_plateforme SET grace_jours=5 WHERE id=1;
ALTER TABLE reglages_plateforme ALTER COLUMN grace_jours SET DEFAULT 5;

CREATE OR REPLACE FUNCTION racine_abonnement(church UUID) RETURNS UUID AS $$
  WITH RECURSIVE ancetres AS (
    SELECT id,parent_church_id FROM churches WHERE id=church
    UNION ALL SELECT c.id,c.parent_church_id FROM churches c JOIN ancetres a ON c.id=a.parent_church_id
  ) SELECT id FROM ancetres WHERE parent_church_id IS NULL LIMIT 1;
$$ LANGUAGE sql STABLE;

CREATE OR REPLACE FUNCTION limites_abonnement(church UUID)
RETURNS TABLE(racine UUID, plan_code TEXT, membres_max INTEGER, annexes_max INTEGER,
              stockage_octets BIGINT, publication_enseignements BOOLEAN) AS $$
DECLARE r UUID := racine_abonnement(church);
BEGIN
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

CREATE OR REPLACE FUNCTION verrouiller_plafond_membre() RETURNS trigger AS $$
DECLARE lim RECORD; total BIGINT;
BEGIN
  IF NEW.status NOT IN ('actif','nouveau_converti') THEN RETURN NEW; END IF;
  IF TG_OP='UPDATE' AND OLD.status IN ('actif','nouveau_converti') AND OLD.church_id=NEW.church_id THEN RETURN NEW; END IF;
  SELECT * INTO lim FROM limites_abonnement(NEW.church_id);
  IF lim.membres_max IS NULL THEN RETURN NEW; END IF;
  PERFORM pg_advisory_xact_lock(hashtext('abonnement:'||lim.racine::text));
  WITH RECURSIVE d AS (
    SELECT id FROM churches WHERE id=lim.racine
    UNION ALL SELECT c.id FROM churches c JOIN d ON c.parent_church_id=d.id)
  SELECT count(*) INTO total FROM members m WHERE m.church_id IN (SELECT id FROM d)
    AND m.status IN ('actif','nouveau_converti') AND m.id<>NEW.id;
  IF total >= lim.membres_max THEN
    RAISE EXCEPTION 'Plafond membres du forfait atteint. Choisissez un forfait supérieur.'
      USING ERRCODE='P0001', DETAIL='plafond_abonnement_membres';
  END IF;
  RETURN NEW;
END; $$ LANGUAGE plpgsql;
DROP TRIGGER IF EXISTS trg_plafond_membre ON members;
CREATE TRIGGER trg_plafond_membre BEFORE INSERT OR UPDATE OF status,church_id ON members
FOR EACH ROW EXECUTE FUNCTION verrouiller_plafond_membre();

CREATE OR REPLACE FUNCTION verrouiller_plafond_annexe() RETURNS trigger AS $$
DECLARE lim RECORD; total BIGINT;
BEGIN
  IF NEW.parent_church_id IS NULL THEN RETURN NEW; END IF;
  IF TG_OP='UPDATE' AND OLD.parent_church_id IS NOT NULL AND racine_abonnement(OLD.parent_church_id)=racine_abonnement(NEW.parent_church_id) THEN RETURN NEW; END IF;
  SELECT * INTO lim FROM limites_abonnement(NEW.parent_church_id);
  IF lim.annexes_max IS NULL THEN RETURN NEW; END IF;
  PERFORM pg_advisory_xact_lock(hashtext('abonnement:'||lim.racine::text));
  WITH RECURSIVE d AS (
    SELECT id FROM churches WHERE id=lim.racine
    UNION ALL SELECT c.id FROM churches c JOIN d ON c.parent_church_id=d.id)
  SELECT GREATEST(count(*)-1,0) INTO total FROM churches WHERE id IN (SELECT id FROM d) AND id<>NEW.id;
  IF total >= lim.annexes_max THEN
    RAISE EXCEPTION 'Plafond annexes du forfait atteint. Choisissez un forfait supérieur.'
      USING ERRCODE='P0001', DETAIL='plafond_abonnement_annexes';
  END IF;
  RETURN NEW;
END; $$ LANGUAGE plpgsql;
DROP TRIGGER IF EXISTS trg_plafond_annexe ON churches;
CREATE TRIGGER trg_plafond_annexe BEFORE INSERT OR UPDATE OF parent_church_id ON churches
FOR EACH ROW EXECUTE FUNCTION verrouiller_plafond_annexe();

CREATE OR REPLACE FUNCTION verrouiller_publication_enseignement() RETURNS trigger AS $$
DECLARE lim RECORD; total BIGINT; packs BIGINT;
BEGIN
  IF TG_OP='UPDATE' AND NEW.statut='retire' THEN RETURN NEW; END IF;
  IF TG_OP='UPDATE' AND OLD.statut='publie' AND NEW.statut='publie'
     AND OLD.church_id=NEW.church_id
     AND OLD.audio_cle_stockage IS NOT DISTINCT FROM NEW.audio_cle_stockage
     AND OLD.audio_taille_octets IS NOT DISTINCT FROM NEW.audio_taille_octets THEN
    RETURN NEW;
  END IF;
  SELECT * INTO lim FROM limites_abonnement(NEW.church_id);
  IF NOT lim.publication_enseignements THEN
    RAISE EXCEPTION 'Publication des enseignements fermée en Gratuit. Choisissez Mission ou plus.'
      USING ERRCODE='P0001', DETAIL='enseignements_gratuit_fermes';
  END IF;
  IF NEW.audio_taille_octets IS NULL OR lim.stockage_octets IS NULL THEN RETURN NEW; END IF;
  PERFORM pg_advisory_xact_lock(hashtext('abonnement:'||lim.racine::text));
  WITH RECURSIVE d AS (
    SELECT id FROM churches WHERE id=lim.racine
    UNION ALL SELECT c.id FROM churches c JOIN d ON c.parent_church_id=d.id)
  SELECT COALESCE(sum(audio_taille_octets),0) INTO total FROM predications
   WHERE church_id IN (SELECT id FROM d) AND audio_cle_stockage IS NOT NULL AND id<>NEW.id;
  SELECT COALESCE(sum(taille_go::bigint*1073741824),0) INTO packs
    FROM enseignements_audio_packs WHERE church_id=lim.racine AND statut='actif'
      AND (date_expiration IS NULL OR date_expiration>=CURRENT_DATE);
  IF total + NEW.audio_taille_octets > lim.stockage_octets + packs THEN
    RAISE EXCEPTION 'Plafond stockage du forfait atteint. Choisissez un forfait supérieur ou un pack.'
      USING ERRCODE='P0001', DETAIL='plafond_abonnement_stockage';
  END IF;
  RETURN NEW;
END; $$ LANGUAGE plpgsql;
DROP TRIGGER IF EXISTS trg_publication_enseignement ON predications;
CREATE TRIGGER trg_publication_enseignement BEFORE INSERT OR UPDATE OF church_id,statut,audio_cle_stockage,audio_taille_octets ON predications
FOR EACH ROW EXECUTE FUNCTION verrouiller_publication_enseignement();
