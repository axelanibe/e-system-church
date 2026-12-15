-- Migration 070, modes de paiement Finances maquette.
-- Chèque, En nature et Mobile money générique rejoignent les
-- modes réels Wave, Orange Money, MTN MoMo, Espèces, Virement.
-- Conversion enum vers texte contrôlé, idempotente.

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'contributions'
      AND column_name = 'payment_method'
      AND udt_name = 'payment_method'
  ) THEN
    ALTER TABLE contributions
      ALTER COLUMN payment_method TYPE TEXT
      USING payment_method::text;
  END IF;
END $$;

ALTER TABLE contributions
  DROP CONSTRAINT IF EXISTS contributions_payment_method_check;

ALTER TABLE contributions
  ADD CONSTRAINT contributions_payment_method_check
  CHECK (
    payment_method IN (
      'wave',
      'orange_money',
      'mtn_momo',
      'especes',
      'virement',
      'cheque',
      'en_nature',
      'mobile_money'
    )
  );
