-- Suppression compte personnel, audit légal anonymisé seulement.
-- Exception étroite au journal immuable, détails remplacés par
-- {"anonymise":true}, acteur éventuellement retiré, action, date,
-- église, séquence et empreintes historiques inchangés.
CREATE OR REPLACE FUNCTION audit_logs_immutable() RETURNS trigger AS $$
BEGIN
  IF TG_OP = 'UPDATE'
     AND OLD.church_id IS NOT NULL
     AND NEW.church_id IS NULL
     AND NOT EXISTS (SELECT 1 FROM churches WHERE id = OLD.church_id)
     AND (to_jsonb(NEW) - 'church_id') = (to_jsonb(OLD) - 'church_id') THEN
    RETURN NEW;
  END IF;
  IF TG_OP = 'UPDATE'
     AND NEW.details = '{"anonymise":true}'::jsonb
     AND (NEW.user_id IS NULL OR NEW.user_id = OLD.user_id)
     AND (to_jsonb(NEW) - 'user_id' - 'details')
       = (to_jsonb(OLD) - 'user_id' - 'details') THEN
    RETURN NEW;
  END IF;
  RAISE EXCEPTION 'audit_immutable : le journal d''audit ne se modifie pas.';
END;
$$ LANGUAGE plpgsql;
