-- Cartes hébergées PayPal Vault, Payment Method Tokens v3.
-- Numéro complet et CVC chez PayPal seulement, jamais ici.
-- Serveur garde vault_id, customer.id, marque, quatre derniers
-- chiffres et expiration quand PayPal la fournit.
-- Stripe reste en suppression d'anciennes cartes seulement.

-- Un client prestataire par utilisateur ET par prestataire.
-- Avant, clé primaire user_id seul, un seul prestataire possible.
DO $$
DECLARE
    nom_contrainte TEXT;
BEGIN
    SELECT conname INTO nom_contrainte
      FROM pg_constraint
     WHERE conrelid = 'clients_paiement_utilisateur'::regclass
       AND contype = 'p';
    IF nom_contrainte IS NOT NULL THEN
        EXECUTE format(
            'ALTER TABLE clients_paiement_utilisateur DROP CONSTRAINT %I',
            nom_contrainte
        );
    END IF;
END $$;
ALTER TABLE clients_paiement_utilisateur
    ADD CONSTRAINT clients_paiement_utilisateur_pkey
    PRIMARY KEY (user_id, prestataire);
-- Un customer prestataire ne se lie jamais à deux utilisateurs.
CREATE UNIQUE INDEX IF NOT EXISTS idx_clients_paiement_reference_unique
    ON clients_paiement_utilisateur (prestataire, reference_client);
ALTER TABLE clients_paiement_utilisateur
    DROP CONSTRAINT IF EXISTS clients_paiement_prestataire_check;
ALTER TABLE clients_paiement_utilisateur
    ADD CONSTRAINT clients_paiement_prestataire_check
    CHECK (prestataire IN ('paypal', 'stripe'));

-- Référence carte unique par utilisateur et prestataire.
DO $$
DECLARE
    nom_contrainte TEXT;
BEGIN
    SELECT conname INTO nom_contrainte
      FROM pg_constraint
     WHERE conrelid = 'cartes_paiement_utilisateur'::regclass
       AND contype = 'u'
       AND pg_get_constraintdef(oid) LIKE '%(user_id, reference_prestataire)%';
    IF nom_contrainte IS NOT NULL THEN
        EXECUTE format(
            'ALTER TABLE cartes_paiement_utilisateur DROP CONSTRAINT %I',
            nom_contrainte
        );
    END IF;
END $$;
CREATE UNIQUE INDEX IF NOT EXISTS idx_cartes_paiement_reference_unique
    ON cartes_paiement_utilisateur (user_id, prestataire, reference_prestataire);
ALTER TABLE cartes_paiement_utilisateur
    DROP CONSTRAINT IF EXISTS cartes_paiement_prestataire_check;
ALTER TABLE cartes_paiement_utilisateur
    ADD CONSTRAINT cartes_paiement_prestataire_check
    CHECK (prestataire IN ('paypal', 'stripe'));
-- Capture Vault, PayPal rend marque et quatre derniers chiffres
-- sans expiration. Expiration remplie à la synchronisation.
ALTER TABLE cartes_paiement_utilisateur
    ALTER COLUMN exp_mois DROP NOT NULL,
    ALTER COLUMN exp_annee DROP NOT NULL;

-- Setup tokens cartes, liés à un utilisateur, empreinte seulement.
-- Le setup token brut ne se stocke jamais. Expiration locale
-- courte, échange refusé après, même si PayPal le garde plus
-- longtemps. Consommation unique, carte résultante gardée pour
-- réponse idempotente si la première réponse se perd.
CREATE TABLE IF NOT EXISTS jetons_configuration_paypal_cartes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    setup_token_hash TEXT NOT NULL UNIQUE
        CHECK (setup_token_hash ~ '^[0-9a-f]{64}$'),
    paypal_customer_id TEXT,
    statut TEXT NOT NULL DEFAULT 'en_attente'
        CHECK (statut IN ('en_attente', 'consomme', 'expire')),
    expire_at TIMESTAMPTZ NOT NULL,
    consomme_at TIMESTAMPTZ,
    carte_id UUID REFERENCES cartes_paiement_utilisateur (id)
        ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_jetons_configuration_paypal_user
    ON jetons_configuration_paypal_cartes (user_id, statut, expire_at);

-- Intention Vault d'une commande d'abonnement ou d'offre.
-- Payeur, consentement d'enregistrement et carte choisie figés à
-- la commande. Capture client et webhook retrouvent le payeur
-- sans session. Aucune carte enregistrée sans consentement figé.
CREATE TABLE IF NOT EXISTS intentions_vault_paypal (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    facture_abonnement_id UUID NOT NULL UNIQUE
        REFERENCES factures_abonnement (id) ON DELETE CASCADE,
    paypal_order_id TEXT UNIQUE,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    enregistrer_carte BOOLEAN NOT NULL DEFAULT false,
    carte_id UUID REFERENCES cartes_paiement_utilisateur (id)
        ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (NOT (enregistrer_carte AND carte_id IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS idx_intentions_vault_paypal_user
    ON intentions_vault_paypal (user_id, created_at DESC);
