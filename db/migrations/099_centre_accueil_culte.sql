-- Migration 099, Centre Accueil culte, 19 décembre 2026.
-- File unique témoignage, nouvelle personne, prière, assistance,
-- urgence discrète. Nom TV masqué par défaut, coordonnées accueil
-- seulement, assistance et urgence jamais projetées.
-- Idempotente. Miroir dans db/schema.sql.

ALTER TYPE user_role ADD VALUE IF NOT EXISTS 'accueil_culte';
ALTER TYPE user_role ADD VALUE IF NOT EXISTS 'regie_culte';

CREATE TABLE IF NOT EXISTS centre_accueil_sessions_qr (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_id      UUID REFERENCES cultes (id) ON DELETE SET NULL,
    jeton_hash    TEXT NOT NULL UNIQUE,
    actif         BOOLEAN NOT NULL DEFAULT TRUE,
    expire_le     TIMESTAMPTZ NOT NULL,
    cree_par      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_centre_accueil_qr_church
    ON centre_accueil_sessions_qr (church_id, actif, expire_le DESC);

CREATE TABLE IF NOT EXISTS centre_accueil_demandes (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id             UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_id              UUID REFERENCES cultes (id) ON DELETE SET NULL,
    type                  TEXT NOT NULL CHECK (type IN
                            ('temoignage','nouvelle_personne','priere',
                             'assistance','urgence_discrete')),
    nom                   TEXT NOT NULL CHECK (char_length(btrim(nom)) BETWEEN 2 AND 120),
    source                TEXT NOT NULL DEFAULT 'accueil' CHECK (source IN
                            ('main_levee','qr_television','accueil')),
    motif                 TEXT CHECK (motif IS NULL OR char_length(motif) <= 500),
    afficher_nom_tv       BOOLEAN NOT NULL DEFAULT FALSE,
    partager_contact      BOOLEAN NOT NULL DEFAULT FALSE,
    telephone             TEXT CHECK (telephone IS NULL OR char_length(telephone) <= 30),
    statut                TEXT NOT NULL DEFAULT 'en_attente' CHECK (statut IN
                            ('en_attente','validee','en_cours','terminee',
                             'reportee','ecartee')),
    ordre                 INT NOT NULL DEFAULT 0,
    visiteur_id           UUID REFERENCES visiteurs (id) ON DELETE SET NULL,
    temoignage_id         UUID REFERENCES temoignages (id) ON DELETE SET NULL,
    client_uuid           TEXT,
    cree_par              UUID REFERENCES users (id) ON DELETE SET NULL,
    valide_par            UUID REFERENCES users (id) ON DELETE SET NULL,
    saluee                BOOLEAN NOT NULL DEFAULT FALSE,
    message_envoye        BOOLEAN NOT NULL DEFAULT FALSE,
    appel_fait            BOOLEAN NOT NULL DEFAULT FALSE,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    terminee_le           TIMESTAMPTZ,
    CHECK (partager_contact OR telephone IS NULL),
    CHECK (type NOT IN ('assistance','urgence_discrete','priere')
           OR afficher_nom_tv = FALSE)
);
CREATE INDEX IF NOT EXISTS idx_centre_accueil_file
    ON centre_accueil_demandes (church_id, statut, ordre, created_at);
CREATE UNIQUE INDEX IF NOT EXISTS uq_centre_accueil_client
    ON centre_accueil_demandes (church_id, client_uuid)
    WHERE client_uuid IS NOT NULL;

ALTER TABLE actions_hors_ligne
  DROP CONSTRAINT IF EXISTS actions_hors_ligne_type_action_check;
ALTER TABLE actions_hors_ligne
  ADD CONSTRAINT actions_hors_ligne_type_action_check CHECK (type_action IN (
    'bureau.membre.creer','bureau.membre.modifier','bureau.membre.statut',
    'bureau.groupe.departement','bureau.groupe.famille','bureau.groupe.cellule',
    'bureau.groupe.affectation','bureau.culte.creer','bureau.culte.modifier',
    'presence.pointer','bureau.presence.retirer','bureau.visiteur.creer',
    'bureau.visiteur.modifier','bureau.visiteur.membre','contribution.creer',
    'bureau.depense.creer','bureau.contribution.statut',
    'bureau.depense.statut','bureau.caisse.mouvement',
    'centre_accueil.creer','centre_accueil.maj'));
