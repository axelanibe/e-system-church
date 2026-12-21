-- Migration 108, comptabilité mondiale partie double, logiciel e-System.
-- Noyau, comptes, périodes, écritures, lignes immuables, contrepassation.
-- Plans de départ par modèle pays existant, SYCEBNL, Canada, France,
-- générique honnête pour les autres modèles. Aucun taux de taxe inventé.
-- Plan de départ à valider par le comptable local de chaque église.
-- Reprise idempotente, contributions confirmées, dépenses payées.

CREATE TABLE IF NOT EXISTS compta_comptes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  code TEXT NOT NULL CHECK (char_length(btrim(code)) BETWEEN 1 AND 20),
  libelle TEXT NOT NULL CHECK (char_length(btrim(libelle)) BETWEEN 2 AND 160),
  classe INT NOT NULL CHECK (classe BETWEEN 1 AND 8),
  nature TEXT NOT NULL CHECK (nature IN ('actif','passif','capitaux','produit','charge')),
  sens_normal TEXT NOT NULL CHECK (sens_normal IN ('debit','credit')),
  role TEXT CHECK (role IS NULL OR role IN (
    'caisse','banque','mobile_money','creances','immobilisations',
    'amortissements_cumules','dettes_fournisseurs','emprunts',
    'fonds_propres','resultat_reporte','dime','offrande','don',
    'cotisation','subvention','autre_produit','charge_loyer',
    'charge_personnel','charge_fonctionnement','charge_activites',
    'charge_entretien','charge_bancaire','charge_amortissement',
    'autre_charge')),
  modele_financier TEXT,
  systeme BOOLEAN NOT NULL DEFAULT FALSE,
  actif BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (church_id, code)
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_compta_comptes_role_unique
  ON compta_comptes (church_id, role) WHERE role IS NOT NULL AND systeme;
CREATE INDEX IF NOT EXISTS idx_compta_comptes_church
  ON compta_comptes (church_id, classe, code);

CREATE TABLE IF NOT EXISTS compta_periodes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  annee INT NOT NULL CHECK (annee BETWEEN 2000 AND 2100),
  mois INT NOT NULL CHECK (mois BETWEEN 0 AND 12),
  debut DATE NOT NULL,
  fin DATE NOT NULL,
  statut TEXT NOT NULL DEFAULT 'ouverte' CHECK (statut IN ('ouverte','cloturee')),
  cloture_par UUID REFERENCES users(id) ON DELETE SET NULL,
  cloture_le TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (fin >= debut),
  UNIQUE (church_id, annee, mois)
);
CREATE INDEX IF NOT EXISTS idx_compta_periodes_church
  ON compta_periodes (church_id, annee DESC, mois DESC);

CREATE TABLE IF NOT EXISTS compta_ecritures (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  periode_id UUID NOT NULL REFERENCES compta_periodes(id) ON DELETE RESTRICT,
  numero TEXT NOT NULL CHECK (char_length(btrim(numero)) BETWEEN 1 AND 60),
  date_ecriture DATE NOT NULL,
  libelle TEXT NOT NULL CHECK (char_length(btrim(libelle)) BETWEEN 2 AND 300),
  reference TEXT CHECK (reference IS NULL OR char_length(reference) <= 120),
  source TEXT NOT NULL DEFAULT 'manuelle' CHECK (source IN (
    'manuelle','contribution','depense','contrepassation','cloture')),
  source_id UUID,
  contrepassation_de UUID REFERENCES compta_ecritures(id) ON DELETE RESTRICT,
  devise TEXT NOT NULL DEFAULT 'FCFA',
  cree_par UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (church_id, numero),
  CHECK (source <> 'contrepassation' OR contrepassation_de IS NOT NULL)
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_compta_ecritures_source_unique
  ON compta_ecritures (church_id, source, source_id)
  WHERE source IN ('contribution','depense') AND source_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_compta_ecritures_contrepassation_unique
  ON compta_ecritures (contrepassation_de) WHERE contrepassation_de IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_compta_ecritures_church_date
  ON compta_ecritures (church_id, date_ecriture DESC, created_at DESC);

CREATE TABLE IF NOT EXISTS compta_lignes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ecriture_id UUID NOT NULL REFERENCES compta_ecritures(id) ON DELETE RESTRICT,
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  compte_id UUID NOT NULL REFERENCES compta_comptes(id) ON DELETE RESTRICT,
  debit NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (debit >= 0),
  credit NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (credit >= 0),
  libelle TEXT CHECK (libelle IS NULL OR char_length(libelle) <= 300),
  ordre INT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (debit = 0 OR credit = 0),
  CHECK (debit + credit > 0)
);
CREATE INDEX IF NOT EXISTS idx_compta_lignes_ecriture ON compta_lignes (ecriture_id, ordre);
CREATE INDEX IF NOT EXISTS idx_compta_lignes_compte ON compta_lignes (church_id, compte_id);

