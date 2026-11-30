-- 045_culte_moderateur.sql — Modérateur d'un culte (tranche T2,
-- maquette admin ESC, 30 novembre 2026).
--
-- La table `cultes` porte déjà `orateur` (défini par le Conducteur
-- choisi au formulaire, obligatoire) et `theme` (migration 001).
-- Il manquait le modérateur : colonne TEXT facultative, nom du membre
-- choisi au formulaire, comme l'orateur. Aucune écriture en base lors
-- d'une lecture (règle d'or read-heavy) : la colonne est lue telle
-- quelle par les routes, jamais remplie à la lecture.
--
-- Idempotente (IF NOT EXISTS). Miroir : aucune, le schéma initial ne
-- reflète pas les migrations (voir db/migrations/README.md).

ALTER TABLE IF EXISTS cultes
    ADD COLUMN IF NOT EXISTS moderateur TEXT;
