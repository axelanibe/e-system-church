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