CREATE TABLE IF NOT EXISTS compta_compteurs (
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  annee INT NOT NULL,
  dernier INT NOT NULL DEFAULT 0 CHECK (dernier >= 0),
  PRIMARY KEY (church_id, annee)
);

CREATE TABLE IF NOT EXISTS compta_releves (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  compte_id UUID NOT NULL REFERENCES compta_comptes(id) ON DELETE RESTRICT,
  libelle TEXT NOT NULL CHECK (char_length(btrim(libelle)) BETWEEN 2 AND 200),
  date_debut DATE NOT NULL,
  date_fin DATE NOT NULL,
  solde_initial NUMERIC(18,2) NOT NULL DEFAULT 0,
  solde_final NUMERIC(18,2) NOT NULL DEFAULT 0,
  devise TEXT NOT NULL DEFAULT 'FCFA',
  cree_par UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (date_fin >= date_debut)
);
CREATE INDEX IF NOT EXISTS idx_compta_releves_church
  ON compta_releves (church_id, date_fin DESC);

CREATE TABLE IF NOT EXISTS compta_releve_lignes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  releve_id UUID NOT NULL REFERENCES compta_releves(id) ON DELETE CASCADE,
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  date_ligne DATE NOT NULL,
  libelle TEXT NOT NULL CHECK (char_length(btrim(libelle)) BETWEEN 1 AND 300),
  montant NUMERIC(18,2) NOT NULL CHECK (montant <> 0),
  reference TEXT CHECK (reference IS NULL OR char_length(reference) <= 120),
  statut TEXT NOT NULL DEFAULT 'a_rapprocher'
    CHECK (statut IN ('a_rapprocher','rapprochee','ignoree')),
  ligne_id UUID REFERENCES compta_lignes(id) ON DELETE SET NULL,
  rapproche_par UUID REFERENCES users(id) ON DELETE SET NULL,
  rapproche_le TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (statut <> 'rapprochee' OR ligne_id IS NOT NULL)
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_compta_releve_lignes_ligne_unique
  ON compta_releve_lignes (ligne_id) WHERE ligne_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_compta_releve_lignes_releve
  ON compta_releve_lignes (releve_id, date_ligne);

-- Immuabilité, écritures et lignes jamais modifiées ni supprimées.
-- Correction seulement par contrepassation dans une période ouverte.
CREATE OR REPLACE FUNCTION compta_refuser_modification()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  -- Suppression définitive église, cascade permise église déjà partie.
  IF TG_OP = 'DELETE'
     AND NOT EXISTS (SELECT 1 FROM churches WHERE id = OLD.church_id) THEN
    RETURN OLD;
  END IF;
  -- Utilisateur supprimé, seul cree_par passe à nul, reste figé.
  IF TG_OP = 'UPDATE' AND TG_TABLE_NAME = 'compta_ecritures'
     AND NEW.cree_par IS NULL AND OLD.cree_par IS NOT NULL
     AND NEW.church_id = OLD.church_id AND NEW.periode_id = OLD.periode_id
     AND NEW.numero = OLD.numero AND NEW.date_ecriture = OLD.date_ecriture
     AND NEW.libelle = OLD.libelle
     AND NEW.reference IS NOT DISTINCT FROM OLD.reference
     AND NEW.source = OLD.source
     AND NEW.source_id IS NOT DISTINCT FROM OLD.source_id
     AND NEW.contrepassation_de IS NOT DISTINCT FROM OLD.contrepassation_de
     AND NEW.devise = OLD.devise AND NEW.created_at = OLD.created_at THEN
    RETURN NEW;
  END IF;
  RAISE EXCEPTION 'Écriture comptable immuable, corriger par contrepassation.'
    USING ERRCODE = 'P0001', DETAIL = 'comptabilite_immuable';
END $$;
DROP TRIGGER IF EXISTS trg_compta_ecritures_immuables ON compta_ecritures;
CREATE TRIGGER trg_compta_ecritures_immuables
  BEFORE UPDATE OR DELETE ON compta_ecritures
  FOR EACH ROW EXECUTE FUNCTION compta_refuser_modification();
