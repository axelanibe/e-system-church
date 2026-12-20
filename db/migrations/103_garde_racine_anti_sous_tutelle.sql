-- Lot 1A, garde racine anti sous-tutelle.
-- Profondeur maximale un, écritures nouvelles seulement.
-- Aucune donnée existante modifiée ni supprimée. Les violations
-- anciennes sont comptées en avis, sans aucune identité.

DO $$
DECLARE
  violations integer;
BEGIN
  SELECT count(*)::int INTO violations
    FROM churches enfant
    JOIN churches parent ON parent.id = enfant.parent_church_id
   WHERE parent.parent_church_id IS NOT NULL;
  RAISE NOTICE 'garde racine, violations existantes profondeur: %', violations;
END $$;

CREATE OR REPLACE FUNCTION garde_racine_tutelle()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.parent_church_id IS NULL THEN
    RETURN NEW;
  END IF;

  -- Sérialise les écritures de parenté, volume faible.
  PERFORM pg_advisory_xact_lock(hashtext('garde_racine_tutelle'));

  IF NEW.parent_church_id = NEW.id THEN
    RAISE EXCEPTION 'Tutelle impossible.'
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (
    SELECT 1 FROM churches parent
     WHERE parent.id = NEW.parent_church_id
       AND parent.parent_church_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Une église sous tutelle ne peut pas avoir d''annexe.'
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (
    SELECT 1 FROM churches enfant
     WHERE enfant.parent_church_id = NEW.id
  ) THEN
    RAISE EXCEPTION 'Une église qui a déjà des annexes ne peut pas devenir annexe.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_a_garde_racine_tutelle ON churches;
CREATE TRIGGER trg_a_garde_racine_tutelle
  BEFORE INSERT OR UPDATE OF parent_church_id ON churches
  FOR EACH ROW
  EXECUTE FUNCTION garde_racine_tutelle();

CREATE OR REPLACE FUNCTION garde_racine_rattachement()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtext('garde_racine_tutelle'));

  IF NEW.church_id = NEW.parent_church_id THEN
    RAISE EXCEPTION 'Tutelle impossible.'
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (
    SELECT 1 FROM churches parent
     WHERE parent.id = NEW.parent_church_id
       AND parent.parent_church_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Une église sous tutelle ne peut pas avoir d''annexe.'
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (
    SELECT 1 FROM churches enfant
     WHERE enfant.id = NEW.church_id
       AND enfant.parent_church_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Cette église est déjà sous tutelle.'
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (
    SELECT 1 FROM churches annexe
     WHERE annexe.parent_church_id = NEW.church_id
  ) THEN
    RAISE EXCEPTION 'Une église qui a déjà des annexes ne peut pas devenir annexe.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_a_garde_racine_rattachement ON rattachements;
CREATE TRIGGER trg_a_garde_racine_rattachement
  BEFORE INSERT OR UPDATE OF church_id, parent_church_id ON rattachements
  FOR EACH ROW
  EXECUTE FUNCTION garde_racine_rattachement();

CREATE OR REPLACE FUNCTION garde_racine_code_tutelle()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtext('garde_racine_tutelle'));

  IF EXISTS (
    SELECT 1 FROM churches eglise
     WHERE eglise.id = NEW.church_id
       AND eglise.parent_church_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Une église sous tutelle ne peut pas avoir d''annexe.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_a_garde_racine_code_tutelle ON codes_tutelle;
CREATE TRIGGER trg_a_garde_racine_code_tutelle
  BEFORE INSERT OR UPDATE OF church_id ON codes_tutelle
  FOR EACH ROW
  EXECUTE FUNCTION garde_racine_code_tutelle();
