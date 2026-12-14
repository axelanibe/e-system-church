-- Carte de crédit enregistrée chez le prestataire seulement.
-- Aucun numéro complet, aucun CVC, dans application ni serveur.
-- Seuls marque, quatre derniers chiffres et expiration sont gardés.
CREATE TABLE IF NOT EXISTS clients_paiement_utilisateur (
    user_id UUID PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    prestataire TEXT NOT NULL DEFAULT 'stripe',
    reference_client TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS cartes_paiement_utilisateur (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    prestataire TEXT NOT NULL DEFAULT 'stripe',
    reference_prestataire TEXT NOT NULL,
    marque TEXT NOT NULL,
    derniers_quatre CHAR(4) NOT NULL CHECK (derniers_quatre ~ '^[0-9]{4}$'),
    exp_mois INTEGER NOT NULL CHECK (exp_mois BETWEEN 1 AND 12),
    exp_annee INTEGER NOT NULL CHECK (exp_annee BETWEEN 2024 AND 2100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, reference_prestataire)
);
CREATE INDEX IF NOT EXISTS idx_cartes_paiement_user
    ON cartes_paiement_utilisateur (user_id, created_at DESC);