DROP TRIGGER IF EXISTS trg_compta_lignes_immuables ON compta_lignes;
CREATE TRIGGER trg_compta_lignes_immuables
  BEFORE UPDATE OR DELETE ON compta_lignes
  FOR EACH ROW EXECUTE FUNCTION compta_refuser_modification();

-- Période ouverte et date dans la période, à chaque écriture.
CREATE OR REPLACE FUNCTION compta_verifier_periode()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE p record;
BEGIN
  SELECT * INTO p FROM compta_periodes
   WHERE id = NEW.periode_id AND church_id = NEW.church_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Période introuvable dans cette église.'
      USING ERRCODE = 'P0001', DETAIL = 'periode_introuvable';
  END IF;
  IF p.statut = 'cloturee' THEN
    RAISE EXCEPTION 'Période clôturée, écriture refusée.'
      USING ERRCODE = 'P0001', DETAIL = 'periode_cloturee';
  END IF;
  IF EXISTS (SELECT 1 FROM compta_periodes a
              WHERE a.church_id = NEW.church_id AND a.mois = 0
                AND a.annee = extract(year FROM NEW.date_ecriture)::INT
                AND a.statut = 'cloturee') THEN
    RAISE EXCEPTION 'Exercice annuel clôturé, écriture refusée.'
      USING ERRCODE = 'P0001', DETAIL = 'periode_cloturee';
  END IF;
  IF NEW.date_ecriture < p.debut OR NEW.date_ecriture > p.fin THEN
    RAISE EXCEPTION 'Date hors de la période choisie.'
      USING ERRCODE = 'P0001', DETAIL = 'date_hors_periode';
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_compta_ecritures_periode ON compta_ecritures;
CREATE TRIGGER trg_compta_ecritures_periode
  BEFORE INSERT ON compta_ecritures
  FOR EACH ROW EXECUTE FUNCTION compta_verifier_periode();

-- Ligne, même église partout, compte actif.
CREATE OR REPLACE FUNCTION compta_verifier_ligne()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE c record; e record;
BEGIN
  SELECT * INTO e FROM compta_ecritures WHERE id = NEW.ecriture_id;
  IF NOT FOUND OR e.church_id <> NEW.church_id THEN
    RAISE EXCEPTION 'Écriture introuvable dans cette église.'
      USING ERRCODE = 'P0001', DETAIL = 'ecriture_introuvable';
  END IF;
  SELECT * INTO c FROM compta_comptes WHERE id = NEW.compte_id;
  IF NOT FOUND OR c.church_id <> NEW.church_id THEN
    RAISE EXCEPTION 'Compte introuvable dans cette église.'
      USING ERRCODE = 'P0001', DETAIL = 'compte_introuvable';
  END IF;
  IF NOT c.actif THEN
    RAISE EXCEPTION 'Compte désactivé, ligne refusée.'
      USING ERRCODE = 'P0001', DETAIL = 'compte_desactive';
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_compta_lignes_verifier ON compta_lignes;
CREATE TRIGGER trg_compta_lignes_verifier
  BEFORE INSERT ON compta_lignes
  FOR EACH ROW EXECUTE FUNCTION compta_verifier_ligne();

-- Équilibre partie double, vérifié à la validation de transaction.
CREATE OR REPLACE FUNCTION compta_verifier_equilibre()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_id UUID; n INT; td NUMERIC; tc NUMERIC;
BEGIN
  IF TG_TABLE_NAME = 'compta_lignes' THEN v_id := NEW.ecriture_id;
  ELSE v_id := NEW.id; END IF;
  SELECT count(*), coalesce(sum(debit),0), coalesce(sum(credit),0)
    INTO n, td, tc FROM compta_lignes WHERE ecriture_id = v_id;
  IF n < 2 OR td <> tc OR td <= 0 THEN
    RAISE EXCEPTION 'Écriture déséquilibrée, débit égal crédit exigé.'
      USING ERRCODE = 'P0001', DETAIL = 'ecriture_desequilibree';
  END IF;
  RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS trg_compta_lignes_equilibre ON compta_lignes;
CREATE CONSTRAINT TRIGGER trg_compta_lignes_equilibre
  AFTER INSERT ON compta_lignes
  DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION compta_verifier_equilibre();
DROP TRIGGER IF EXISTS trg_compta_ecritures_equilibre ON compta_ecritures;
CREATE CONSTRAINT TRIGGER trg_compta_ecritures_equilibre
  AFTER INSERT ON compta_ecritures
  DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION compta_verifier_equilibre();

