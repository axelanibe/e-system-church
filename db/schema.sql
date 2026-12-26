-- e-System Church — schéma PostgreSQL (fondation, MVP phase 1)
-- PostgreSQL 16. Appliquer avec : psql "$DATABASE_URL" -f db/schema.sql
-- Règle d'or : TOUTES les requêtes applicatives sont filtrées par church_id
-- (la church de la session). Jamais de lecture inter-églises, sauf les
-- agrégats explicites autorisés pour l'église mère (v_rapports_consolides).

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------------------------------------------------------------------------
-- Églises : arborescence mère / sous-églises (auto-référence)
-- ---------------------------------------------------------------------------
CREATE TYPE church_status AS ENUM ('en_attente', 'active', 'suspendue');

CREATE TABLE churches (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code             TEXT NOT NULL UNIQUE,          -- ex. ESC-0411, code d'invitation (tutelle)
    code_fidele      TEXT NOT NULL UNIQUE,          -- ex. ESC-F-K7M2QX, code fidèle aléatoire (inscription des membres)
    name             TEXT NOT NULL,                 -- nom réel de l'église
    parent_church_id UUID REFERENCES churches (id) ON DELETE RESTRICT,
    city             TEXT,
    country          TEXT NOT NULL DEFAULT 'Côte d’Ivoire',
    address          TEXT,
    phone            TEXT,
    email            TEXT,
    status           church_status NOT NULL DEFAULT 'en_attente',
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- une église ne peut pas être sa propre mère
    CONSTRAINT no_self_parent CHECK (parent_church_id IS NULL OR parent_church_id <> id)
);
CREATE INDEX idx_churches_parent ON churches (parent_church_id);
CREATE INDEX idx_churches_status ON churches (status);

-- Demandes de rattachement : une église demande à rejoindre une mère.
CREATE TYPE rattachement_status AS ENUM ('en_attente', 'acceptee', 'refusee');

-- Codes de tutelle à usage unique (migration 009) : la mère génère un code
-- ESC-T-XXXXXX pour une église qui veut se rattacher à elle. À l'acceptation
-- du rattachement le code passe à `utilise`, automatiquement. Le code
-- permanent ESC-… de l'église n'est pas touché. Définie avant
-- `rattachements`, qui y fait référence.
CREATE TYPE code_tutelle_status AS ENUM ('actif', 'utilise', 'annule');

CREATE TABLE codes_tutelle (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    code       TEXT NOT NULL UNIQUE,
    status     code_tutelle_status NOT NULL DEFAULT 'actif',
    used_by    UUID REFERENCES churches (id) ON DELETE SET NULL,
    used_at    TIMESTAMPTZ,
    created_by UUID,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT code_tutelle_format CHECK (code ~ '^ESC-T-[A-Z0-9]{6}$')
);
CREATE INDEX idx_codes_tutelle_church ON codes_tutelle (church_id);
CREATE INDEX idx_codes_tutelle_code ON codes_tutelle (code);

CREATE TABLE rattachements (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    parent_church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    status          rattachement_status NOT NULL DEFAULT 'en_attente',
    code_tutelle_id UUID REFERENCES codes_tutelle (id) ON DELETE SET NULL,
    decided_by      UUID,                            -- rempli à la décision (voir users)
    decided_at      TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT no_self_rattachement CHECK (church_id <> parent_church_id)
);

-- ---------------------------------------------------------------------------
-- Utilisateurs et rôles (un utilisateur peut appartenir à plusieurs églises,
-- avec un rôle différent dans chacune)
-- ---------------------------------------------------------------------------
CREATE TYPE user_role AS ENUM (
    'super_admin',        -- plateforme e-System Church
    'aide_plateforme',    -- aide de la plateforme (migration 032 : chiffres seulement, pas de gestion des accès)
    'admin_eglise',       -- admin de sa propre église (mère ou sous-église)
    'tresorier',          -- finances de son église
    'responsable_culte',  -- cultes et présences de son église
    'accueil_culte',      -- Centre Accueil culte (migration 099)
    'regie_culte',        -- régie projection culte (migration 099)
    'membre'              -- membre simple
);

CREATE TABLE users (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email         TEXT UNIQUE,                        -- NULL quand le compte
                                                    -- est créé par téléphone
                                                    -- seul (migration 050) ;
                                                    -- UNIQUE accepte
                                                    -- plusieurs NULL
    password_hash TEXT,                             -- argon2id, NULL tant que le mot
                                                    -- de passe n'est pas initialisé
                                                    -- (compte créé par invitation)
    full_name     TEXT NOT NULL,
    phone         TEXT,
    member_id     UUID,                             -- fiche membre liée (modules 15-16),
                                                    -- FK posée après la table members
    totp_secret   TEXT,                             -- 2FA, NULL = non activée
    failed_logins INT NOT NULL DEFAULT 0,
    locked_until  TIMESTAMPTZ,
    token_version INT NOT NULL DEFAULT 0,           -- invalidations de sessions :
                                                    -- +1 à chaque changement de mot
                                                    -- de passe (jetons plus anciens refusés)
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE church_users (
    user_id   UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    role      user_role NOT NULL DEFAULT 'membre',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, church_id)
);
CREATE INDEX idx_church_users_church ON church_users (church_id);

-- Accès Plateforme (migration 032) : droits choisis par le super_admin
-- pour chaque aide. Un seul droit existe aujourd'hui (« chiffres »).
CREATE TABLE acces_plateforme (
    user_id   UUID PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    droits    TEXT[] NOT NULL DEFAULT '{}',
    cree_par  UUID REFERENCES users (id) ON DELETE SET NULL,
    cree_le   TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT acces_plateforme_droits_connus CHECK (droits <@ ARRAY['chiffres']::text[])
);

-- ---------------------------------------------------------------------------
-- Membres d'une église (distincts des comptes utilisateurs : un membre peut
-- ne pas avoir de compte ; la carte QR identifie le membre)
-- ---------------------------------------------------------------------------
CREATE TYPE member_status AS ENUM ('actif', 'nouveau_converti', 'inactif');

CREATE TABLE members (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    user_id     UUID REFERENCES users (id) ON DELETE SET NULL,
    matricule   TEXT NOT NULL,                      -- M-LA-171268-01 (nouveaux numéros, système du permis du Québec) : unique dans tout le système
    full_name   TEXT NOT NULL,
    phone       TEXT,
    email       TEXT,
    birth_date  DATE,
    sexe        TEXT CHECK (sexe IS NULL OR sexe IN ('M', 'F')),  -- migration 011 : règle +50 au mois pour les femmes (matricule)
    department  TEXT,                              -- ex. Louange, Intercession, Jeunesse
    fonction    TEXT,                              -- ex. Pasteur, Chantre… ; NULL = « Aucun »
    poste       TEXT,                              -- ex. Directeur de département, Collaborateur…
    cell_group  TEXT,                              -- cellule / groupe de maison
    photo_url   TEXT,                              -- migration 013 : photo du membre, NULL tant que non renseignée
    date_mariage DATE,                             -- migration 019 : US7, NULL tant que non renseignée
    date_conversion DATE,                         -- migration 019 : US7, NULL tant que non renseignée
    status      member_status NOT NULL DEFAULT 'actif',
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, matricule)
);
CREATE INDEX idx_members_church ON members (church_id);
CREATE INDEX idx_members_name ON members (church_id, full_name);

-- Lien compte ↔ fiche membre (modules 15-16) : la FK ne peut être posée
-- qu'ici, la table members étant définie après users. Un compte = un
-- fidèle au plus ; un fidèle = un compte au plus (les NULL restent libres).
ALTER TABLE users ADD CONSTRAINT fk_users_member
  FOREIGN KEY (member_id) REFERENCES members (id) ON DELETE SET NULL;
ALTER TABLE users ADD CONSTRAINT users_member_id_unique UNIQUE (member_id);
-- Connexion par téléphone (migration 012) : un numéro = un compte, les
-- NULL restent libres (comptes sans téléphone, inscrits par e-mail seul).
ALTER TABLE users ADD CONSTRAINT users_phone_unique UNIQUE (phone);

