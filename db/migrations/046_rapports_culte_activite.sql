-- 046_rapports_culte_activite.sql — Rapports de culte / d’activité
-- (tranche T3, maquette admin ESC, 30 novembre 2026).
--
-- Aucun rapport de culte ni d’activité n’existait : `rapports.ts` ne
-- porte que des rapports financiers et d’annexe. Nouvelle table,
-- section séparée de la programmation des cultes et des activités.
--
-- Les chiffres du rapport (présences, confirmations, contributions)
-- sont calculés À LA LECTURE par la route, jamais stockés : aucune
-- écriture en base lors d’une lecture (règle d’or read-heavy). Le
-- rapport lui-même est une écriture explicite de l’administrateur
-- (création volontaire), pas un effet de lecture.
--
-- Contributions : la table `contributions` n’a AUCUN lien avec un
-- culte ou une activité (ni culte_id, ni activite_id), seulement
-- `created_at`. La route les rattache donc au JOUR de l’événement
-- (created_at le jour de date_heure) et l’indique clairement dans la
-- réponse (`contributions_note`). Rien n’est inventé.
--
-- Idempotente (IF NOT EXISTS). Miroir : aucune, le schéma initial ne
-- reflète pas les migrations (voir db/migrations/README.md).

CREATE TABLE IF NOT EXISTS rapports_culte_activite (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id    UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    type         TEXT NOT NULL CHECK (type IN ('culte', 'activite')),
    culte_id     UUID REFERENCES cultes (id) ON DELETE CASCADE,
    activite_id  UUID REFERENCES activites (id) ON DELETE CASCADE,
    compte_rendu TEXT NOT NULL,
    signataire   TEXT,
    created_by   UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- Exactement un des deux liens renseigné, selon le type.
    CONSTRAINT rapport_culte_activite_cible CHECK (
        (type = 'culte' AND culte_id IS NOT NULL AND activite_id IS NULL)
        OR
        (type = 'activite' AND activite_id IS NOT NULL AND culte_id IS NULL)
    )
);

CREATE INDEX IF NOT EXISTS idx_rapports_culte_activite_church
    ON rapports_culte_activite (church_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_rapports_culte_activite_culte
    ON rapports_culte_activite (culte_id) WHERE culte_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_rapports_culte_activite_activite
    ON rapports_culte_activite (activite_id) WHERE activite_id IS NOT NULL;
