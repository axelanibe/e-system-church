-- 047_canal_version.sql — Canal de version de l’église (tranche T4,
-- maquette admin ESC, 30 novembre 2026).
--
-- La bascule de version n’existait pas : la maquette ne la définit que
-- par une ligne du tiroir (« Qualité et bascule »). Lecture la plus
-- directe : le choix du canal de version de l’église, « stable » par
-- défaut, « bêta » en option, enregistré sur la ligne des paramètres
-- de l’église (`eglise_parametres`), comme les autres paramètres.
-- Exposé par les routes de paramètres existantes (`GET /parametres`
-- renvoie déjà la ligne entière, `PATCH /parametres` accepte le champ
-- ajouté au schéma) : aucune route dédiée.
--
-- Le choix du canal est une écriture explicite de l’administrateur
-- (PATCH), jamais un effet de lecture (règle d’or read-heavy). Le
-- canal Bêta ne reçoit pas encore de build distinct : la diffusion
-- d’un second build demande une deuxième cible de déploiement, hors
-- de ce lot.
--
-- Idempotente (IF NOT EXISTS). Miroir : aucune, le schéma initial ne
-- reflète pas les migrations (voir db/migrations/README.md).

ALTER TABLE eglise_parametres
    ADD COLUMN IF NOT EXISTS canal_version TEXT NOT NULL DEFAULT 'stable'
    CHECK (canal_version IN ('stable', 'beta'));