-- ---------------------------------------------------------------------------
-- Mot de passe et accès fidèle (modules 15-16) : jetons à usage unique et
-- demandes de liaison compte ↔ fiche membre. Miroir de la migration 003.
-- ---------------------------------------------------------------------------
CREATE TABLE auth_tokens (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    token_hash TEXT NOT NULL,                       -- SHA-256 du jeton brut,
                                                    -- jamais le jeton en clair
    type       TEXT NOT NULL CHECK (type IN ('invitation', 'reinitialisation')),
    expires_at TIMESTAMPTZ NOT NULL,
    used_at    TIMESTAMPTZ,
    code_hash  TEXT,                                -- SHA-256 salé du code 6 chiffres
    code_attempts INT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_auth_tokens_user ON auth_tokens (user_id);
CREATE INDEX idx_auth_tokens_hash ON auth_tokens (token_hash);

-- Demandes de réinitialisation, migration 095 : limites persistantes
-- par courriel et par adresse IP, empreintes SHA-256 seulement.
CREATE TABLE password_reset_requests (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email_hash   TEXT NOT NULL,
    ip_hash      TEXT NOT NULL,
    requested_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_password_reset_requests_email_time
    ON password_reset_requests (email_hash, requested_at DESC);
CREATE INDEX idx_password_reset_requests_ip_time
    ON password_reset_requests (ip_hash, requested_at DESC);
CREATE INDEX idx_password_reset_requests_time
    ON password_reset_requests (requested_at);

-- Session gardée (migration 014) : jetons de rafraîchissement, un par
-- appareil, hashés SHA-256, rotation, web 14/30 jours, natif 90/180.
-- ---------------------------------------------------------------------------
CREATE TABLE refresh_tokens (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id       UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    token_hash    TEXT NOT NULL UNIQUE,
    church_id     UUID REFERENCES churches (id) ON DELETE CASCADE,
    channel       TEXT NOT NULL CHECK (channel IN ('web', 'mobile')),
    token_version INT NOT NULL DEFAULT 0,
    expires_at    TIMESTAMPTZ NOT NULL,
    used_at       TIMESTAMPTZ,
    session_created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_refresh_tokens_user ON refresh_tokens (user_id);
CREATE INDEX idx_refresh_tokens_hash ON refresh_tokens (token_hash);

CREATE TABLE member_link_requests (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    member_id  UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    user_id    UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    status     TEXT NOT NULL DEFAULT 'en_attente'
               CHECK (status IN ('en_attente', 'valide', 'refuse')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    decided_by UUID REFERENCES users (id) ON DELETE SET NULL,
    decided_at TIMESTAMPTZ
);
CREATE UNIQUE INDEX idx_link_requests_pending_unique
    ON member_link_requests (member_id) WHERE status = 'en_attente';
CREATE INDEX idx_link_requests_user ON member_link_requests (user_id);
CREATE INDEX idx_link_requests_member ON member_link_requests (member_id);

-- ---------------------------------------------------------------------------
-- Finances : dîmes, offrandes, dons, dépenses (par église, jamais globales)
-- ---------------------------------------------------------------------------
CREATE TYPE contribution_status AS ENUM ('en_attente', 'confirme', 'annule');

CREATE TABLE contributions (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id      UUID REFERENCES members (id) ON DELETE SET NULL,
    -- Migration 025 : le type était un ENUM (contribution_type) ; passé en
    -- TEXT avec CHECK pour accueillir 'cotisation' (ALTER TYPE ADD VALUE
    -- est impossible en migration — transaction implicite).
    type           TEXT NOT NULL
                   CONSTRAINT contributions_type_check
                   CHECK (type IN ('dime', 'offrande', 'don', 'depense', 'cotisation')),
    amount_fcfa    INT NOT NULL CHECK (amount_fcfa > 0),
    payment_method TEXT NOT NULL
                   CONSTRAINT contributions_payment_method_check
                   CHECK (payment_method IN ('wave', 'orange_money', 'mtn_momo', 'especes', 'virement', 'cheque', 'en_nature', 'mobile_money')),
    payment_ref    TEXT,                           -- référence Wave / Orange / MTN
    status         contribution_status NOT NULL DEFAULT 'en_attente',
    received_by    UUID REFERENCES users (id) ON DELETE SET NULL,
    note           TEXT,
    -- Migration 025 : reçu numéroté (REC-AAAA-NNNN, par église et par
    -- année), émis à la validation par le pasteur.
    recu_numero    TEXT,
    recu_emis_le   TIMESTAMPTZ,
    valide_par     UUID REFERENCES users (id) ON DELETE SET NULL,
    -- Migration 054 : date effective, antidatée possible.
    date_contribution DATE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_contributions_church ON contributions (church_id, created_at);
CREATE INDEX idx_contributions_type ON contributions (church_id, type, created_at);
CREATE UNIQUE INDEX IF NOT EXISTS contributions_recu_numero_unique
    ON contributions (church_id, recu_numero) WHERE recu_numero IS NOT NULL;

-- Campagnes de collecte (US2, migration 007) : objectif FCFA strictement
-- positif, période, statut brouillon, active ou cloturee. Le total collecté
-- est la somme des contributions confirmées affectées, calculée à la lecture.
CREATE TABLE IF NOT EXISTS campagnes (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom             TEXT NOT NULL,
    objectif_fcfa   INT NOT NULL CHECK (objectif_fcfa > 0),
    date_debut      DATE NOT NULL,
    date_fin        DATE NOT NULL,
    statut          TEXT NOT NULL DEFAULT 'brouillon'
                    CHECK (statut IN ('brouillon', 'active', 'cloturee')),
    visible_membres BOOLEAN NOT NULL DEFAULT false,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (date_fin > date_debut)
);
CREATE INDEX IF NOT EXISTS idx_campagnes_church ON campagnes (church_id, statut);
ALTER TABLE contributions
  ADD COLUMN IF NOT EXISTS campagne_id UUID REFERENCES campagnes (id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_contributions_campagne ON contributions (campagne_id);

-- ---------------------------------------------------------------------------
-- Cultes, événements et présences (scan QR par matricule)
-- ---------------------------------------------------------------------------
CREATE TABLE events (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    title       TEXT NOT NULL,                      -- ex. « Culte du dimanche »
    description TEXT,
    starts_at   TIMESTAMPTZ NOT NULL,
    ends_at     TIMESTAMPTZ,
    location    TEXT,
    created_by  UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_events_church ON events (church_id, starts_at);

CREATE TYPE attendance_status AS ENUM ('present', 'absent', 'excuse');

CREATE TABLE attendances (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    event_id    UUID NOT NULL REFERENCES events (id) ON DELETE CASCADE,
    member_id   UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    status      attendance_status NOT NULL DEFAULT 'present',
    scanned_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    scanned_by  UUID REFERENCES users (id) ON DELETE SET NULL,
    UNIQUE (event_id, member_id)
);

-- ---------------------------------------------------------------------------
-- Annonces : de l'église mère vers tout son réseau (ou d'une église à ses membres)
-- ---------------------------------------------------------------------------
CREATE TABLE announcements (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    title       TEXT NOT NULL,
    body        TEXT NOT NULL,
    broadcast   BOOLEAN NOT NULL DEFAULT FALSE,     -- TRUE = diffusée aux sous-églises
    created_by  UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_announcements_church ON announcements (church_id, created_at);

-- ---------------------------------------------------------------------------
-- Journal d'audit : qui a fait quoi, dans quelle église (lecture seule)
-- ---------------------------------------------------------------------------
CREATE TABLE audit_logs (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID REFERENCES churches (id) ON DELETE SET NULL,
    user_id     UUID REFERENCES users (id) ON DELETE SET NULL,
    action      TEXT NOT NULL,                      -- ex. 'contribution.confirmee'
    details     JSONB NOT NULL DEFAULT '{}'::jsonb,
    -- T11 : hash chaîné (chaque ligne scelle la précédente).
    hash            TEXT,
    hash_precedent  TEXT,
    seq             BIGSERIAL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_audit_church ON audit_logs (church_id, created_at);
CREATE INDEX IF NOT EXISTS idx_audit_hash ON audit_logs (church_id, created_at, id);

-- T11 : immuabilité du journal d'audit (aucune modification ni
-- suppression). Les lignes créées avant T11 ont un hash NULL.
CREATE OR REPLACE FUNCTION audit_logs_immutable() RETURNS trigger AS $$
BEGIN
  -- Seule exception, purge définitive église : FK passe church_id
  -- à NULL, ligne audit survit, aucun autre champ ne change.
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

DROP TRIGGER IF EXISTS trg_audit_logs_immutable ON audit_logs;
CREATE TRIGGER trg_audit_logs_immutable
  BEFORE UPDATE OR DELETE ON audit_logs
  FOR EACH ROW EXECUTE FUNCTION audit_logs_immutable();

-- ---------------------------------------------------------------------------
-- Historique des imports de fidèles (tranche A) : un rapport par import
-- confirmé. Voir db/migrations/015_import_membres.sql (même définition,
-- pour les bases existantes).
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS imports_membres (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    user_id     UUID REFERENCES users (id) ON DELETE SET NULL,
    nom_fichier TEXT NOT NULL,
    total_lignes INTEGER NOT NULL DEFAULT 0,
    crees       INTEGER NOT NULL DEFAULT 0,
    ignores     INTEGER NOT NULL DEFAULT 0,
    erreurs     JSONB NOT NULL DEFAULT '[]'::jsonb,
    statut      TEXT NOT NULL DEFAULT 'termine'
                CHECK (statut IN ('termine', 'partiel', 'echoue')),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_imports_membres_church
    ON imports_membres (church_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- Attestations annuelles de dons (US3) : une attestation émise est figée,
-- son contenu est copié en JSONB à l'émission. Voir db/migrations/
-- 008_attestations.sql (même définition, pour les bases existantes).
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS attestations (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id      UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    annee          INT NOT NULL CHECK (annee BETWEEN 2000 AND 2100),
    numero         TEXT NOT NULL,
    total_fcfa     INT NOT NULL CHECK (total_fcfa > 0),
    nb_dons        INT NOT NULL CHECK (nb_dons > 0),
    statut         TEXT NOT NULL DEFAULT 'emise' CHECK (statut IN ('emise', 'annulee')),
    remplace_id    UUID REFERENCES attestations (id) ON DELETE SET NULL,
    date_emission  TIMESTAMPTZ NOT NULL DEFAULT now(),
    contenu        JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, annee, numero)
);
CREATE INDEX IF NOT EXISTS idx_attestations_church_annee
    ON attestations (church_id, annee);
CREATE INDEX IF NOT EXISTS idx_attestations_member
    ON attestations (member_id, annee);
CREATE UNIQUE INDEX IF NOT EXISTS idx_attestations_une_emise
    ON attestations (church_id, member_id, annee) WHERE statut = 'emise';

-- ---------------------------------------------------------------------------
-- Vues consolidées pour l'église mère (agrégats uniquement, jamais le détail
-- nominatif d'une antenne sans autorisation explicite). Récursive depuis le
-- 10 novembre 2026 (tranche Plateforme) : une mère voit tous ses
-- descendants, petites-filles comprises, avec leur niveau (1 = sous-église
-- directe, 2 = antenne d'une sous-église, …). eglise_mere_id est la racine
-- du réseau, pas la mère directe.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_rapports_consolides AS
WITH RECURSIVE descendants AS (
    SELECT id AS eglise_id, id AS racine_id, 0 AS niveau
      FROM churches
     UNION ALL
    SELECT c.id, d.racine_id, d.niveau + 1
      FROM churches c
      JOIN descendants d ON c.parent_church_id = d.eglise_id
)
SELECT
    d.racine_id AS eglise_mere_id,
    c.id        AS eglise_id,
    c.name      AS eglise_nom,
    d.niveau    AS niveau,
    (SELECT count(*)::int FROM members m WHERE m.church_id = c.id AND m.status = 'actif') AS membres_actifs,
    (SELECT count(*)::int FROM contributions co
      WHERE co.church_id = c.id AND co.type IN ('dime','offrande','don')
        AND co.status = 'confirme') AS nombre_contributions,
    (SELECT coalesce(sum(amount_fcfa), 0)::int FROM contributions co
      WHERE co.church_id = c.id AND co.type IN ('dime','offrande','don')
        AND co.status = 'confirme') AS total_fcfa
FROM churches c
JOIN descendants d ON d.eglise_id = c.id
WHERE d.racine_id <> c.id;

-- ===========================================================================
-- EXTENSION — « Toutes les fonctionnalités d'une église » (10 novembre 2026)
-- Modules 1 à 12 de docs/fonctionnalites-eglise.md. Règles inchangées :
-- isolation stricte par church_id, rôles par église (voir user_role),
-- audit. Les rôles de la spécification se mappent ainsi sur user_role :
-- pasteur / secrétaire → admin_eglise ; responsable → responsable_culte.
-- Les statuts riches d'un membre (sympathisant, en formation, suspendu,
-- parti) vivent dans membre_statuts (historique) ; members.status garde
-- l'enum d'origine (actif / nouveau_converti / inactif) pour ne pas
-- casser le code existant.
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- Module 1 — Membres (compléter) : familles, statuts, baptêmes, liens,
-- départements, cellules et affectations.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS familles (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id        UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom              TEXT NOT NULL,
    chef_famille_id  UUID REFERENCES members (id) ON DELETE SET NULL,
    adresse          TEXT,
    telephone        TEXT,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_familles_church ON familles (church_id);

CREATE TABLE IF NOT EXISTS membre_statuts (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id     UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    statut        TEXT NOT NULL CHECK (statut IN
                    ('membre','sympathisant','nouveau_converti','en_formation','suspendu','parti','ancien')),
    ancien_statut TEXT,
    motif         TEXT,
    change_par    UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_membre_statuts_church ON membre_statuts (church_id, member_id, created_at);

CREATE TABLE IF NOT EXISTS baptemes (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id        UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id        UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    date_bapteme     DATE NOT NULL,
    lieu             TEXT,
    pasteur          TEXT,
    certificat_numero TEXT,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (member_id)
);
CREATE INDEX IF NOT EXISTS idx_baptemes_church ON baptemes (church_id);

CREATE TABLE IF NOT EXISTS liens_parent_enfant (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id         UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    parent_member_id  UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    enfant_member_id  UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    lien              TEXT NOT NULL CHECK (lien IN ('pere','mere','tuteur','autre')),
    statut            TEXT NOT NULL DEFAULT 'en_attente'
                      CHECK (statut IN ('en_attente','valide','refuse')),
    valide_par        UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (parent_member_id, enfant_member_id),
    CONSTRAINT no_self_lien CHECK (parent_member_id <> enfant_member_id)
);
CREATE INDEX IF NOT EXISTS idx_liens_church ON liens_parent_enfant (church_id, enfant_member_id);

CREATE TABLE IF NOT EXISTS departements (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id             UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom                   TEXT NOT NULL,
    description           TEXT,
    responsable_member_id UUID REFERENCES members (id) ON DELETE SET NULL,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, nom)
);
CREATE INDEX IF NOT EXISTS idx_departements_church ON departements (church_id);

-- Catalogue des fonctions par église (migration 006 ; mêmes listes par
-- défaut que les départements, amorcées à la création de l'église).
CREATE TABLE IF NOT EXISTS fonctions (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom        TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, nom)
);
CREATE INDEX IF NOT EXISTS idx_fonctions_church ON fonctions (church_id);

-- Catalogue des postes par église (migration 006 ; postes d'exemple du
-- document d'architecture, §4 : fonction, département et poste sont trois
-- notions séparées, stockées séparément).
CREATE TABLE IF NOT EXISTS postes (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom        TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, nom)
);
CREATE INDEX IF NOT EXISTS idx_postes_org_church ON postes (church_id);

CREATE TABLE IF NOT EXISTS cellules (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id             UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom                   TEXT NOT NULL,
    quartier              TEXT,
    responsable_member_id UUID REFERENCES members (id) ON DELETE SET NULL,
    jour_reunion          TEXT,
    heure_reunion         TEXT,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_cellules_church ON cellules (church_id);

CREATE TABLE IF NOT EXISTS membre_departements (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id      UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    departement_id UUID NOT NULL REFERENCES departements (id) ON DELETE CASCADE,
    role           TEXT NOT NULL DEFAULT 'membre',
    date_debut     DATE,
    date_fin       DATE,
    statut         TEXT NOT NULL DEFAULT 'active' CHECK (statut IN ('active', 'terminee')),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (member_id, departement_id)
);
CREATE INDEX IF NOT EXISTS idx_membre_departements_church ON membre_departements (church_id, departement_id);

CREATE TABLE IF NOT EXISTS membre_cellules (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id   UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    cellule_id  UUID NOT NULL REFERENCES cellules (id) ON DELETE CASCADE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (member_id, cellule_id)
);
CREATE INDEX IF NOT EXISTS idx_membre_cellules_church ON membre_cellules (church_id, cellule_id);

-- ---------------------------------------------------------------------------
-- Module 2 — Cultes et programmes
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS culte_types (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom            TEXT NOT NULL,
    jour_semaine   INT CHECK (jour_semaine BETWEEN 0 AND 6),
    heure_debut    TEXT,
    duree_minutes  INT CHECK (duree_minutes > 0),
    lieu           TEXT,
    actif          BOOLEAN NOT NULL DEFAULT TRUE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, nom)
);
CREATE INDEX IF NOT EXISTS idx_culte_types_church ON culte_types (church_id);

CREATE TABLE IF NOT EXISTS cultes (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_type_id UUID REFERENCES culte_types (id) ON DELETE SET NULL,
    titre         TEXT NOT NULL,
    date_heure    TIMESTAMPTZ NOT NULL,
    lieu          TEXT,
    orateur       TEXT,
    theme         TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_cultes_church ON cultes (church_id, date_heure);

CREATE TABLE IF NOT EXISTS ordre_culte_items (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_id      UUID NOT NULL REFERENCES cultes (id) ON DELETE CASCADE,
    ordre         INT NOT NULL DEFAULT 0,
    titre         TEXT NOT NULL,
    description   TEXT,
    intervenant   TEXT,
    duree_minutes INT CHECK (duree_minutes > 0),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_ordre_culte_church ON ordre_culte_items (church_id, culte_id, ordre);

CREATE TABLE IF NOT EXISTS evenements_speciaux (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    type        TEXT NOT NULL CHECK (type IN
                  ('mariage','bapteme_eau','dedicace_enfant','funerailles','conference','campagne','jeune','autre')),
    titre       TEXT NOT NULL,
    description TEXT,
    date_debut  TIMESTAMPTZ NOT NULL,
    date_fin    TIMESTAMPTZ,
    lieu        TEXT,
    responsable TEXT,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_evenements_speciaux_church ON evenements_speciaux (church_id, date_debut);

-- ---------------------------------------------------------------------------
-- Module 3 — Présences (pointage aux cultes et réunions ; complète
-- attendances qui reste pour les événements génériques)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS presences (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    event_id   UUID REFERENCES events (id) ON DELETE CASCADE,
    culte_id   UUID REFERENCES cultes (id) ON DELETE CASCADE,
    member_id  UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    statut     attendance_status NOT NULL DEFAULT 'present',
    mode       TEXT NOT NULL DEFAULT 'manuel'
               CHECK (mode IN ('manuel','liste','scan_qr')),
    pointe_par UUID REFERENCES users (id) ON DELETE SET NULL,
    pointe_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT presence_cible CHECK (event_id IS NOT NULL OR culte_id IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS idx_presences_church ON presences (church_id, pointe_at);
CREATE UNIQUE INDEX IF NOT EXISTS idx_presences_event_unique
    ON presences (member_id, event_id) WHERE event_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_presences_culte_unique
    ON presences (member_id, culte_id) WHERE culte_id IS NOT NULL;

-- ---------------------------------------------------------------------------
-- Module 4 — Finances (compléter) : postes, budgets, dépenses, caisse
-- ---------------------------------------------------------------------------
-- Migration 031 (plan comptable) : catégories de dépenses du plan
-- comptable de référence — chaque poste budgétaire pointe vers sa
-- catégorie, et un poste peut être marqué récurrent.
CREATE TABLE IF NOT EXISTS categories_depenses (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code        TEXT NOT NULL UNIQUE CHECK (code ~ '^[0-9]{2}$'),
    nom         TEXT NOT NULL,
    description TEXT,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
INSERT INTO categories_depenses (code, nom, description) VALUES
    ('01', 'Administration', 'Fournitures, télécommunications, frais bancaires'),
    ('02', 'Infrastructures', 'Loyer, eau, électricité, entretien'),
    ('03', 'Culte et spiritualité', 'Louange, communion, matériel de culte'),
    ('04', 'Personnel', 'Salaires, indemnités, formations'),
    ('05', 'Départements', 'Dépenses propres à chaque ministère'),
    ('06', 'Événements', 'Conférences, conventions, retraites'),
    ('07', 'Transport et missions', 'Carburant, déplacements, hébergement'),
    ('08', 'Action sociale', 'Assistance, solidarité, œuvres sociales'),
    ('09', 'Communication et numérique', 'Publicité, logiciels, hébergement web'),
    ('10', 'Imprévus', 'Urgences et dépenses exceptionnelles')
ON CONFLICT (code) DO NOTHING;

CREATE TABLE IF NOT EXISTS postes_budgetaires (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom         TEXT NOT NULL,
    categorie   TEXT NOT NULL CHECK (categorie IN ('recette','depense')),
    description TEXT,
    categorie_id UUID REFERENCES categories_depenses (id) ON DELETE SET NULL,
    est_recurrente BOOLEAN NOT NULL DEFAULT FALSE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, nom)
);
CREATE INDEX IF NOT EXISTS idx_postes_church ON postes_budgetaires (church_id);

CREATE TABLE IF NOT EXISTS budgets (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    poste_id       UUID NOT NULL REFERENCES postes_budgetaires (id) ON DELETE CASCADE,
    annee          INT NOT NULL CHECK (annee BETWEEN 2000 AND 2100),
    montant_prevu  INT NOT NULL CHECK (montant_prevu >= 0),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, poste_id, annee)
);
CREATE INDEX IF NOT EXISTS idx_budgets_church ON budgets (church_id, annee);

CREATE TABLE IF NOT EXISTS depenses (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    poste_id       UUID REFERENCES postes_budgetaires (id) ON DELETE SET NULL,
    montant_fcfa   INT NOT NULL CHECK (montant_fcfa > 0),
    motif          TEXT NOT NULL,
    justificatif_ref TEXT,
    statut         TEXT NOT NULL DEFAULT 'soumise'
                   CHECK (statut IN ('soumise','validee_tresorier','validee_pasteur','payee','refusee')),
    demande_par    UUID REFERENCES users (id) ON DELETE SET NULL,
    valide_par     UUID REFERENCES users (id) ON DELETE SET NULL,
    date_depense   DATE NOT NULL DEFAULT CURRENT_DATE,
    -- Migration 031 (plan comptable) : référence unique par église,
    -- département, mode de paiement, bénéficiaire, responsables, devise.
    reference                TEXT,
    departement_id           UUID REFERENCES departements (id) ON DELETE SET NULL,
    mode_paiement            TEXT CHECK (mode_paiement IN ('especes', 'wave', 'orange_money', 'mtn_money', 'virement', 'cheque')),
    fournisseur_beneficiaire TEXT,
    responsable_depense      TEXT,
    responsable_autorisation TEXT,
    devise                   TEXT NOT NULL DEFAULT 'FCFA',
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_depenses_church ON depenses (church_id, date_depense);
CREATE UNIQUE INDEX IF NOT EXISTS idx_depenses_reference_unique
    ON depenses (church_id, reference);

CREATE TABLE IF NOT EXISTS caisse_mouvements (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id    UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    type         TEXT NOT NULL CHECK (type IN ('entree','sortie')),
    montant_fcfa INT NOT NULL CHECK (montant_fcfa > 0),
    motif        TEXT NOT NULL,
    reference    TEXT,
    -- Migration 025 : origine de l'écriture ('manuelle' par défaut, ou
    -- automatique : 'contribution' / 'depense') et canal (Wave, Orange
    -- Money, MTN, espèces, virement, chèque). Une seule source de vérité
    -- pour la caisse : cette table, manuelle + automatique.
    source       TEXT NOT NULL DEFAULT 'manuelle'
                 CHECK (source IN ('manuelle', 'contribution', 'depense')),
    source_id    UUID,
    canal        TEXT
                 CHECK (canal IN ('wave', 'orange_money', 'mtn_momo', 'especes', 'virement', 'cheque')),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_caisse_church ON caisse_mouvements (church_id, created_at);
CREATE UNIQUE INDEX IF NOT EXISTS caisse_mouvements_source_unique
    ON caisse_mouvements (source, source_id) WHERE source <> 'manuelle';
CREATE INDEX IF NOT EXISTS idx_caisse_canal
    ON caisse_mouvements (church_id, canal, created_at);

-- ---------------------------------------------------------------------------
-- Module 5 — Communication : demandes de prière, messages internes
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS demandes_priere (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id     UUID REFERENCES members (id) ON DELETE SET NULL,
    demandeur_nom TEXT,
    sujet         TEXT NOT NULL,
    details       TEXT,
    confidentiel  BOOLEAN NOT NULL DEFAULT FALSE,
    statut        TEXT NOT NULL DEFAULT 'nouvelle'
                  CHECK (statut IN ('nouvelle','en_cours','terminee')),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_prieres_church ON demandes_priere (church_id, created_at);

CREATE TABLE IF NOT EXISTS messages_internes (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id        UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    expediteur_id    UUID REFERENCES users (id) ON DELETE SET NULL,
    destinataire_id  UUID REFERENCES users (id) ON DELETE SET NULL,
    sujet            TEXT NOT NULL,
    corps            TEXT NOT NULL,
    lu               BOOLEAN NOT NULL DEFAULT FALSE,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_messages_church ON messages_internes (church_id, destinataire_id, created_at);

-- ---------------------------------------------------------------------------
-- Module 6 — Suivi pastoral : parcours des nouveaux convertis, visites,
-- accompagnements
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS parcours_nouveaux (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id   UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    etape       TEXT NOT NULL DEFAULT 'accueil'
                CHECK (etape IN ('accueil','formation','bapteme','integration_cellule','integre')),
    date_etape  DATE,
    note        TEXT,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (member_id)
);
CREATE INDEX IF NOT EXISTS idx_parcours_church ON parcours_nouveaux (church_id, etape);

CREATE TABLE IF NOT EXISTS visites_pastorales (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id    UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id    UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    visiteur_id  UUID REFERENCES users (id) ON DELETE SET NULL,
    date_visite  TIMESTAMPTZ NOT NULL,
    motif        TEXT,
    compte_rendu TEXT,
    type         TEXT CHECK (type IN ('domicile', 'hopital')),  -- migration 024 : visite à domicile ou à l'hôpital, NULL tant que non typée
    lieu         TEXT,                                          -- migration 024 : adresse ou lieu de la visite
    statut       TEXT NOT NULL DEFAULT 'planifiee'
                 CHECK (statut IN ('planifiee','realisee','annulee')),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_visites_church ON visites_pastorales (church_id, date_visite);

CREATE TABLE IF NOT EXISTS accompagnements (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id        UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id        UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    type             TEXT NOT NULL CHECK (type IN ('couple','famille','malade','difficulte','autre')),
    accompagnateur_id UUID REFERENCES users (id) ON DELETE SET NULL,
    description      TEXT,
    priorite         TEXT NOT NULL DEFAULT 'normale' CHECK (priorite IN ('basse','normale','haute','urgente')),  -- migration 024 : priorité du cas
    statut           TEXT NOT NULL DEFAULT 'en_cours' CHECK (statut IN ('en_cours','termine')),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_accompagnements_church ON accompagnements (church_id, statut);

-- ---------------------------------------------------------------------------
-- Module 7 — Départements et serviteurs (départements : voir module 1)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS serviteurs (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id      UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    departement_id UUID NOT NULL REFERENCES departements (id) ON DELETE CASCADE,
    role           TEXT NOT NULL DEFAULT 'serviteur',
    disponibilite  TEXT,
    actif          BOOLEAN NOT NULL DEFAULT TRUE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (member_id, departement_id)
);
CREATE INDEX IF NOT EXISTS idx_serviteurs_church ON serviteurs (church_id, departement_id);

CREATE TABLE IF NOT EXISTS planning_serviteurs (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id    UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    serviteur_id UUID NOT NULL REFERENCES serviteurs (id) ON DELETE CASCADE,
    culte_id     UUID REFERENCES cultes (id) ON DELETE CASCADE,
    event_id     UUID REFERENCES events (id) ON DELETE CASCADE,
    date_service DATE NOT NULL,
    role_service TEXT,
    statut       TEXT NOT NULL DEFAULT 'prevu'
                 CHECK (statut IN ('prevu','confirme','absent')),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_planning_church ON planning_serviteurs (church_id, date_service);

-- ---------------------------------------------------------------------------
-- Module 8 — Enfants et jeunesse
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS classes_enfants (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom        TEXT NOT NULL,
    age_min    INT CHECK (age_min >= 0),
    age_max    INT CHECK (age_max >= age_min),
    salle      TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, nom)
);
CREATE INDEX IF NOT EXISTS idx_classes_church ON classes_enfants (church_id);

CREATE TABLE IF NOT EXISTS enseignants_classes (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    classe_id  UUID NOT NULL REFERENCES classes_enfants (id) ON DELETE CASCADE,
    member_id  UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    role       TEXT NOT NULL DEFAULT 'enseignant' CHECK (role IN ('enseignant','assistant')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (classe_id, member_id)
);
CREATE INDEX IF NOT EXISTS idx_enseignants_church ON enseignants_classes (church_id, classe_id);

CREATE TABLE IF NOT EXISTS autorisations_sorties (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id         UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    enfant_member_id  UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    parent_member_id  UUID REFERENCES members (id) ON DELETE SET NULL,
    activite          TEXT NOT NULL,
    date_sortie       DATE NOT NULL,
    statut            TEXT NOT NULL DEFAULT 'en_attente'
                      CHECK (statut IN ('en_attente','autorisee','refusee')),
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_autorisations_church ON autorisations_sorties (church_id, date_sortie);

CREATE TABLE IF NOT EXISTS activites_jeunesse (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id             UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    titre                 TEXT NOT NULL,
    description           TEXT,
    date_activite         TIMESTAMPTZ NOT NULL,
    lieu                  TEXT,
    responsable_member_id UUID REFERENCES members (id) ON DELETE SET NULL,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_activites_jeunesse_church ON activites_jeunesse (church_id, date_activite);

-- Check-ins enfants, double QR ECODIM : arrivée jumelée bracelet
-- parent-enfant, sortie sécurisée par le code enfant, alerte silencieuse
-- au parent pendant le culte (enregistrement en base, pas de SMS).
-- Miroir de la migration 011.
DO $$ BEGIN
  CREATE TYPE checkin_enfant_statut AS ENUM ('IN_CLASS', 'CHECKED_OUT');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

CREATE TABLE IF NOT EXISTS checkins_enfants (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id         UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    enfant_member_id  UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    parent_member_id  UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    salle             TEXT,
    code_enfant       TEXT NOT NULL,
    allergie          TEXT,
    statut            checkin_enfant_statut NOT NULL DEFAULT 'IN_CLASS',
    alerte            BOOLEAN NOT NULL DEFAULT FALSE,
    alerte_message    TEXT,
    alerte_at         TIMESTAMPTZ,
    date_checkin      DATE NOT NULL DEFAULT CURRENT_DATE,
    checked_in_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    checked_out_at    TIMESTAMPTZ,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    secret_sortie_hash TEXT,
    essais_sortie     INTEGER NOT NULL DEFAULT 0,
    verrou_sortie_jusqua TIMESTAMPTZ,
    CONSTRAINT code_enfant_format CHECK (code_enfant ~ '^KIDS-[A-Z0-9]{4}$'),
    UNIQUE (church_id, date_checkin, enfant_member_id),
    UNIQUE (church_id, date_checkin, code_enfant)
);
CREATE INDEX IF NOT EXISTS idx_checkins_enfants_church_jour
    ON checkins_enfants (church_id, date_checkin);
CREATE INDEX IF NOT EXISTS idx_checkins_enfants_statut
    ON checkins_enfants (church_id, statut);

-- ---------------------------------------------------------------------------
-- Module 9 — Médias et enseignements
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS predications (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    titre          TEXT NOT NULL,
    orateur        TEXT,
    date_predication DATE NOT NULL,
    culte_id       UUID REFERENCES cultes (id) ON DELETE SET NULL,
    serie          TEXT,
    url_audio      TEXT,
    url_video      TEXT,
    duree_minutes  INT CHECK (duree_minutes > 0),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_predications_church ON predications (church_id, date_predication);

CREATE TABLE IF NOT EXISTS plans_lecture (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id    UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom          TEXT NOT NULL,
    description  TEXT,
    duree_jours  INT CHECK (duree_jours > 0),
    actif        BOOLEAN NOT NULL DEFAULT TRUE,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_plans_church ON plans_lecture (church_id);

CREATE TABLE IF NOT EXISTS livres (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    titre       TEXT NOT NULL,
    auteur      TEXT,
    categorie   TEXT,
    isbn        TEXT,
    exemplaires INT NOT NULL DEFAULT 1 CHECK (exemplaires >= 0),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_livres_church ON livres (church_id);

CREATE TABLE IF NOT EXISTS prets_livres (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id           UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    livre_id            UUID NOT NULL REFERENCES livres (id) ON DELETE CASCADE,
    member_id           UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    date_pret           DATE NOT NULL DEFAULT CURRENT_DATE,
    date_retour_prevue  DATE,
    date_retour         DATE,
    statut              TEXT NOT NULL DEFAULT 'en_cours'
                        CHECK (statut IN ('en_cours','rendu','en_retard')),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_prets_church ON prets_livres (church_id, statut);

-- ---------------------------------------------------------------------------
-- Module 10 — Biens et inventaire
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS salles (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom         TEXT NOT NULL,
    capacite    INT CHECK (capacite >= 0),
    description TEXT,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, nom)
);
CREATE INDEX IF NOT EXISTS idx_salles_church ON salles (church_id);

CREATE TABLE IF NOT EXISTS reservations_salles (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    salle_id    UUID NOT NULL REFERENCES salles (id) ON DELETE CASCADE,
    titre       TEXT NOT NULL,
    debut       TIMESTAMPTZ NOT NULL,
    fin         TIMESTAMPTZ NOT NULL,
    reserve_par TEXT,
    statut      TEXT NOT NULL DEFAULT 'confirmee' CHECK (statut IN ('confirmee','annulee')),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT fin_apres_debut CHECK (fin > debut)
);
CREATE INDEX IF NOT EXISTS idx_reservations_church ON reservations_salles (church_id, debut);

CREATE TABLE IF NOT EXISTS materiel (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id             UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom                   TEXT NOT NULL,
    categorie             TEXT,
    quantite              INT NOT NULL DEFAULT 1 CHECK (quantite >= 0),
    etat                  TEXT NOT NULL DEFAULT 'bon'
                          CHECK (etat IN ('bon','a_reparer','hors_service')),
    responsable_member_id UUID REFERENCES members (id) ON DELETE SET NULL,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_materiel_church ON materiel (church_id);

CREATE TABLE IF NOT EXISTS maintenance_materiel (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    materiel_id   UUID NOT NULL REFERENCES materiel (id) ON DELETE CASCADE,
    date_maintenance DATE NOT NULL DEFAULT CURRENT_DATE,
    description   TEXT NOT NULL,
    cout_fcfa     INT CHECK (cout_fcfa >= 0),
    realise_par   TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_maintenance_church ON maintenance_materiel (church_id, materiel_id);

-- ---------------------------------------------------------------------------
-- Tranche T10 — Gouvernance, secrétariat, documents, action sociale
-- (migration 028, même définition).
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS reunions_conseil (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    titre         TEXT NOT NULL,
    date_reunion  TIMESTAMPTZ NOT NULL,
    lieu          TEXT,
    ordre_du_jour TEXT,
    statut        TEXT NOT NULL DEFAULT 'prevue'
                  CHECK (statut IN ('prevue','tenue','annulee')),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_reunions_church ON reunions_conseil (church_id, date_reunion);

CREATE TABLE IF NOT EXISTS decisions (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    reunion_id    UUID REFERENCES reunions_conseil (id) ON DELETE SET NULL,
    titre         TEXT NOT NULL,
    description   TEXT,
    date_decision DATE NOT NULL DEFAULT CURRENT_DATE,
    statut        TEXT NOT NULL DEFAULT 'adoptee'
                  CHECK (statut IN ('adoptee','rejetee','reportee')),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_decisions_church ON decisions (church_id, reunion_id);

CREATE TABLE IF NOT EXISTS mandats (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id   UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    fonction    TEXT NOT NULL,
    date_debut  DATE NOT NULL,
    date_fin    DATE,
    statut      TEXT NOT NULL DEFAULT 'en_cours'
                CHECK (statut IN ('en_cours','termine')),
    decision_id UUID REFERENCES decisions (id) ON DELETE SET NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_mandats_church ON mandats (church_id, statut);

CREATE TABLE IF NOT EXISTS proces_verbaux (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    reunion_id  UUID REFERENCES reunions_conseil (id) ON DELETE SET NULL,
    numero      TEXT,
    contenu     TEXT NOT NULL,
    date_pv     DATE NOT NULL DEFAULT CURRENT_DATE,
    signataire  TEXT,
    statut      TEXT NOT NULL DEFAULT 'brouillon'
                CHECK (statut IN ('brouillon','signe','archive')),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, numero)
);
CREATE INDEX IF NOT EXISTS idx_pv_church ON proces_verbaux (church_id, date_pv);

CREATE TABLE IF NOT EXISTS documents (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    titre         TEXT NOT NULL,
    categorie     TEXT NOT NULL DEFAULT 'autre'
                  CHECK (categorie IN ('statuts','reglement','decision','courrier','modele','autre')),
    sens          TEXT CHECK (sens IN ('entrant','sortant','interne')),
    reference     TEXT,
    fichier_url   TEXT,
    description   TEXT,
    date_document DATE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_documents_church ON documents (church_id, categorie);

CREATE TABLE IF NOT EXISTS beneficiaires (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom        TEXT NOT NULL,
    telephone  TEXT,
    adresse    TEXT,
    besoin     TEXT,
    statut     TEXT NOT NULL DEFAULT 'actif' CHECK (statut IN ('actif','clos')),
    member_id  UUID REFERENCES members (id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_beneficiaires_church ON beneficiaires (church_id, statut);

CREATE TABLE IF NOT EXISTS aides (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id        UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    beneficiaire_id  UUID NOT NULL REFERENCES beneficiaires (id) ON DELETE CASCADE,
    type_aide        TEXT NOT NULL
                     CHECK (type_aide IN ('vivres','financier','medical','autre')),
    montant_fcfa     INT CHECK (montant_fcfa >= 0),
    date_aide        DATE NOT NULL DEFAULT CURRENT_DATE,
    description      TEXT,
    statut           TEXT NOT NULL DEFAULT 'prevue'
                     CHECK (statut IN ('prevue','versee','annulee')),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_aides_church ON aides (church_id, beneficiaire_id);

CREATE TABLE IF NOT EXISTS biens_patrimoine (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom             TEXT NOT NULL,
    categorie       TEXT NOT NULL
                    CHECK (categorie IN ('batiment','terrain','vehicule','equipement','autre')),
    valeur_fcfa     INT CHECK (valeur_fcfa >= 0),
    assurance       TEXT,
    photo_url       TEXT,
    code_inventaire TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, code_inventaire)
);
CREATE INDEX IF NOT EXISTS idx_patrimoine_church ON biens_patrimoine (church_id, categorie);

CREATE TABLE IF NOT EXISTS maintenance_patrimoine (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id        UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    bien_id          UUID NOT NULL REFERENCES biens_patrimoine (id) ON DELETE CASCADE,
    date_maintenance DATE NOT NULL DEFAULT CURRENT_DATE,
    description      TEXT NOT NULL,
    cout_fcfa        INT CHECK (cout_fcfa >= 0),
    realise_par      TEXT,
    depense_id       UUID REFERENCES depenses (id) ON DELETE SET NULL,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_maintenance_patrimoine_church
    ON maintenance_patrimoine (church_id, bien_id);

-- ---------------------------------------------------------------------------
-- Tranche T11 — Socle de confiance (migration 029, même définition) :
-- lectures sensibles, 2FA TOTP, sauvegardes chiffrées, notifications
-- (boîte d'envoi, aucun fournisseur branché), file hors ligne, RLS.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS consultations_sensibles (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    user_id       UUID REFERENCES users (id) ON DELETE SET NULL,
    ressource     TEXT NOT NULL,
    ressource_id  UUID,
    action        TEXT NOT NULL DEFAULT 'lecture',
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_consultations_church
    ON consultations_sensibles (church_id, created_at);

CREATE TABLE IF NOT EXISTS auth_2fa (
    user_id         UUID PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    secret_chiffre  TEXT NOT NULL,
    secret_iv       TEXT NOT NULL,
    secret_tag      TEXT NOT NULL,
    actif           BOOLEAN NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    verified_at     TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_auth_2fa_church ON auth_2fa (church_id, actif);

CREATE TABLE IF NOT EXISTS sauvegardes (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    cree_par        UUID REFERENCES users (id) ON DELETE SET NULL,
    taille_octets   INT NOT NULL CHECK (taille_octets >= 0),
    empreinte       TEXT NOT NULL,
    nb_tables       INT NOT NULL DEFAULT 0 CHECK (nb_tables >= 0),
    tables          TEXT[] NOT NULL DEFAULT '{}',
    contenu_chiffre TEXT NOT NULL,
    iv              TEXT NOT NULL,
    tag             TEXT NOT NULL,
    statut          TEXT NOT NULL DEFAULT 'ok'
                    CHECK (statut IN ('ok', 'restauree')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_sauvegardes_church ON sauvegardes (church_id, created_at);

CREATE TABLE IF NOT EXISTS notifications (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    user_id     UUID REFERENCES users (id) ON DELETE SET NULL,
    canal       TEXT NOT NULL DEFAULT 'push' CHECK (canal IN ('push', 'sms')),
    titre       TEXT NOT NULL,
    message     TEXT NOT NULL,
    statut      TEXT NOT NULL DEFAULT 'en_attente'
                CHECK (statut IN ('en_attente', 'envoyee', 'echouee', 'non_configurée')),
    erreur      TEXT,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    envoyee_at  TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_notifications_church ON notifications (church_id, created_at);

CREATE TABLE IF NOT EXISTS actions_hors_ligne (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    user_id       UUID REFERENCES users (id) ON DELETE SET NULL,
    type_action   TEXT NOT NULL
                  CHECK (type_action IN (
                    'bureau.membre.creer', 'bureau.membre.modifier',
                    'bureau.membre.statut', 'bureau.groupe.departement',
                    'bureau.groupe.famille', 'bureau.groupe.cellule',
                    'bureau.groupe.affectation', 'bureau.culte.creer',
                    'bureau.culte.modifier', 'presence.pointer',
                    'bureau.presence.retirer', 'bureau.visiteur.creer',
                    'bureau.visiteur.modifier', 'bureau.visiteur.membre',
                    'contribution.creer', 'bureau.depense.creer',
                    'bureau.contribution.statut', 'bureau.depense.statut',
                    'bureau.caisse.mouvement')),
    charge        JSONB NOT NULL DEFAULT '{}'::jsonb,
    cle_client    TEXT NOT NULL,
    statut        TEXT NOT NULL DEFAULT 'en_attente'
                  CHECK (statut IN ('en_attente', 'rejouee', 'echouee')),
    erreur        TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    rejoue_at     TIMESTAMPTZ,
    UNIQUE (church_id, cle_client)
);
CREATE INDEX IF NOT EXISTS idx_actions_hors_ligne_church
    ON actions_hors_ligne (church_id, statut, created_at);

-- RLS : deuxième ligne de défense (voir migration 029). Le rôle
-- propriétaire contourne la RLS : aucun comportement actuel ne change.
ALTER TABLE audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE consultations_sensibles ENABLE ROW LEVEL SECURITY;
ALTER TABLE auth_2fa ENABLE ROW LEVEL SECURITY;
ALTER TABLE sauvegardes ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE actions_hors_ligne ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'isolement_eglise' AND tablename = 'audit_logs') THEN
    CREATE POLICY isolement_eglise ON audit_logs
      USING (church_id = current_setting('app.church_id', true)::uuid)
      WITH CHECK (church_id = current_setting('app.church_id', true)::uuid);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'isolement_eglise' AND tablename = 'consultations_sensibles') THEN
    CREATE POLICY isolement_eglise ON consultations_sensibles
      USING (church_id = current_setting('app.church_id', true)::uuid)
      WITH CHECK (church_id = current_setting('app.church_id', true)::uuid);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'isolement_eglise' AND tablename = 'auth_2fa') THEN
    CREATE POLICY isolement_eglise ON auth_2fa
      USING (church_id = current_setting('app.church_id', true)::uuid)
      WITH CHECK (church_id = current_setting('app.church_id', true)::uuid);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'isolement_eglise' AND tablename = 'sauvegardes') THEN
    CREATE POLICY isolement_eglise ON sauvegardes
      USING (church_id = current_setting('app.church_id', true)::uuid)
      WITH CHECK (church_id = current_setting('app.church_id', true)::uuid);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'isolement_eglise' AND tablename = 'notifications') THEN
    CREATE POLICY isolement_eglise ON notifications
      USING (church_id = current_setting('app.church_id', true)::uuid)
      WITH CHECK (church_id = current_setting('app.church_id', true)::uuid);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'isolement_eglise' AND tablename = 'actions_hors_ligne') THEN
    CREATE POLICY isolement_eglise ON actions_hors_ligne
      USING (church_id = current_setting('app.church_id', true)::uuid)
      WITH CHECK (church_id = current_setting('app.church_id', true)::uuid);
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- Module 11 — Rapports et statistiques : vue par église (agrégats)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_stats_eglise AS
SELECT
    c.id AS eglise_id,
    c.name AS eglise_nom,
    (SELECT count(*) FROM members m WHERE m.church_id = c.id AND m.status = 'actif') AS membres_actifs,
    (SELECT count(*) FROM members m WHERE m.church_id = c.id AND m.status = 'nouveau_converti') AS nouveaux_convertis,
    (SELECT count(*) FROM baptemes b WHERE b.church_id = c.id) AS baptemes,
    (SELECT count(*) FROM cultes cu WHERE cu.church_id = c.id
        AND cu.date_heure >= date_trunc('month', now())
        AND cu.date_heure < date_trunc('month', now()) + interval '1 month') AS cultes_mois,
    (SELECT count(*) FROM presences p WHERE p.church_id = c.id
        AND p.statut = 'present'
        AND p.pointe_at >= date_trunc('month', now())) AS presences_mois,
    (SELECT coalesce(sum(amount_fcfa), 0) FROM contributions co
        WHERE co.church_id = c.id AND co.type IN ('dime','offrande','don')
        AND co.status = 'confirme'
        AND co.created_at >= date_trunc('month', now())) AS recettes_mois_fcfa,
    (SELECT coalesce(sum(amount_fcfa), 0) FROM contributions co
        WHERE co.church_id = c.id AND co.type = 'depense'
        AND co.status = 'confirme'
        AND co.created_at >= date_trunc('month', now())) +
    -- Dépenses du module Budget & caisse (hors refusées) du mois courant :
    -- sans elles, le tableau de bord affichait 0 de dépenses.
    (SELECT coalesce(sum(montant_fcfa), 0) FROM depenses d
        WHERE d.church_id = c.id AND d.statut <> 'refusee'
        AND d.date_depense >= date_trunc('month', now())::date
        AND d.date_depense < (date_trunc('month', now()) + interval '1 month')::date) AS depenses_mois_fcfa
FROM churches c;

-- ---------------------------------------------------------------------------
-- Module 12 — Administration : paramètres de l'église
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS eglise_parametres (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL UNIQUE REFERENCES churches (id) ON DELETE CASCADE,
    adresse         TEXT,
    ville           TEXT,
    telephone       TEXT,
    email           TEXT,
    logo_url        TEXT,
    wave_numero     TEXT,
    orange_numero   TEXT,
    mtn_numero      TEXT,
    devise          TEXT NOT NULL DEFAULT 'FCFA',
    fuseau_horaire  TEXT NOT NULL DEFAULT 'Africa/Abidjan',
    -- T10 : signataires configurables, vides par défaut.
    signataire_nominations     TEXT,
    signataire_proces_verbaux  TEXT,
    -- T11 : notifications (aucun fournisseur branché) et sauvegarde auto.
    notification_fournisseur       TEXT,
    notification_cle_chiffree      TEXT,
    notification_cle_iv            TEXT,
    notification_cle_tag           TEXT,
    notification_plafond_mensuel   INT NOT NULL DEFAULT 0,
    notifications_actives          BOOLEAN NOT NULL DEFAULT FALSE,
    sauvegarde_frequence           TEXT NOT NULL DEFAULT 'jamais'
                                   CHECK (sauvegarde_frequence IN ('jamais', 'quotidienne', 'hebdomadaire')),
    sauvegarde_heure               TEXT NOT NULL DEFAULT '03:00',
    sauvegarde_auto_derniere_at    TIMESTAMPTZ,
    sauvegarde_auto_tentative_at   TIMESTAMPTZ,
    sauvegarde_auto_statut         TEXT,
    sauvegarde_auto_erreur         TEXT,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_parametres_church ON eglise_parametres (church_id);

-- ---------------------------------------------------------------------------
-- Module 13 — Identité visuelle, présentation et simplicité d'utilisation :
-- logo, couleur principale, devise et fuseau horaire par église, description
-- et horaires des cultes. ALTER TABLE (et non CREATE) car la table
-- churches existe depuis la fondation ; IF NOT EXISTS = idempotent pour
-- les bases déjà créées.
-- ---------------------------------------------------------------------------
ALTER TABLE churches ADD COLUMN IF NOT EXISTS logo_url TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS couleur_principale TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS devise TEXT NOT NULL DEFAULT 'FCFA';
ALTER TABLE churches ADD COLUMN IF NOT EXISTS fuseau_horaire TEXT NOT NULL DEFAULT 'Africa/Abidjan';
ALTER TABLE churches ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS horaires_cultes JSONB NOT NULL DEFAULT '[]'::jsonb;

-- ---------------------------------------------------------------------------
-- Module 14 — Paiements par pays et clés API de chaque église.
-- Secrets chiffrés (AES-256-GCM, clé serveur PAYMENT_SECRETS_KEY) : la
-- base ne contient que des blobs + une empreinte SHA-256 (pour détecter un
-- changement sans déchiffrer) ; l'API ne renvoie jamais les valeurs,
-- seulement un aperçu masqué (••••1234) stocké à l'écriture.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS fournisseurs_paiement (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code          TEXT NOT NULL UNIQUE,
    nom           TEXT NOT NULL,
    pays          TEXT[] NOT NULL DEFAULT '{}',  -- ex. {CI,SN} ; {*} = partout
    type          TEXT NOT NULL CHECK (type IN ('mobile_money','carte','virement','especes')),
    champs_requis JSONB NOT NULL DEFAULT '[]'::jsonb,
    actif         BOOLEAN NOT NULL DEFAULT TRUE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS eglise_paiements (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    fournisseur_id UUID NOT NULL REFERENCES fournisseurs_paiement (id) ON DELETE CASCADE,
    pays           TEXT NOT NULL,
    libelle        TEXT,
    apercu         TEXT,                          -- ex. ••••1234 (jamais la valeur)
    actif          BOOLEAN NOT NULL DEFAULT TRUE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, fournisseur_id)
);
CREATE INDEX IF NOT EXISTS idx_eglise_paiements_church ON eglise_paiements (church_id);

CREATE TABLE IF NOT EXISTS eglise_paiement_secrets (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    eglise_paiement_id UUID NOT NULL REFERENCES eglise_paiements (id) ON DELETE CASCADE,
    nom_champ         TEXT NOT NULL,
    valeur_chiffree   TEXT NOT NULL,             -- base64 (AES-256-GCM)
    iv                TEXT NOT NULL,             -- hex, 12 octets
    tag               TEXT NOT NULL,             -- hex (authentification GCM)
    empreinte         TEXT NOT NULL,             -- SHA-256 hex de la valeur claire
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (eglise_paiement_id, nom_champ)
);
CREATE INDEX IF NOT EXISTS idx_paiement_secrets_config ON eglise_paiement_secrets (eglise_paiement_id);

-- Migration 026 (webhooks, tranche T8) : journal des événements de
-- paiement reçus (Wave / Orange Money / MTN). Une notification n'est
-- jamais rejouée : (fournisseur, evenement_id) est unique et le statut
-- 'confirme' bloque tout retraitement. On ne stocke ni la charge utile
-- brute ni aucune signature — seulement l'empreinte SHA-256 du corps.
CREATE TABLE IF NOT EXISTS evenements_paiement (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id           UUID REFERENCES churches (id) ON DELETE CASCADE,
    fournisseur         TEXT NOT NULL
                        CHECK (fournisseur IN ('wave', 'orange_money', 'mtn_momo', 'paypal')),
    evenement_id        TEXT NOT NULL,
    contribution_id     UUID REFERENCES contributions (id) ON DELETE SET NULL,
    statut              TEXT NOT NULL DEFAULT 'recu'
                        CHECK (statut IN ('recu', 'confirme', 'ignore', 'rejete', 'a_verifier')),
    montant_fcfa        INT,
    devise              TEXT,
    reference_externe   TEXT,
    payload_hash        TEXT,
    recu_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
    traite_at           TIMESTAMPTZ,
    UNIQUE (fournisseur, evenement_id)
);
CREATE INDEX IF NOT EXISTS idx_evenements_paiement_church
    ON evenements_paiement (church_id, recu_at DESC);
CREATE INDEX IF NOT EXISTS idx_evenements_paiement_contribution
    ON evenements_paiement (contribution_id);

-- Catalogue initial (extensible : ajouter une ligne + un adaptateur).
INSERT INTO fournisseurs_paiement (code, nom, pays, type, champs_requis) VALUES
  ('wave', 'Wave', ARRAY['CI','SN'], 'mobile_money',
   '[{"nom":"api_key","label":"Clé API Wave","secret":true},{"nom":"webhook_secret","label":"Secret de signature du webhook Wave","secret":true,"optionnel":true}]'::jsonb),
  ('orange_money', 'Orange Money', ARRAY['CI','SN'], 'mobile_money',
   '[{"nom":"client_id","label":"Client ID","secret":false},{"nom":"client_secret","label":"Client secret","secret":true},{"nom":"merchant_key","label":"Clé marchand","secret":true}]'::jsonb),
  ('mtn_momo', 'MTN MoMo', ARRAY['CI'], 'mobile_money',
   '[{"nom":"subscription_key","label":"Clé d’abonnement","secret":true},{"nom":"api_user","label":"Utilisateur API","secret":false},{"nom":"api_key","label":"Clé API","secret":true}]'::jsonb),
  ('mpesa', 'M-Pesa', ARRAY['KE'], 'mobile_money',
   '[{"nom":"consumer_key","label":"Consumer Key","secret":false},{"nom":"consumer_secret","label":"Consumer Secret","secret":true},{"nom":"shortcode","label":"Shortcode","secret":false},{"nom":"passkey","label":"Passkey","secret":true}]'::jsonb),
  ('paypal', 'PayPal', ARRAY['INTL'], 'carte',
   '[{"nom":"client_id","label":"Client ID","secret":false},{"nom":"client_secret","label":"Client secret","secret":true}]'::jsonb),
  ('stripe', 'Stripe', ARRAY['INTL'], 'carte',
   '[{"nom":"cle_publique","label":"Clé publique","secret":false},{"nom":"cle_secrete","label":"Clé secrète","secret":true}]'::jsonb),
  ('virement', 'Virement bancaire', ARRAY['*'], 'virement', '[]'::jsonb),
  ('especes', 'Espèces', ARRAY['*'], 'especes', '[]'::jsonb)
ON CONFLICT (code) DO NOTHING;

-- ===========================================================================
-- US1 — Modules activables par église (11 novembre 2026)
-- Une ligne par église et par module activable, avec son état. Absence de
-- ligne = module inactif : à la création d'une église, seuls le noyau
-- (membres, finances, rapports) est actif. Le noyau n'est jamais stocké
-- ici, il est toujours actif. Désactiver ne supprime aucune donnée.
-- Chaque église décide seule pour elle-même ; la mère ne force pas ses
-- antennes. Voir server/src/modules.ts pour le catalogue des codes.
-- ===========================================================================
CREATE TABLE IF NOT EXISTS eglise_modules (
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    module     TEXT NOT NULL CHECK (module IN
                 ('annonces','familles','cultes','presences','budget',
                  'prieres','pastoral','serviteurs','enfants','medias',
                  'biens','parametres','mon_eglise')),
    actif      BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (church_id, module)
);
CREATE INDEX IF NOT EXISTS idx_eglise_modules_church ON eglise_modules (church_id);

-- ===========================================================================
-- Migration 024 — Radar pastoral et rendez-vous (tranche T6, Lot B)
-- Miroir pour les nouvelles bases. Les migrations restent la référence ;
-- ce miroir ne sert qu'au schéma initial (voir server/src/migrate.ts).
-- ===========================================================================
CREATE TABLE IF NOT EXISTS rencontres_accompagnement (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id         UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    accompagnement_id UUID NOT NULL REFERENCES accompagnements (id) ON DELETE CASCADE,
    date_rencontre    DATE NOT NULL,
    note              TEXT,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_rencontres_accompagnement
    ON rencontres_accompagnement (accompagnement_id, date_rencontre);

-- Radar des absences consécutives (3 et +) : vue calculée depuis les
-- présences et les cultes — pas une table. Un culte compte comme une
-- absence quand le membre n'y a pas de pointage « present ». La série
-- s'arrête à la dernière présence ; on ne compte pas les cultes d'avant
-- l'arrivée du membre, ni les cultes à venir. Membres « inactif » exclus.
CREATE OR REPLACE VIEW v_radar_absences AS
SELECT
  m.church_id,
  m.id AS member_id,
  m.full_name AS membre_nom,
  m.matricule AS membre_matricule,
  m.phone AS membre_telephone,
  m.email AS membre_email,
  m.status AS membre_statut,
  (
    SELECT count(*)::int
      FROM cultes c
     WHERE c.church_id = m.church_id
       AND c.date_heure <= now()
       AND c.date_heure > COALESCE(derniere_presence.date_heure, m.created_at)
  ) AS absences_consecutives,
  derniere_presence.date_heure AS derniere_presence
FROM members m
LEFT JOIN LATERAL (
  SELECT max(c2.date_heure) AS date_heure
    FROM cultes c2
    JOIN presences p
      ON p.culte_id = c2.id
     AND p.member_id = m.id
     AND p.statut = 'present'
   WHERE c2.church_id = m.church_id
) derniere_presence ON true
WHERE m.status <> 'inactif';

-- ===========================================================================
-- Migration 025 — Finances complètes, partie serveur (tranche T7, Lot B)
-- Miroir pour les nouvelles bases. Les migrations restent la référence ;
-- ce miroir ne sert qu'au schéma initial (voir server/src/migrate.ts).
-- Les colonnes contributions (recu_numero, recu_emis_le, valide_par, type
-- TEXT) et caisse_mouvements (source, source_id, canal) sont déjà dans les
-- définitions de base ci-dessus ; restent ici les nouvelles tables.
-- ===========================================================================

-- Comptes bancaires par église (virements ; les numéros Wave / Orange /
-- MTN restent dans eglise_parametres).
CREATE TABLE IF NOT EXISTS comptes_bancaires (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id     UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    banque        TEXT NOT NULL,
    titulaire     TEXT,
    numero_compte TEXT,
    type          TEXT NOT NULL DEFAULT 'banque'
                  CHECK (type IN ('banque', 'mobile_money')),
    devise        TEXT NOT NULL DEFAULT 'FCFA',
    actif         BOOLEAN NOT NULL DEFAULT true,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_comptes_bancaires_church
    ON comptes_bancaires (church_id, actif);

-- Cotisations : montant fixé par l'église, une ligne par église. Le suivi
-- payé / reste par membre est calculé depuis les contributions confirmées
-- de type 'cotisation', jamais stocké.
CREATE TABLE IF NOT EXISTS cotisations_config (
    church_id     UUID PRIMARY KEY REFERENCES churches (id) ON DELETE CASCADE,
    montant_fcfa  INT NOT NULL CHECK (montant_fcfa > 0),
    periodicite   TEXT NOT NULL DEFAULT 'mensuelle'
                  CHECK (periodicite IN ('mensuelle', 'annuelle')),
    actif         BOOLEAN NOT NULL DEFAULT true,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Budgets par département, mensuels (comme budgets_mensuels, migration 031).
-- Le réalisé vient des dépenses portées par le département
-- (depenses.departement_id).
CREATE TABLE IF NOT EXISTS budgets_departements (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    departement_id UUID NOT NULL REFERENCES departements (id) ON DELETE CASCADE,
    annee          INT NOT NULL CHECK (annee BETWEEN 2000 AND 2100),
    mois           INT NOT NULL CHECK (mois BETWEEN 1 AND 12),
    montant_prevu  INT NOT NULL CHECK (montant_prevu >= 0),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, departement_id, annee, mois)
);
CREATE INDEX IF NOT EXISTS idx_budgets_departements_church
    ON budgets_departements (church_id, annee, mois);

-- Migration 031 : budgets mensuels (prévisionnel) par église — le miroir
-- de budgets_mensuels ; 8 postes prévisibles sont créés par église dans
-- la migration, le réalisé vient des dépenses (depenses.departement_id).
CREATE TABLE IF NOT EXISTS budgets_mensuels (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    annee          INT NOT NULL CHECK (annee BETWEEN 2000 AND 2100),
    mois           INT NOT NULL CHECK (mois BETWEEN 1 AND 12),
    poste_id       UUID NOT NULL REFERENCES postes_budgetaires (id) ON DELETE CASCADE,
    montant_prevu  INT NOT NULL CHECK (montant_prevu >= 0),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, annee, mois, poste_id)
);
CREATE INDEX IF NOT EXISTS idx_budgets_mensuels_church
    ON budgets_mensuels (church_id, annee, mois);

-- Clôtures de caisse verrouillées : une ligne par église et par mois.
-- Une clôture ne se rouvre ni ne se supprime ; une erreur se corrige par
-- une écriture dans la période en cours. Les mouvements d'un mois clôturé
-- ne se modifient ni ne se suppriment plus (garde serveur).
CREATE TABLE IF NOT EXISTS clotures_caisse (
    id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id          UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    periode            TEXT NOT NULL CHECK (periode ~ '^[0-9]{4}-[0-9]{2}$'),
    solde_calcule_fcfa INT NOT NULL,
    solde_compte_fcfa  INT NOT NULL,
    ecart_fcfa         INT NOT NULL,
    commentaire        TEXT,
    cloture_par        UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, periode)
);
CREATE INDEX IF NOT EXISTS idx_clotures_caisse_church
    ON clotures_caisse (church_id, periode DESC);

-- École biblique (migration 027, tranche T9) : cours, leçons, inscriptions
-- et progressions. Le contenu des cours et des leçons est créé par
-- l'église (admin / responsable de culte), jamais pré-rempli. La Bible
-- (Louis Segond 1910, domaine public) est servie depuis des JSON par
-- livre (server/src/data/bible/lsg1910/), pas depuis la base.
CREATE TABLE IF NOT EXISTS cours_ecole (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    titre       TEXT NOT NULL,
    description TEXT,
    niveau      TEXT CHECK (niveau IN ('debutant', 'intermediaire', 'avance')),
    actif       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_cours_ecole_church
    ON cours_ecole (church_id, actif);

CREATE TABLE IF NOT EXISTS lecons_ecole (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id         UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    cours_id          UUID NOT NULL REFERENCES cours_ecole (id) ON DELETE CASCADE,
    ordre             INT NOT NULL CHECK (ordre > 0),
    titre             TEXT NOT NULL,
    contenu           TEXT,
    reference_biblique TEXT,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (cours_id, ordre)
);
CREATE INDEX IF NOT EXISTS idx_lecons_ecole_cours
    ON lecons_ecole (cours_id, ordre);

CREATE TABLE IF NOT EXISTS inscriptions_ecole (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id        UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    cours_id         UUID NOT NULL REFERENCES cours_ecole (id) ON DELETE CASCADE,
    member_id        UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    statut           TEXT NOT NULL DEFAULT 'inscrit'
                     CHECK (statut IN ('inscrit', 'termine', 'abandonne')),
    date_inscription DATE NOT NULL DEFAULT CURRENT_DATE,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (cours_id, member_id)
);
CREATE INDEX IF NOT EXISTS idx_inscriptions_ecole_cours
    ON inscriptions_ecole (cours_id, member_id);
CREATE INDEX IF NOT EXISTS idx_inscriptions_ecole_membre
    ON inscriptions_ecole (member_id, statut);

CREATE TABLE IF NOT EXISTS progressions_ecole (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    inscription_id UUID NOT NULL REFERENCES inscriptions_ecole (id) ON DELETE CASCADE,
    lecon_id       UUID NOT NULL REFERENCES lecons_ecole (id) ON DELETE CASCADE,
    termine_le     TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (inscription_id, lecon_id)
);
CREATE INDEX IF NOT EXISTS idx_progressions_ecole_inscription
    ON progressions_ecole (inscription_id, lecon_id);

-- ---------------------------------------------------------------------------
-- Tranche T12 — US4 à US17 restantes (migration 030, même définition).
-- Promesses de don avec échéancier, dons en nature, fiche visiteur,
-- alertes pour l'église mère, listes configurables par église,
-- lectures sensibles (US17), consentements, paramètres de transparence,
-- de dîme suggérée et de seuils, archivage des départements.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS promesses (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id        UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id        UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    montant_total_fcfa INT NOT NULL CHECK (montant_total_fcfa > 0),
    date_debut       DATE NOT NULL DEFAULT CURRENT_DATE,
    nb_versements    INT NOT NULL DEFAULT 1 CHECK (nb_versements BETWEEN 1 AND 120),
    periodicite      TEXT NOT NULL DEFAULT 'mensuelle'
                     CHECK (periodicite IN ('mensuelle')),
    statut           TEXT NOT NULL DEFAULT 'en_cours'
                     CHECK (statut IN ('en_cours', 'terminee', 'annulee')),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_promesses_church ON promesses (church_id, member_id, statut);

CREATE TABLE IF NOT EXISTS echeances_promesses (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    promesse_id     UUID NOT NULL REFERENCES promesses (id) ON DELETE CASCADE,
    date_echeance   DATE NOT NULL,
    montant_fcfa    INT NOT NULL CHECK (montant_fcfa > 0),
    statut          TEXT NOT NULL DEFAULT 'en_attente'
                    CHECK (statut IN ('en_attente', 'recu', 'annulee')),
    contribution_id UUID REFERENCES contributions (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_echeances_promesse
    ON echeances_promesses (promesse_id, date_echeance);

CREATE TABLE IF NOT EXISTS dons_nature (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id    UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id    UUID REFERENCES members (id) ON DELETE SET NULL,
    description  TEXT NOT NULL,
    quantite     INT NOT NULL DEFAULT 1 CHECK (quantite >= 0),
    unite        TEXT,
    type_don     TEXT NOT NULL DEFAULT 'materiel'
                 CHECK (type_don IN ('materiel', 'nourriture', 'temps')),
    heures       NUMERIC(6, 2) CHECK (heures IS NULL OR heures >= 0),
    date_don     DATE NOT NULL DEFAULT CURRENT_DATE,
    anonyme      BOOLEAN NOT NULL DEFAULT FALSE,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_dons_nature_church ON dons_nature (church_id, date_don);

CREATE TABLE IF NOT EXISTS visiteurs (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom            TEXT NOT NULL,
    date_venue     DATE NOT NULL DEFAULT CURRENT_DATE,
    telephone      TEXT,
    email          TEXT,
    moyen_contact  TEXT,
    statut         TEXT NOT NULL DEFAULT 'nouveau'
                   CHECK (statut IN ('nouveau', 'recontacte', 'devenu_membre')),
    member_id      UUID REFERENCES members (id) ON DELETE SET NULL,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_visiteurs_church ON visiteurs (church_id, date_venue);

CREATE TABLE IF NOT EXISTS alertes_mere (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    annexe_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    type        TEXT NOT NULL
                CHECK (type IN ('inactive', 'baisse_contributions', 'rapport_manquant')),
    periode     TEXT NOT NULL,
    statut      TEXT NOT NULL DEFAULT 'ouverte'
                CHECK (statut IN ('ouverte', 'traitee')),
    traitee_par UUID REFERENCES users (id) ON DELETE SET NULL,
    traitee_at  TIMESTAMPTZ,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_alertes_mere_church ON alertes_mere (church_id, statut, created_at);
CREATE UNIQUE INDEX IF NOT EXISTS idx_alertes_mere_une_ouverte
    ON alertes_mere (church_id, annexe_id, type) WHERE statut = 'ouverte';

CREATE TABLE IF NOT EXISTS listes_configurables (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    type       TEXT NOT NULL
               CHECK (type IN ('role', 'categorie_depense', 'categorie_recette', 'statut_membre', 'departement')),
    libelle    TEXT NOT NULL,
    niveau     TEXT CHECK (niveau IS NULL OR niveau IN ('admin_eglise', 'tresorier', 'responsable_culte', 'membre')),
    archive    BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, type, libelle)
);
CREATE INDEX IF NOT EXISTS idx_listes_configurables_church
    ON listes_configurables (church_id, type, archive);


ALTER TABLE contributions ADD COLUMN IF NOT EXISTS promesse_id UUID REFERENCES promesses (id) ON DELETE SET NULL;
ALTER TABLE members ADD COLUMN IF NOT EXISTS whatsapp_consentement BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE members ADD COLUMN IF NOT EXISTS sms_repli_consentement BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE members ADD COLUMN IF NOT EXISTS evenements_vie_masques TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE eglise_parametres ADD COLUMN IF NOT EXISTS montant_dime_suggere INT CHECK (montant_dime_suggere IS NULL OR montant_dime_suggere >= 0);
ALTER TABLE eglise_parametres ADD COLUMN IF NOT EXISTS transparence_visible_membres BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE eglise_parametres ADD COLUMN IF NOT EXISTS seuil_inactivite_semaines INT NOT NULL DEFAULT 4 CHECK (seuil_inactivite_semaines > 0);
ALTER TABLE eglise_parametres ADD COLUMN IF NOT EXISTS seuil_baisse_contributions_pct INT NOT NULL DEFAULT 30 CHECK (seuil_baisse_contributions_pct BETWEEN 0 AND 100);
ALTER TABLE departements ADD COLUMN IF NOT EXISTS archive BOOLEAN NOT NULL DEFAULT FALSE;

-- Chaîne de prière (lot 3d, migration 042) : miroir de la migration,
-- comme les tables des migrations anciennes repliées ici. 24 créneaux
-- d'une heure par jour, un membre par créneau, un créneau par membre
-- et par jour, isolation par church_id. Sur une base existante, c'est
-- la migration 042 qui crée la table ; ce miroir ne sert qu'aux bases
-- fraîches, avant `npm run migrate`.
CREATE TABLE IF NOT EXISTS creneaux_priere (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id   UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    jour        DATE NOT NULL,
    heure       SMALLINT NOT NULL CHECK (heure BETWEEN 0 AND 23),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_creneaux_priere_creneau
        UNIQUE (church_id, jour, heure),
    CONSTRAINT uq_creneaux_priere_membre_jour
        UNIQUE (church_id, member_id, jour)
);
CREATE INDEX IF NOT EXISTS idx_creneaux_priere_church_jour
    ON creneaux_priere (church_id, jour, heure);

-- T12 (US13) : statuts de membre configurables. La contrainte figée aux
-- 7 statuts riches de membre_statuts est levée ; la validation passe
-- par la liste configurée de l'église, côté serveur.
DO $$ DECLARE c text; BEGIN
  FOR c IN SELECT conname FROM pg_constraint
            WHERE conrelid = 'membre_statuts'::regclass AND contype = 'c'
              AND (pg_get_constraintdef(oid) LIKE '%statut = ANY%'
                   OR pg_get_constraintdef(oid) LIKE '%statut IN%') LOOP
    EXECUTE 'ALTER TABLE membre_statuts DROP CONSTRAINT ' || quote_ident(c);
  END LOOP;
END $$;

-- ===========================================================================
-- Migration 041 — Témoignages (lot 3c, 22 novembre 2026).
-- Miroir pour les nouvelles bases. Les migrations restent la référence ;
-- ce miroir ne sert qu'au schéma initial (voir server/src/migrate.ts).
-- ===========================================================================
CREATE TABLE IF NOT EXISTS temoignages (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id        UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    auteur_user_id   UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    auteur_member_id UUID REFERENCES members (id) ON DELETE SET NULL,
    auteur_nom       TEXT NOT NULL,
    texte            TEXT NOT NULL DEFAULT '',
    type_media       TEXT NOT NULL CHECK (type_media IN ('texte', 'photo', 'video', 'audio')),
    type_mime        TEXT,
    media_octets     BYTEA,
    media_nom        TEXT,
    statut           TEXT NOT NULL DEFAULT 'en_attente'
                       CHECK (statut IN ('en_attente', 'approuve', 'rejete')),
    motif_rejet      TEXT,
    cree_le          TIMESTAMPTZ NOT NULL DEFAULT now(),
    modere_le        TIMESTAMPTZ,
    modere_par       UUID REFERENCES users (id) ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS idx_temoignages_church_statut
    ON temoignages (church_id, statut, cree_le DESC);
CREATE INDEX IF NOT EXISTS idx_temoignages_auteur
    ON temoignages (auteur_user_id, cree_le DESC);

-- Miroir migrations 054 et 058 (nouvelle application, 13 décembre 2026) :
-- colonnes lues sans condition par le code (login, identité, membres).
-- Idempotent, les migrations restent la voie de production.
ALTER TABLE churches ADD COLUMN IF NOT EXISTS nom_temple TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS temple_reduit TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS abreviation TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS commune TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS pays TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS prefere_temple_reduit BOOLEAN NOT NULL DEFAULT false;
-- Miroir migration 107, modèles rapport pays vérifiés.
ALTER TABLE churches ADD COLUMN IF NOT EXISTS modele_financier TEXT
  CHECK (modele_financier IS NULL OR modele_financier IN
    ('sycebnl','canada_t3010','france_comptes','royaume_uni_annual_return','etats_unis_eglise','belgique_ipm','suisse_formule_7','allemagne_kst1_gem','espagne_modelo_200','italie_redditi_enc','portugal_modelo_22','pays_bas_anbi_eglise','irlande_annual_report','autriche_k2','pologne_cit8','roumanie_etats_financiers','grece_formulaire_n','suede_inkomstdeklaration_3','norvege_organisations','danemark_oplysningsskema','finlande_veroilmoitus_6c','mexique_declaration_annuelle','bresil_ecf_sped','argentine_ganancias','chili_formulario_22_1945','colombie_formulario_110','perou_formulario_710','republique_dominicaine_isfl01','haiti_ong_employeur','coree_publication_reglement','japon_personne_morale_religieuse','philippines_bir_1702','indonesie_spt_badan','inde_form_10b_10bb','australie_acnc_ais','nouvelle_zelande_annual_return','generique'));
ALTER TABLE members ADD COLUMN IF NOT EXISTS annee_naissance_visible BOOLEAN NOT NULL DEFAULT true;

-- Miroir migration 076, pays de facturation lu sans condition au login
-- (chargerEglises, rapport pays). Idempotent, migration voie production.
ALTER TABLE churches ADD COLUMN IF NOT EXISTS pays_facturation_iso TEXT
  CHECK (pays_facturation_iso IS NULL
         OR pays_facturation_iso ~ '^[A-Z]{2}$');
ALTER TABLE churches ADD COLUMN IF NOT EXISTS pays_facturation_date_effet DATE;

-- Miroir migration 086, références automatiques séquentielles.
CREATE TABLE IF NOT EXISTS compteurs_references (
    church_id UUID REFERENCES churches (id) ON DELETE CASCADE,
    portee TEXT NOT NULL,
    type_reference TEXT NOT NULL,
    annee INT NOT NULL,
    dernier INT NOT NULL DEFAULT 0 CHECK (dernier >= 0),
    PRIMARY KEY (portee, type_reference, annee)
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_caisse_reference_auto_unique
    ON caisse_mouvements (church_id, reference)
    WHERE reference LIKE 'CAI-%';
CREATE UNIQUE INDEX IF NOT EXISTS idx_documents_reference_auto_unique
    ON documents (church_id, reference)
    WHERE reference LIKE 'DOC-%';

-- Miroir migration 087, import projection paroles et Bible.
CREATE TABLE IF NOT EXISTS recueils_projection (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom             TEXT NOT NULL CHECK (char_length(btrim(nom)) BETWEEN 1 AND 300),
    description     TEXT CHECK (description IS NULL OR char_length(description) <= 2000),
    langue          TEXT CHECK (langue IS NULL OR char_length(langue) <= 40),
    source          TEXT CHECK (source IS NULL OR char_length(source) <= 500),
    partage_annexes BOOLEAN NOT NULL DEFAULT FALSE,
    cle_client      TEXT NOT NULL CHECK (char_length(cle_client) BETWEEN 1 AND 300),
    lot_id          TEXT CHECK (lot_id IS NULL OR char_length(lot_id) BETWEEN 1 AND 128),
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, cle_client)
);
CREATE INDEX IF NOT EXISTS idx_recueils_projection_church
    ON recueils_projection (church_id, partage_annexes, nom);
CREATE INDEX IF NOT EXISTS idx_recueils_projection_lot
    ON recueils_projection (church_id, lot_id);

CREATE TABLE IF NOT EXISTS chants_projection (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    recueil_id      UUID REFERENCES recueils_projection (id) ON DELETE SET NULL,
    recueil         TEXT CHECK (recueil IS NULL OR char_length(recueil) <= 300),
    titre           TEXT NOT NULL CHECK (char_length(btrim(titre)) BETWEEN 1 AND 300),
    paroles         TEXT NOT NULL CHECK (char_length(btrim(paroles)) BETWEEN 1 AND 200000),
    auteur          TEXT CHECK (auteur IS NULL OR char_length(auteur) <= 300),
    copyright       TEXT CHECK (copyright IS NULL OR char_length(copyright) <= 1000),
    ccli            TEXT CHECK (ccli IS NULL OR char_length(ccli) <= 100),
    langue          TEXT CHECK (langue IS NULL OR char_length(langue) <= 40),
    tonalite        TEXT CHECK (tonalite IS NULL OR char_length(tonalite) <= 40),
    source          TEXT CHECK (source IS NULL OR char_length(source) <= 500),
    partage_annexes BOOLEAN NOT NULL DEFAULT FALSE,
    cle_client      TEXT NOT NULL CHECK (char_length(cle_client) BETWEEN 1 AND 300),
    lot_id          TEXT CHECK (lot_id IS NULL OR char_length(lot_id) BETWEEN 1 AND 128),
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, cle_client)
);
CREATE INDEX IF NOT EXISTS idx_chants_projection_church
    ON chants_projection (church_id, partage_annexes, titre);
CREATE INDEX IF NOT EXISTS idx_chants_projection_lot
    ON chants_projection (church_id, lot_id);
CREATE INDEX IF NOT EXISTS idx_chants_projection_recueil
    ON chants_projection (recueil_id);

CREATE TABLE IF NOT EXISTS versions_bible_importees (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    code            TEXT NOT NULL CHECK (char_length(btrim(code)) BETWEEN 1 AND 60),
    nom             TEXT NOT NULL CHECK (char_length(btrim(nom)) BETWEEN 1 AND 300),
    langue          TEXT CHECK (langue IS NULL OR char_length(langue) <= 40),
    licence         TEXT CHECK (licence IS NULL OR char_length(licence) <= 2000),
    partage_annexes BOOLEAN NOT NULL DEFAULT FALSE,
    cle_client      TEXT NOT NULL CHECK (char_length(cle_client) BETWEEN 1 AND 300),
    lot_id          TEXT CHECK (lot_id IS NULL OR char_length(lot_id) BETWEEN 1 AND 128),
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, cle_client)
);
CREATE INDEX IF NOT EXISTS idx_versions_bible_importees_church
    ON versions_bible_importees (church_id, partage_annexes, code);
CREATE INDEX IF NOT EXISTS idx_versions_bible_importees_lot
    ON versions_bible_importees (church_id, lot_id);

CREATE TABLE IF NOT EXISTS versets_bible_importes (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    version_id UUID NOT NULL REFERENCES versions_bible_importees (id) ON DELETE CASCADE,
    livre      TEXT NOT NULL CHECK (char_length(btrim(livre)) BETWEEN 1 AND 100),
    chapitre   INT NOT NULL CHECK (chapitre BETWEEN 1 AND 200),
    verset     INT NOT NULL CHECK (verset BETWEEN 1 AND 500),
    texte      TEXT NOT NULL CHECK (char_length(btrim(texte)) BETWEEN 1 AND 10000),
    lot_id     TEXT CHECK (lot_id IS NULL OR char_length(lot_id) BETWEEN 1 AND 128),
    created_by UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (version_id, livre, chapitre, verset)
);
CREATE INDEX IF NOT EXISTS idx_versets_bible_importes_version
    ON versets_bible_importes (version_id, livre, chapitre, verset);
CREATE INDEX IF NOT EXISTS idx_versets_bible_importes_lot
    ON versets_bible_importes (church_id, lot_id);

-- Migration 089 — Import général (groupes, finances, reçus, cultes,
-- annexes), 18 décembre 2026. Idempotente.
-- Numéro choisi après contrôle des PR parallèles : 088 pris par la
-- PR 262 (logiciel), 087 dernier sur main 92d3a89.
-- L'import membres existant (imports_membres, migration 015) n'est pas
-- touché. Aucune donnée réelle modifiée par cette migration.

CREATE TABLE IF NOT EXISTS imports_generaux (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id    UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    user_id      UUID REFERENCES users (id) ON DELETE SET NULL,
    type         TEXT NOT NULL
                 CHECK (type IN ('groupes','finances','recus','cultes','annexes')),
    nom_fichier  TEXT NOT NULL,
    total_lignes INTEGER NOT NULL DEFAULT 0,
    crees        INTEGER NOT NULL DEFAULT 0,
    ignores      INTEGER NOT NULL DEFAULT 0,
    erreurs      JSONB NOT NULL DEFAULT '[]'::jsonb,
    totaux       JSONB NOT NULL DEFAULT '{}'::jsonb,
    statut       TEXT NOT NULL DEFAULT 'termine'
                 CHECK (statut IN ('termine','partiel','echoue','annule')),
    annule_le    TIMESTAMPTZ,
    annule_par   UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_imports_generaux_church
    ON imports_generaux (church_id, created_at DESC);

-- Lignes réellement créées par un lot : base de l'annulation, qui ne
-- supprime que ces lignes, jamais des données préexistantes.
CREATE TABLE IF NOT EXISTS import_lignes_creees (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    import_id   UUID NOT NULL REFERENCES imports_generaux (id) ON DELETE CASCADE,
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    table_cible TEXT NOT NULL,
    ligne_id    UUID NOT NULL,
    ordre       INTEGER NOT NULL DEFAULT 0,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_import_lignes_import
    ON import_lignes_creees (import_id, ordre DESC);

-- Justificatifs de reçus importés (PDF ou image, champs relus).
-- Empreinte SHA-256 du fichier : un même fichier ne rentre pas deux fois
-- dans la même église.
CREATE TABLE IF NOT EXISTS recus_justificatifs (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    import_id       UUID REFERENCES imports_generaux (id) ON DELETE SET NULL,
    empreinte       TEXT NOT NULL,
    nom_fichier     TEXT NOT NULL,
    reference       TEXT,
    montant_fcfa    INTEGER CHECK (montant_fcfa IS NULL OR montant_fcfa > 0),
    date_recu       DATE,
    membre_nom      TEXT,
    member_id       UUID REFERENCES members (id) ON DELETE SET NULL,
    contribution_id UUID REFERENCES contributions (id) ON DELETE SET NULL,
    depense_id      UUID REFERENCES depenses (id) ON DELETE SET NULL,
    statut          TEXT NOT NULL DEFAULT 'rattache'
                    CHECK (statut IN ('rattache','cree','ignore')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, empreinte)
);
CREATE INDEX IF NOT EXISTS idx_recus_justificatifs_church
    ON recus_justificatifs (church_id, created_at DESC);

-- Soldes d'ouverture importés : écriture de caisse dédiée, distincte
-- des saisies manuelles et des écritures automatiques existantes.
ALTER TABLE caisse_mouvements
    DROP CONSTRAINT IF EXISTS caisse_mouvements_source_check;
ALTER TABLE caisse_mouvements
    ADD CONSTRAINT caisse_mouvements_source_check
    CHECK (source IN ('manuelle','contribution','depense','solde_ouverture'));


-- Migration 096, régie formation communication.
CREATE TABLE IF NOT EXISTS preparations_predication (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id           UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_id            UUID REFERENCES cultes (id) ON DELETE SET NULL,
    titre               TEXT NOT NULL,
    reference_biblique  TEXT,
    versets             TEXT,
    notes               TEXT,
    date_culte          DATE,
    statut              TEXT NOT NULL DEFAULT 'brouillon'
                        CHECK (statut IN ('brouillon','pret','projete','archive')),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_preparations_predication_church
    ON preparations_predication (church_id, statut, date_culte);

CREATE TABLE IF NOT EXISTS programmes_louange (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_id        UUID REFERENCES cultes (id) ON DELETE SET NULL,
    titre           TEXT NOT NULL,
    date_service    DATE,
    repetition_le   TIMESTAMPTZ,
    chants          TEXT,
    statut          TEXT NOT NULL DEFAULT 'brouillon'
                    CHECK (statut IN ('brouillon','repetition','pret','projete','archive')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_programmes_louange_church
    ON programmes_louange (church_id, statut, date_service);

CREATE TABLE IF NOT EXISTS campagnes_communication (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id           UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    titre               TEXT NOT NULL,
    message             TEXT NOT NULL,
    cible               TEXT NOT NULL DEFAULT 'tous'
                        CHECK (cible IN ('tous','membres','visiteurs','cellule','departement','annexes')),
    cible_detail        TEXT,
    canal               TEXT NOT NULL DEFAULT 'application'
                        CHECK (canal IN ('application','courriel','sms','whatsapp')),
    consentement_requis BOOLEAN NOT NULL DEFAULT TRUE,
    programmee_le       TIMESTAMPTZ,
    statut              TEXT NOT NULL DEFAULT 'brouillon'
                        CHECK (statut IN ('brouillon','programme','envoyee','annulee')),
    destinataires       INTEGER NOT NULL DEFAULT 0 CHECK (destinataires >= 0),
    lectures            INTEGER NOT NULL DEFAULT 0 CHECK (lectures >= 0),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_campagnes_communication_church
    ON campagnes_communication (church_id, statut, programmee_le);

CREATE TABLE IF NOT EXISTS certificats_formation (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    cours_id        UUID REFERENCES cours_ecole (id) ON DELETE SET NULL,
    member_id       UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    titre           TEXT NOT NULL,
    reference       TEXT,
    date_emission   DATE NOT NULL DEFAULT CURRENT_DATE,
    statut          TEXT NOT NULL DEFAULT 'emis'
                    CHECK (statut IN ('emis','archive','revoque')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, reference)
);
CREATE INDEX IF NOT EXISTS idx_certificats_formation_church
    ON certificats_formation (church_id, member_id, statut);

-- Migration 097, pare-feu intelligent ministère.
-- Idempotente. Miroir dans db/schema.sql.

ALTER TABLE churches ADD COLUMN IF NOT EXISTS nom_ministere TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS affiliation_declaree TEXT
  CHECK (affiliation_declaree IS NULL
         OR affiliation_declaree IN ('independante', 'annexe', 'inconnu'));

CREATE INDEX IF NOT EXISTS idx_churches_racines_actives
    ON churches (status) WHERE parent_church_id IS NULL;

CREATE TABLE IF NOT EXISTS demandes_pare_feu_ministere (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    type                TEXT NOT NULL CHECK (type IN ('annexe', 'distincte')),
    statut              TEXT NOT NULL DEFAULT 'en_attente'
                        CHECK (statut IN ('en_attente', 'acceptee', 'refusee')),
    mere_id             UUID REFERENCES churches (id) ON DELETE SET NULL,
    niveau              TEXT NOT NULL CHECK (niveau IN ('exact', 'fort')),
    signaux             JSONB NOT NULL DEFAULT '[]'::jsonb,
    affiliation         TEXT NOT NULL DEFAULT 'inconnu'
                        CHECK (affiliation IN ('independante', 'annexe', 'inconnu')),
    eglise_nom          TEXT NOT NULL,
    nom_ministere       TEXT,
    nom_temple          TEXT,
    ville               TEXT NOT NULL,
    pays                TEXT,
    pays_iso            TEXT,
    adresse             TEXT,
    telephone_eglise    TEXT,
    courriel_eglise     TEXT,
    admin_nom           TEXT NOT NULL,
    admin_email         TEXT NOT NULL,
    admin_telephone     TEXT,
    mot_de_passe_hash   TEXT NOT NULL,
    membres_estimes     INTEGER CHECK (membres_estimes IS NULL OR membres_estimes >= 0),
    preuves             JSONB NOT NULL DEFAULT '[]'::jsonb,
    document_nom        TEXT,
    document_contenu    BYTEA,
    document_taille     INTEGER CHECK (document_taille IS NULL
                                       OR document_taille BETWEEN 0 AND 2097152),
    motif_refus         TEXT,
    decide_par          UUID REFERENCES users (id) ON DELETE SET NULL,
    decide_le           TIMESTAMPTZ,
    eglise_creee_id     UUID REFERENCES churches (id) ON DELETE SET NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_demandes_pare_feu_statut
    ON demandes_pare_feu_ministere (statut, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_demandes_pare_feu_mere
    ON demandes_pare_feu_ministere (mere_id, statut);
-- Une seule demande en attente par courriel d'admin.
CREATE UNIQUE INDEX IF NOT EXISTS idx_demandes_pare_feu_email_attente
    ON demandes_pare_feu_ministere (lower(admin_email))
    WHERE statut = 'en_attente';
-- Migration 098, certificats templates logiciel.
CREATE TABLE IF NOT EXISTS certificats_modeles (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    usage           TEXT NOT NULL
                    CHECK (usage IN ('bapteme','anniversaire','mariage','diplome','promotion')),
    nom             TEXT NOT NULL,
    template        TEXT NOT NULL,
    configuration   JSONB NOT NULL DEFAULT '{}'::jsonb,
    defaut_usage    TEXT
                    CHECK (defaut_usage IS NULL OR defaut_usage = usage),
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_certificats_modeles_church
    ON certificats_modeles (church_id, usage, updated_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_certificats_modele_defaut_unique
    ON certificats_modeles (church_id, defaut_usage)
    WHERE defaut_usage IS NOT NULL;

CREATE TABLE IF NOT EXISTS certificats_registre (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    modele_id       UUID REFERENCES certificats_modeles (id) ON DELETE SET NULL,
    member_id       UUID REFERENCES members (id) ON DELETE SET NULL,
    lot_id          UUID NOT NULL,
    usage           TEXT NOT NULL
                    CHECK (usage IN ('bapteme','anniversaire','mariage','diplome','promotion')),
    template        TEXT NOT NULL,
    numero          TEXT NOT NULL,
    jeton_verification UUID NOT NULL DEFAULT gen_random_uuid(),
    nom             TEXT NOT NULL,
    source          TEXT NOT NULL DEFAULT 'manuel'
                    CHECK (source IN ('compte','manuel','promotion')),
    promotion       TEXT,
    statut          TEXT NOT NULL DEFAULT 'emis'
                    CHECK (statut IN ('emis','imprime','remis','archive','revoque')),
    date_emission   DATE NOT NULL DEFAULT CURRENT_DATE,
    contenu         JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (numero),
    UNIQUE (jeton_verification)
);
CREATE INDEX IF NOT EXISTS idx_certificats_registre_church
    ON certificats_registre (church_id, usage, statut, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_certificats_registre_lot
    ON certificats_registre (church_id, lot_id);
CREATE INDEX IF NOT EXISTS idx_certificats_registre_numero
    ON certificats_registre (numero);

CREATE TABLE IF NOT EXISTS certificats_idempotence (
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    cle             TEXT NOT NULL,
    empreinte       TEXT NOT NULL,
    reponse         JSONB NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (church_id, cle)
);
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
    texte_tv              TEXT CHECK (texte_tv IS NULL OR char_length(texte_tv) <= 160),
    assigne_a             UUID REFERENCES users (id) ON DELETE SET NULL,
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
CREATE INDEX IF NOT EXISTS idx_centre_accueil_assigne
    ON centre_accueil_demandes (church_id, assigne_a, statut);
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
-- Projection depuis la tablette, maquette validée par Axel le 19 décembre 2026.
-- Appairage QR temporaire révocable, file validation régie,
-- pasteur principal (compte admin église) projection directe confirmée,
-- journal gardé, périmètre église strict.
CREATE TABLE IF NOT EXISTS projection_tablette_reglages (
  church_id UUID PRIMARY KEY REFERENCES churches(id) ON DELETE CASCADE,
  direct_pasteur BOOLEAN NOT NULL DEFAULT TRUE,
  maj_le TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS projection_tablette_sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  code_hash TEXT NOT NULL,
  jeton_hash TEXT NOT NULL,
  cree_par UUID REFERENCES users(id) ON DELETE SET NULL,
  code_expire_le TIMESTAMPTZ NOT NULL,
  appaire_user UUID REFERENCES users(id) ON DELETE SET NULL,
  appaire_role TEXT,
  appareil TEXT NOT NULL DEFAULT '',
  appaire_le TIMESTAMPTZ,
  session_expire_le TIMESTAMPTZ,
  revoquee BOOLEAN NOT NULL DEFAULT FALSE,
  cree_le TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_proj_tab_sessions_eglise
  ON projection_tablette_sessions (church_id, cree_le DESC);

CREATE TABLE IF NOT EXISTS projection_tablette_demandes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  session_id UUID REFERENCES projection_tablette_sessions(id) ON DELETE SET NULL,
  envoyeur UUID REFERENCES users(id) ON DELETE SET NULL,
  envoyeur_nom TEXT NOT NULL DEFAULT '',
  envoyeur_role TEXT NOT NULL DEFAULT '',
  type TEXT NOT NULL CHECK (type IN ('photo','image','video','pdf','presentation')),
  titre TEXT NOT NULL,
  nom_fichier TEXT NOT NULL DEFAULT '',
  mime TEXT NOT NULL DEFAULT '',
  taille BIGINT NOT NULL DEFAULT 0 CHECK (taille >= 0),
  place TEXT NOT NULL DEFAULT 'plein_ecran'
    CHECK (place IN ('plein_ecran','bas_ecran','cote_droit')),
  statut TEXT NOT NULL DEFAULT 'en_attente'
    CHECK (statut IN ('en_attente','validee','projetee','plus_tard','refusee','terminee')),
  direct BOOLEAN NOT NULL DEFAULT FALSE,
  transport TEXT NOT NULL DEFAULT 'internet'
    CHECK (transport IN ('local','internet')),
  chemin_stockage TEXT,
  client_uuid TEXT,
  cree_le TIMESTAMPTZ NOT NULL DEFAULT now(),
  maj_le TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_proj_tab_demandes_file
  ON projection_tablette_demandes (church_id, statut, cree_le);
CREATE UNIQUE INDEX IF NOT EXISTS idx_proj_tab_demandes_client
  ON projection_tablette_demandes (church_id, client_uuid)
  WHERE client_uuid IS NOT NULL;

CREATE TABLE IF NOT EXISTS projection_tablette_journal (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  demande_id UUID REFERENCES projection_tablette_demandes(id) ON DELETE SET NULL,
  user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  action TEXT NOT NULL,
  detail TEXT NOT NULL DEFAULT '',
  cree_le TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_proj_tab_journal_eglise
  ON projection_tablette_journal (church_id, cree_le DESC);

-- Migration 104, Bienvenue adresse consentement WhatsApp.
ALTER TABLE churches ADD COLUMN IF NOT EXISTS annuaire_visibilite TEXT
    NOT NULL DEFAULT 'masque'
    CHECK (annuaire_visibilite IN ('masque', 'approximatif', 'exact'));
ALTER TABLE churches ADD COLUMN IF NOT EXISTS bienvenue_active BOOLEAN
    NOT NULL DEFAULT FALSE;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS bienvenue_rayon_metres INTEGER
    NOT NULL DEFAULT 150 CHECK (bienvenue_rayon_metres BETWEEN 50 AND 500);
ALTER TABLE churches ADD COLUMN IF NOT EXISTS annuaire_visibilite_demandee TEXT
    CHECK (annuaire_visibilite_demandee IS NULL OR annuaire_visibilite_demandee IN
        ('masque', 'approximatif', 'exact'));
ALTER TABLE churches ADD COLUMN IF NOT EXISTS annuaire_consentement_at TIMESTAMPTZ;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS annuaire_consentement_par UUID
    REFERENCES users (id) ON DELETE SET NULL;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_source TEXT
    CHECK (adresse_source IS NULL OR adresse_source IN
        ('manuel', 'localise_moi', 'lien_map'));
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_precision_metres INTEGER
    CHECK (adresse_precision_metres IS NULL
           OR adresse_precision_metres BETWEEN 1 AND 100000);
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_lien_map TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_place_id TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_revendication_statut TEXT
    NOT NULL DEFAULT 'non_demandee'
    CHECK (adresse_revendication_statut IN
        ('non_demandee', 'en_attente', 'verifiee', 'refusee'));
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_revendication_at TIMESTAMPTZ;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS adresse_revendication_par UUID
    REFERENCES users (id) ON DELETE SET NULL;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS whatsapp_numero TEXT
    CHECK (whatsapp_numero IS NULL OR whatsapp_numero ~ '^[1-9][0-9]{7,14}$');
ALTER TABLE churches ADD COLUMN IF NOT EXISTS whatsapp_consentement BOOLEAN
    NOT NULL DEFAULT FALSE;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS whatsapp_consentement_at TIMESTAMPTZ;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS whatsapp_consentement_par UUID
    REFERENCES users (id) ON DELETE SET NULL;

-- Une fiche map revendiquée vérifiée ne peut appartenir à deux églises.
CREATE UNIQUE INDEX IF NOT EXISTS idx_churches_adresse_place_id_verifie
    ON churches (adresse_place_id)
    WHERE adresse_place_id IS NOT NULL
      AND adresse_revendication_statut = 'verifiee';
CREATE INDEX IF NOT EXISTS idx_churches_annuaire_visibilite
    ON churches (annuaire_visibilite)
    WHERE annuaire_visibilite <> 'masque';

-- Miroir migration 105, cycle suppression église.
-- Désactivation réversible, suppression avec grâce de 30 jours,
-- contestation Plateforme, annexes jamais supprimées en cascade,
-- factures légales anonymisées conservées 10 ans.
-- Idempotente. Aucune donnée existante supprimée.

ALTER TABLE churches
  ADD COLUMN IF NOT EXISTS cycle_etat TEXT NOT NULL DEFAULT 'active'
    CHECK (cycle_etat IN ('active','desactivee','suppression_en_cours','suspendue_plateforme')),
  ADD COLUMN IF NOT EXISTS cycle_statut_avant church_status,
  ADD COLUMN IF NOT EXISTS cycle_maj_le TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS cycle_maj_par UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS cycle_desactivation_duree TEXT
    CHECK (cycle_desactivation_duree IS NULL OR cycle_desactivation_duree IN ('7_jours','30_jours','sans_date'));

CREATE INDEX IF NOT EXISTS idx_churches_cycle_etat
  ON churches (cycle_etat);

CREATE TABLE IF NOT EXISTS demandes_suppression_eglise (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  -- Pas de FK : la trace survit à la purge définitive.
  church_id UUID NOT NULL,
  eglise_nom TEXT NOT NULL,
  eglise_code TEXT NOT NULL,
  parent_church_id UUID,
  origine TEXT NOT NULL CHECK (origine IN ('eglise','plateforme')),
  statut TEXT NOT NULL DEFAULT 'en_grace'
    CHECK (statut IN ('proposee','en_grace','annulee','contestee','executee','refusee')),
  raison TEXT,
  motif_plateforme TEXT,
  danger_prouve BOOLEAN NOT NULL DEFAULT false,
  demande_par UUID REFERENCES users(id) ON DELETE SET NULL,
  demandee_le TIMESTAMPTZ NOT NULL DEFAULT now(),
  effective_le TIMESTAMPTZ,
  annulee_le TIMESTAMPTZ,
  annulee_par UUID REFERENCES users(id) ON DELETE SET NULL,
  executee_le TIMESTAMPTZ,
  export_propose_le TIMESTAMPTZ,
  decisions_annexes JSONB NOT NULL DEFAULT '[]'::jsonb,
  contestation_motif TEXT,
  contestee_le TIMESTAMPTZ,
  contestee_par UUID REFERENCES users(id) ON DELETE SET NULL,
  contestation_decision TEXT CHECK (
    contestation_decision IS NULL OR contestation_decision IN ('en_attente','acceptee','refusee')
  ),
  contestation_decidee_le TIMESTAMPTZ,
  contestation_decidee_par UUID REFERENCES users(id) ON DELETE SET NULL,
  parcours TEXT NOT NULL DEFAULT 'eglise'
    CHECK (parcours IN ('eglise','plateforme_ordinaire','plateforme_urgence')),
  destination_rattachement_id UUID
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_suppression_eglise_active_unique
  ON demandes_suppression_eglise (church_id)
  WHERE statut IN ('proposee','en_grace','contestee');

CREATE INDEX IF NOT EXISTS idx_suppression_eglise_due
  ON demandes_suppression_eglise (statut, effective_le);

-- Courriel suppression définitive ordinaire, reprise après échec.
CREATE TABLE IF NOT EXISTS courriels_suppression_eglise (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  demande_id UUID NOT NULL REFERENCES demandes_suppression_eglise(id) ON DELETE CASCADE,
  church_id UUID NOT NULL,
  eglise_nom TEXT NOT NULL,
  eglise_code TEXT NOT NULL,
  destinataire_email TEXT NOT NULL,
  destinataire_role TEXT NOT NULL CHECK (destinataire_role = 'admin_eglise'),
  type_courriel TEXT NOT NULL DEFAULT 'suppression',
  sujet TEXT NOT NULL,
  corps TEXT NOT NULL,
  statut TEXT NOT NULL DEFAULT 'en_attente' CHECK (statut IN ('en_attente','envoye','echec')),
  tentatives INTEGER NOT NULL DEFAULT 0 CHECK (tentatives >= 0),
  derniere_erreur TEXT,
  prochain_essai_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  envoye_le TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (demande_id, destinataire_email, type_courriel)
);
CREATE INDEX IF NOT EXISTS idx_courriels_suppression_reprise
  ON courriels_suppression_eglise (statut, prochain_essai_at)
  WHERE statut IN ('en_attente','echec');

CREATE TABLE IF NOT EXISTS factures_legales_archive (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  facture_id UUID NOT NULL UNIQUE,
  eglise_code_hash TEXT NOT NULL,
  numero TEXT NOT NULL,
  montant_fcfa INTEGER NOT NULL CHECK (montant_fcfa >= 0),
  montant_devise NUMERIC,
  devise TEXT,
  duree_annees INTEGER,
  statut TEXT NOT NULL,
  emise_le TIMESTAMPTZ,
  payee_le TIMESTAMPTZ,
  archivee_le TIMESTAMPTZ NOT NULL DEFAULT now(),
  conservation_jusqu_au DATE NOT NULL DEFAULT (CURRENT_DATE + INTERVAL '10 years')::date
);

CREATE INDEX IF NOT EXISTS idx_factures_legales_archive_conservation
  ON factures_legales_archive (conservation_jusqu_au);

COMMENT ON TABLE factures_legales_archive IS
  'Factures anonymisées après suppression église, conservation minimale 10 ans, aucun nom ni contact.';


CREATE TABLE IF NOT EXISTS demandes_transfert_annexe (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  annexe_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  ancienne_mere_id UUID,
  destination_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  statut TEXT NOT NULL DEFAULT 'en_attente'
    CHECK (statut IN ('en_attente','acceptee','refusee','annulee')),
  demande_par UUID REFERENCES users(id) ON DELETE SET NULL,
  decidee_par UUID REFERENCES users(id) ON DELETE SET NULL,
  demandee_le TIMESTAMPTZ NOT NULL DEFAULT now(),
  decidee_le TIMESTAMPTZ
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_transfert_annexe_attente_unique
  ON demandes_transfert_annexe (annexe_id) WHERE statut='en_attente';


-- Miroir migration 110, comptabilité mondiale partie double.
-- Idempotent, la migration reste la voie de production.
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
