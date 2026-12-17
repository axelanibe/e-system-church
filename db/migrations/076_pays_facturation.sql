-- Migration 076 — pays de facturation d'une église mère.
-- 16 décembre 2026. Idempotente.
--
-- Le pays de facturation est distinct du pays du temple
-- (`churches.pays`, `churches.country`) : le temple ne bouge pas
-- quand la facturation change de pays. Seule l'église mère porte la
-- valeur, l'annexe suit sa mère, le serveur refuse son changement.
-- La devise et le modèle financier sont déduits côté serveur depuis
-- le code ISO, voir server/src/pays_facturation.ts.
--
-- Historique : chaque changement écrit une ligne immuable, auteur,
-- ancien et nouveau pays, ancienne et nouvelle devise, ancien et
-- nouveau modèle, date d'effet. Les anciennes factures
-- (`factures_abonnement`) ne sont jamais touchées, leur devise et
-- leur total figés restent tels quels.
--
-- Reprise : le pays de facturation initial reprend `churches.pays`
-- quand il porte déjà un code ISO alpha-2. Aucune devise ni aucun
-- modèle n'est recalculé ici, aucun historique n'est inventé sans
-- auteur. La date d'effet reste NULL jusqu'au premier changement
-- confirmé par un administrateur.

ALTER TABLE churches
  ADD COLUMN IF NOT EXISTS pays_facturation_iso TEXT
    CHECK (pays_facturation_iso IS NULL
           OR pays_facturation_iso ~ '^[A-Z]{2}$'),
  ADD COLUMN IF NOT EXISTS pays_facturation_date_effet DATE;

UPDATE churches
   SET pays_facturation_iso = upper(trim(pays))
 WHERE pays_facturation_iso IS NULL
   AND pays IS NOT NULL
   AND upper(trim(pays)) ~ '^[A-Z]{2}$';

CREATE TABLE IF NOT EXISTS historique_pays_facturation (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID REFERENCES churches (id) ON DELETE SET NULL,
    ancien_pays_facturation_iso TEXT
      CHECK (ancien_pays_facturation_iso IS NULL
             OR ancien_pays_facturation_iso ~ '^[A-Z]{2}$'),
    nouveau_pays_facturation_iso TEXT NOT NULL
      CHECK (nouveau_pays_facturation_iso ~ '^[A-Z]{2}$'),
    ancienne_devise TEXT,
    nouvelle_devise TEXT NOT NULL,
    ancien_modele_financier TEXT
      CHECK (ancien_modele_financier IS NULL OR ancien_modele_financier IN
        ('sycebnl','canada_t3010','france_comptes','royaume_uni_annual_return','etats_unis_eglise','generique')),
    nouveau_modele_financier TEXT NOT NULL
      CHECK (nouveau_modele_financier IN
        ('sycebnl','canada_t3010','france_comptes','royaume_uni_annual_return','etats_unis_eglise','generique')),
    date_effet DATE NOT NULL,
    auteur_user_id UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_historique_pays_facturation_church
    ON historique_pays_facturation (church_id, created_at DESC);

-- Historique immuable, même motif que le journal d'audit
-- (migration 029) : aucune correction après coup, un nouveau
-- changement écrit une nouvelle ligne. Seule exception, la
-- suppression complète de l'église : la référence passe à NULL et
-- la ligne d'historique survit, comme le journal d'audit.
CREATE OR REPLACE FUNCTION historique_pays_facturation_immuable()
RETURNS trigger AS $$
BEGIN
  IF TG_OP = 'UPDATE'
     AND OLD.church_id IS NOT NULL
     AND NEW.church_id IS NULL
     AND NOT EXISTS (SELECT 1 FROM churches WHERE id = OLD.church_id)
     AND (to_jsonb(NEW) - 'church_id') = (to_jsonb(OLD) - 'church_id') THEN
    RETURN NEW;
  END IF;
  RAISE EXCEPTION 'historique_pays_facturation est immuable';
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_historique_pays_facturation_immuable
  ON historique_pays_facturation;
CREATE TRIGGER trg_historique_pays_facturation_immuable
  BEFORE UPDATE OR DELETE ON historique_pays_facturation
  FOR EACH ROW EXECUTE FUNCTION historique_pays_facturation_immuable();