-- Période, seule transition ouverte vers clôturée, jamais supprimée.
CREATE OR REPLACE FUNCTION compta_proteger_periode()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE'
     AND NOT EXISTS (SELECT 1 FROM churches WHERE id = OLD.church_id) THEN
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' AND NEW.cloture_par IS NULL
     AND OLD.cloture_par IS NOT NULL
     AND NEW.church_id = OLD.church_id AND NEW.annee = OLD.annee
     AND NEW.mois = OLD.mois AND NEW.debut = OLD.debut AND NEW.fin = OLD.fin
     AND NEW.statut = OLD.statut
     AND NEW.cloture_le IS NOT DISTINCT FROM OLD.cloture_le THEN
    RETURN NEW;
  END IF;
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Période comptable jamais supprimée.'
      USING ERRCODE = 'P0001', DETAIL = 'periode_immuable';
  END IF;
  IF OLD.statut = 'cloturee' THEN
    RAISE EXCEPTION 'Période déjà clôturée.'
      USING ERRCODE = 'P0001', DETAIL = 'periode_cloturee';
  END IF;
  IF NEW.church_id <> OLD.church_id OR NEW.annee <> OLD.annee
     OR NEW.mois <> OLD.mois OR NEW.debut <> OLD.debut OR NEW.fin <> OLD.fin THEN
    RAISE EXCEPTION 'Bornes de période immuables.'
      USING ERRCODE = 'P0001', DETAIL = 'periode_immuable';
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_compta_periodes_proteger ON compta_periodes;
CREATE TRIGGER trg_compta_periodes_proteger
  BEFORE UPDATE OR DELETE ON compta_periodes
  FOR EACH ROW EXECUTE FUNCTION compta_proteger_periode();

-- Compte, code et nature figés, libellé et actif modifiables, jamais supprimé.
CREATE OR REPLACE FUNCTION compta_proteger_compte()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE'
     AND NOT EXISTS (SELECT 1 FROM churches WHERE id = OLD.church_id) THEN
    RETURN OLD;
  END IF;
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Compte comptable jamais supprimé, désactiver seulement.'
      USING ERRCODE = 'P0001', DETAIL = 'compte_immuable';
  END IF;
  IF NEW.church_id <> OLD.church_id OR NEW.code <> OLD.code
     OR NEW.classe <> OLD.classe OR NEW.nature <> OLD.nature
     OR NEW.sens_normal <> OLD.sens_normal
     OR NEW.role IS DISTINCT FROM OLD.role
     OR NEW.systeme <> OLD.systeme THEN
    RAISE EXCEPTION 'Code, classe et nature du compte sont figés.'
      USING ERRCODE = 'P0001', DETAIL = 'compte_immuable';
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_compta_comptes_proteger ON compta_comptes;
CREATE TRIGGER trg_compta_comptes_proteger
  BEFORE UPDATE OR DELETE ON compta_comptes
  FOR EACH ROW EXECUTE FUNCTION compta_proteger_compte();

-- Ligne de relevé, montant et date figés, statut seul modifiable.
CREATE OR REPLACE FUNCTION compta_proteger_releve_ligne()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.statut = 'rapprochee' THEN
      RAISE EXCEPTION 'Ligne rapprochée jamais supprimée.'
        USING ERRCODE = 'P0001', DETAIL = 'releve_ligne_immuable';
    END IF;
    RETURN OLD;
  END IF;
  IF NEW.releve_id <> OLD.releve_id OR NEW.church_id <> OLD.church_id
     OR NEW.date_ligne <> OLD.date_ligne OR NEW.montant <> OLD.montant
     OR NEW.libelle <> OLD.libelle THEN
    RAISE EXCEPTION 'Montant, date et libellé du relevé sont figés.'
      USING ERRCODE = 'P0001', DETAIL = 'releve_ligne_immuable';
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_compta_releve_lignes_proteger ON compta_releve_lignes;
CREATE TRIGGER trg_compta_releve_lignes_proteger
  BEFORE UPDATE OR DELETE ON compta_releve_lignes
  FOR EACH ROW EXECUTE FUNCTION compta_proteger_releve_ligne();

