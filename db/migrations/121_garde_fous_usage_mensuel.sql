-- Garde-fous capacité approuvés par Axel le 26 décembre 2026.
-- Compteurs mensuels par église, aucune donnée membre nouvelle.
CREATE TABLE IF NOT EXISTS usage_mensuel_eglise (
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  mois DATE NOT NULL,
  notifications BIGINT NOT NULL DEFAULT 0,
  imports BIGINT NOT NULL DEFAULT 0,
  exports BIGINT NOT NULL DEFAULT 0,
  bande_passante_octets BIGINT NOT NULL DEFAULT 0,
  PRIMARY KEY (church_id, mois)
);

CREATE TABLE IF NOT EXISTS usage_journalier_eglise (
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  jour DATE NOT NULL,
  imports BIGINT NOT NULL DEFAULT 0,
  exports BIGINT NOT NULL DEFAULT 0,
  PRIMARY KEY (church_id, jour)
);
