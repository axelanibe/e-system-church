-- 050_email_facultatif_inscription.sql — E-mail facultatif à
-- l'inscription fidèle (lot Code fidèle, 6 décembre 2026).
--
-- L'inscription par code accepte désormais un e-mail OU un téléphone
-- (au moins l'un des deux) : `users.email` devient nullable. La
-- contrainte UNIQUE reste : PostgreSQL accepte plusieurs NULL, les
-- doublons d'e-mail restent interdits. Le schéma initial
-- (db/schema.sql) porte déjà la même définition pour les bases fraîches.
ALTER TABLE users ALTER COLUMN email DROP NOT NULL;