-- Plan de départ selon modèle pays existant. Familles nommées, SYCEBNL
-- par classes OHADA, Canada T3010, France comptes. Autres modèles,
-- plan générique honnête, rapport pays existant garde ses champs.
CREATE OR REPLACE FUNCTION compta_seed_plan(p_church UUID, p_modele TEXT)
RETURNS INT LANGUAGE plpgsql AS $$
DECLARE v_modele TEXT := coalesce(nullif(btrim(p_modele), ''), 'generique');
DECLARE v_total INT;
BEGIN
  IF v_modele = 'sycebnl' THEN
    INSERT INTO compta_comptes (church_id, code, libelle, classe, nature, sens_normal, role, modele_financier, systeme)
    SELECT p_church, v.code, v.libelle, v.classe, v.nature, v.sens, v.role, v_modele, TRUE
    FROM (VALUES
      ('10','Fonds propres',1,'capitaux','credit','fonds_propres'),
      ('12','Résultat reporté',1,'capitaux','credit','resultat_reporte'),
      ('16','Emprunts',1,'passif','credit','emprunts'),
      ('21','Immobilisations',2,'actif','debit','immobilisations'),
      ('28','Amortissements cumulés',2,'actif','credit','amortissements_cumules'),
      ('40','Dettes fournisseurs',4,'passif','credit','dettes_fournisseurs'),
      ('41','Créances',4,'actif','debit','creances'),
      ('52','Banque',5,'actif','debit','banque'),
      ('57','Caisse',5,'actif','debit','caisse'),
      ('58','Mobile money',5,'actif','debit','mobile_money'),
      ('60','Fonctionnement',6,'charge','debit','charge_fonctionnement'),
      ('61','Loyer et services extérieurs',6,'charge','debit','charge_loyer'),
      ('62','Entretien',6,'charge','debit','charge_entretien'),
      ('64','Personnel',6,'charge','debit','charge_personnel'),
      ('65','Activités et missions',6,'charge','debit','charge_activites'),
      ('66','Frais bancaires',6,'charge','debit','charge_bancaire'),
      ('68','Dotations aux amortissements',6,'charge','debit','charge_amortissement'),
      ('69','Autres charges',6,'charge','debit','autre_charge'),
      ('70','Dîmes',7,'produit','credit','dime'),
      ('71','Offrandes',7,'produit','credit','offrande'),
      ('72','Dons',7,'produit','credit','don'),
      ('73','Cotisations',7,'produit','credit','cotisation'),
      ('74','Subventions',7,'produit','credit','subvention'),
      ('75','Autres produits',7,'produit','credit','autre_produit')
    ) AS v(code, libelle, classe, nature, sens, role)
    ON CONFLICT (church_id, code) DO NOTHING;
  ELSIF v_modele = 'canada_t3010' THEN
    INSERT INTO compta_comptes (church_id, code, libelle, classe, nature, sens_normal, role, modele_financier, systeme)
    SELECT p_church, v.code, v.libelle, v.classe, v.nature, v.sens, v.role, v_modele, TRUE
    FROM (VALUES
      ('1000','Caisse',1,'actif','debit','caisse'),
      ('1010','Banque',1,'actif','debit','banque'),
      ('1020','Mobile money',1,'actif','debit','mobile_money'),
      ('1100','Créances',1,'actif','debit','creances'),
      ('1500','Immobilisations',1,'actif','debit','immobilisations'),
      ('1510','Amortissements cumulés',1,'actif','credit','amortissements_cumules'),
      ('2000','Comptes fournisseurs',2,'passif','credit','dettes_fournisseurs'),
      ('2100','Emprunts',2,'passif','credit','emprunts'),
      ('3000','Actif net sans restriction',3,'capitaux','credit','fonds_propres'),
      ('3100','Résultat reporté',3,'capitaux','credit','resultat_reporte'),
      ('4000','Dîmes',4,'produit','credit','dime'),
      ('4010','Offrandes',4,'produit','credit','offrande'),
      ('4020','Dons',4,'produit','credit','don'),
      ('4030','Cotisations',4,'produit','credit','cotisation'),
      ('4040','Subventions',4,'produit','credit','subvention'),
      ('4050','Autres revenus',4,'produit','credit','autre_produit'),
      ('5000','Programmes charitables',5,'charge','debit','charge_activites'),
      ('5100','Administration',5,'charge','debit','charge_fonctionnement'),
      ('5200','Collecte de fonds',5,'charge','debit','autre_charge'),
      ('5300','Personnel',5,'charge','debit','charge_personnel'),
      ('5400','Loyer',5,'charge','debit','charge_loyer'),
      ('5500','Entretien',5,'charge','debit','charge_entretien'),
      ('5600','Frais bancaires',5,'charge','debit','charge_bancaire'),
      ('5700','Amortissements',5,'charge','debit','charge_amortissement')
    ) AS v(code, libelle, classe, nature, sens, role)
    ON CONFLICT (church_id, code) DO NOTHING;
  ELSIF v_modele = 'france_comptes' THEN
    INSERT INTO compta_comptes (church_id, code, libelle, classe, nature, sens_normal, role, modele_financier, systeme)
    SELECT p_church, v.code, v.libelle, v.classe, v.nature, v.sens, v.role, v_modele, TRUE
    FROM (VALUES
      ('102','Fonds associatifs',1,'capitaux','credit','fonds_propres'),
      ('110','Report à nouveau',1,'capitaux','credit','resultat_reporte'),
      ('164','Emprunts',1,'passif','credit','emprunts'),
      ('218','Immobilisations',2,'actif','debit','immobilisations'),
      ('281','Amortissements cumulés',2,'actif','credit','amortissements_cumules'),
      ('401','Fournisseurs',4,'passif','credit','dettes_fournisseurs'),
      ('411','Créances',4,'actif','debit','creances'),
      ('512','Banque',5,'actif','debit','banque'),
      ('530','Caisse',5,'actif','debit','caisse'),
      ('531','Mobile money',5,'actif','debit','mobile_money'),
      ('606','Achats et fonctionnement',6,'charge','debit','charge_fonctionnement'),
      ('613','Loyer',6,'charge','debit','charge_loyer'),
      ('615','Entretien',6,'charge','debit','charge_entretien'),
      ('625','Activités et missions',6,'charge','debit','charge_activites'),
      ('627','Services bancaires',6,'charge','debit','charge_bancaire'),
      ('641','Personnel',6,'charge','debit','charge_personnel'),
      ('681','Dotations aux amortissements',6,'charge','debit','charge_amortissement'),
      ('658','Autres charges',6,'charge','debit','autre_charge'),
      ('740','Subventions',7,'produit','credit','subvention'),
      ('754','Dons',7,'produit','credit','don'),
      ('755','Dîmes',7,'produit','credit','dime'),
      ('756','Cotisations',7,'produit','credit','cotisation'),
      ('757','Offrandes',7,'produit','credit','offrande'),
      ('758','Autres produits',7,'produit','credit','autre_produit')
    ) AS v(code, libelle, classe, nature, sens, role)
    ON CONFLICT (church_id, code) DO NOTHING;
  ELSE
    -- Europe, Amériques, Asie, Océanie et générique, même squelette
    -- partie double, modèle rapport du pays gardé sur chaque compte.
    INSERT INTO compta_comptes (church_id, code, libelle, classe, nature, sens_normal, role, modele_financier, systeme)
    SELECT p_church, v.code, v.libelle, v.classe, v.nature, v.sens, v.role, v_modele, TRUE
    FROM (VALUES
      ('1010','Caisse',1,'actif','debit','caisse'),
      ('1020','Banque',1,'actif','debit','banque'),
      ('1030','Mobile money',1,'actif','debit','mobile_money'),
      ('1100','Créances',1,'actif','debit','creances'),
      ('1200','Immobilisations',1,'actif','debit','immobilisations'),
      ('1210','Amortissements cumulés',1,'actif','credit','amortissements_cumules'),
      ('2000','Dettes fournisseurs',2,'passif','credit','dettes_fournisseurs'),
      ('2100','Emprunts',2,'passif','credit','emprunts'),
      ('3000','Fonds propres',3,'capitaux','credit','fonds_propres'),
      ('3100','Résultat reporté',3,'capitaux','credit','resultat_reporte'),
      ('4000','Dîmes',4,'produit','credit','dime'),
      ('4010','Offrandes',4,'produit','credit','offrande'),
      ('4020','Dons',4,'produit','credit','don'),
      ('4030','Cotisations',4,'produit','credit','cotisation'),
      ('4040','Subventions',4,'produit','credit','subvention'),
      ('4050','Autres produits',4,'produit','credit','autre_produit'),
      ('5000','Loyer',5,'charge','debit','charge_loyer'),
      ('5100','Personnel',5,'charge','debit','charge_personnel'),
      ('5200','Fonctionnement',5,'charge','debit','charge_fonctionnement'),
      ('5300','Activités et missions',5,'charge','debit','charge_activites'),
      ('5400','Entretien',5,'charge','debit','charge_entretien'),
      ('5500','Frais bancaires',5,'charge','debit','charge_bancaire'),
      ('5600','Amortissements',5,'charge','debit','charge_amortissement'),
      ('5900','Autres charges',5,'charge','debit','autre_charge')
    ) AS v(code, libelle, classe, nature, sens, role)
    ON CONFLICT (church_id, code) DO NOTHING;
  END IF;
  SELECT count(*) INTO v_total FROM compta_comptes WHERE church_id = p_church;
  RETURN v_total;
