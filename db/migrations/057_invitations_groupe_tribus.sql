-- Migration 057 — invitations de groupe et tribus, 13 décembre 2026.
-- Département, famille, tribu, cellule. Affectation automatique
-- à l'inscription par lien, isolation par church_id.
-- Idempotente. Ne pas appliquer sans le mot d'Axel nommant la base.

CREATE TABLE IF NOT EXISTS tribus (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom TEXT NOT NULL,
    responsable_member_id UUID REFERENCES members (id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, nom)
);
CREATE TABLE IF NOT EXISTS membre_familles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    famille_id UUID NOT NULL REFERENCES familles (id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (member_id, famille_id)
);
CREATE TABLE IF NOT EXISTS membre_tribus (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    tribu_id UUID NOT NULL REFERENCES tribus (id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (member_id, tribu_id)
);
CREATE INDEX IF NOT EXISTS idx_invitations_groupe_church
  ON invitations_groupe (church_id, type_groupe, groupe_id) WHERE actif;
CREATE INDEX IF NOT EXISTS idx_membre_familles_church ON membre_familles (church_id, famille_id);
CREATE INDEX IF NOT EXISTS idx_membre_tribus_church ON membre_tribus (church_id, tribu_id);