END $$;

-- Période mensuelle ouverte, créée si absente, jamais rouverte.
CREATE OR REPLACE FUNCTION compta_periode_mois(p_church UUID, p_date DATE)
RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE v_id UUID;
BEGIN
  INSERT INTO compta_periodes (church_id, annee, mois, debut, fin)
  VALUES (
    p_church,
    extract(year FROM p_date)::INT,
    extract(month FROM p_date)::INT,
    date_trunc('month', p_date)::DATE,
    (date_trunc('month', p_date) + interval '1 month - 1 day')::DATE
  )
  ON CONFLICT (church_id, annee, mois) DO NOTHING;
  SELECT id INTO v_id FROM compta_periodes
   WHERE church_id = p_church
     AND annee = extract(year FROM p_date)::INT
     AND mois = extract(month FROM p_date)::INT;
  RETURN v_id;
END $$;

-- Reprise idempotente des anciennes données confirmées seulement.
-- Contributions confirmées et dépenses payées. Période clôturée,
-- lignes anciennes sautées et comptées, jamais forcées.
CREATE OR REPLACE FUNCTION compta_reprendre_ancien(p_church UUID)
RETURNS JSONB LANGUAGE plpgsql AS $$
DECLARE
  v_modele TEXT; v_devise TEXT;
  v_contrib INT := 0; v_dep INT := 0; v_sautes INT := 0;
  r record; v_periode UUID; v_statut TEXT; v_ecriture UUID;
  v_debit_compte UUID; v_credit_compte UUID; v_role_debit TEXT; v_role_credit TEXT;
  v_numero TEXT; v_seq INT;
BEGIN
  SELECT coalesce(modele_financier, 'generique'), coalesce(devise, 'FCFA')
    INTO v_modele, v_devise FROM churches WHERE id = p_church;
  IF v_modele IS NULL THEN
    RAISE EXCEPTION 'Église introuvable.' USING ERRCODE = 'P0001', DETAIL = 'eglise_introuvable';
  END IF;
  PERFORM compta_seed_plan(p_church, v_modele);
  IF (SELECT count(*) FROM compta_comptes
       WHERE church_id = p_church AND systeme AND role IS NOT NULL) < 20 THEN
    RAISE EXCEPTION 'Plan comptable incomplet, reprise refusée.'
      USING ERRCODE = 'P0001', DETAIL = 'plan_incomplet';
  END IF;

  FOR r IN
    SELECT c.id, c.type, c.amount_fcfa AS montant, c.payment_method AS canal,
           coalesce(c.date_contribution, c.created_at::DATE) AS date_op,
           c.recu_numero, c.payment_ref
      FROM contributions c
     WHERE c.church_id = p_church AND c.status = 'confirme'
       AND NOT EXISTS (
         SELECT 1 FROM compta_ecritures e
          WHERE e.church_id = p_church AND e.source = 'contribution'
            AND e.source_id = c.id)
     ORDER BY date_op, c.created_at
  LOOP
    v_periode := compta_periode_mois(p_church, r.date_op);
    SELECT CASE WHEN p.statut = 'cloturee' OR EXISTS (
             SELECT 1 FROM compta_periodes a
              WHERE a.church_id = p_church AND a.mois = 0
                AND a.annee = extract(year FROM r.date_op)::INT
                AND a.statut = 'cloturee')
           THEN 'cloturee' ELSE p.statut END
      INTO v_statut FROM compta_periodes p WHERE p.id = v_periode;
    IF v_statut = 'cloturee' THEN v_sautes := v_sautes + 1; CONTINUE; END IF;
    v_role_debit := CASE
      WHEN r.type = 'depense' THEN 'autre_charge'
      WHEN r.canal = 'especes' THEN 'caisse'
      WHEN r.canal IN ('wave','orange_money','mtn_momo','mobile_money') THEN 'mobile_money'
      WHEN r.canal = 'en_nature' THEN 'immobilisations'
      ELSE 'banque' END;
    v_role_credit := CASE
      WHEN r.type = 'depense' THEN CASE
        WHEN r.canal = 'especes' THEN 'caisse'
        WHEN r.canal IN ('wave','orange_money','mtn_momo','mobile_money') THEN 'mobile_money'
        ELSE 'banque' END
      WHEN r.type = 'dime' THEN 'dime'
      WHEN r.type = 'offrande' THEN 'offrande'
      WHEN r.type = 'cotisation' THEN 'cotisation'
      ELSE 'don' END;
    SELECT id INTO v_debit_compte FROM compta_comptes
     WHERE church_id = p_church AND role = v_role_debit AND systeme;
    SELECT id INTO v_credit_compte FROM compta_comptes
     WHERE church_id = p_church AND role = v_role_credit AND systeme;
    INSERT INTO compta_compteurs (church_id, annee, dernier)
    VALUES (p_church, extract(year FROM r.date_op)::INT, 1)
    ON CONFLICT (church_id, annee)
      DO UPDATE SET dernier = compta_compteurs.dernier + 1
    RETURNING dernier INTO v_seq;
    v_numero := 'REP-' || extract(year FROM r.date_op)::INT
      || '-' || lpad(v_seq::TEXT, 6, '0');
    INSERT INTO compta_ecritures
      (church_id, periode_id, numero, date_ecriture, libelle, reference,
       source, source_id, devise)
    VALUES (p_church, v_periode, v_numero, r.date_op,
      'Reprise contribution ' || r.type,
      coalesce(r.recu_numero, r.payment_ref), 'contribution', r.id, v_devise)
    RETURNING id INTO v_ecriture;
    INSERT INTO compta_lignes (ecriture_id, church_id, compte_id, debit, credit, ordre)
    VALUES (v_ecriture, p_church, v_debit_compte, r.montant, 0, 1),
           (v_ecriture, p_church, v_credit_compte, 0, r.montant, 2);
    v_contrib := v_contrib + 1;
  END LOOP;

  FOR r IN
    SELECT d.id, d.montant_fcfa AS montant, d.motif, d.mode_paiement AS canal,
           d.date_depense AS date_op, d.reference
      FROM depenses d
     WHERE d.church_id = p_church AND d.statut = 'payee'
       AND NOT EXISTS (
         SELECT 1 FROM compta_ecritures e
          WHERE e.church_id = p_church AND e.source = 'depense'
            AND e.source_id = d.id)
     ORDER BY d.date_depense, d.created_at
  LOOP
    v_periode := compta_periode_mois(p_church, r.date_op);
    SELECT CASE WHEN p.statut = 'cloturee' OR EXISTS (
             SELECT 1 FROM compta_periodes a
              WHERE a.church_id = p_church AND a.mois = 0
                AND a.annee = extract(year FROM r.date_op)::INT
                AND a.statut = 'cloturee')
           THEN 'cloturee' ELSE p.statut END
      INTO v_statut FROM compta_periodes p WHERE p.id = v_periode;
    IF v_statut = 'cloturee' THEN v_sautes := v_sautes + 1; CONTINUE; END IF;
    v_role_credit := CASE
      WHEN r.canal = 'especes' THEN 'caisse'
      WHEN r.canal IN ('wave','orange_money','mtn_money') THEN 'mobile_money'
      ELSE 'banque' END;
    SELECT id INTO v_debit_compte FROM compta_comptes
     WHERE church_id = p_church AND role = 'autre_charge' AND systeme;
    SELECT id INTO v_credit_compte FROM compta_comptes
     WHERE church_id = p_church AND role = v_role_credit AND systeme;
    INSERT INTO compta_compteurs (church_id, annee, dernier)
    VALUES (p_church, extract(year FROM r.date_op)::INT, 1)
    ON CONFLICT (church_id, annee)
      DO UPDATE SET dernier = compta_compteurs.dernier + 1
    RETURNING dernier INTO v_seq;
    v_numero := 'REP-' || extract(year FROM r.date_op)::INT
      || '-' || lpad(v_seq::TEXT, 6, '0');
    INSERT INTO compta_ecritures
      (church_id, periode_id, numero, date_ecriture, libelle, reference,
       source, source_id, devise)
    VALUES (p_church, v_periode, v_numero, r.date_op,
      'Reprise dépense, ' || left(r.motif, 240),
      r.reference, 'depense', r.id, v_devise)
    RETURNING id INTO v_ecriture;
    INSERT INTO compta_lignes (ecriture_id, church_id, compte_id, debit, credit, ordre)
    VALUES (v_ecriture, p_church, v_debit_compte, r.montant, 0, 1),
           (v_ecriture, p_church, v_credit_compte, 0, r.montant, 2);
    v_dep := v_dep + 1;
  END LOOP;

  RETURN jsonb_build_object(
    'contributions_reprises', v_contrib,
    'depenses_reprises', v_dep,
    'sautes_periode_cloturee', v_sautes,
    'modele_financier', v_modele,
    'devise', v_devise);
END $$;
