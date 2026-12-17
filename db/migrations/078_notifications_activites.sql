-- 078_notifications_activites.sql — Notification fidèle, activité publiée.
--
-- Une activité publiée à venir notifie les fidèles de cette église
-- seulement, cloche dans l'application et push si un jeton actif existe.
-- Brouillon silencieux. Modification importante seulement, date ou lieu.
-- Aucun doublon, clé stable par événement et par destinataire.
-- Préférence membre « Ne pas rappeler les activités », défaut faux.
--
-- Attention, conflit possible avec la PR 238 stockage, migration 078
-- en parallèle. Renuméroter une des deux avant fusion des deux lots.
-- Idempotente.

ALTER TABLE members
  ADD COLUMN IF NOT EXISTS activites_ne_pas_rappeler BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE notifications
  ADD COLUMN IF NOT EXISTS cle_dedoublonnage TEXT;

-- Anciennes notifications application, tutelle comprise : la clé reprend
-- type et référence, même dédoublonnage qu'avant.
UPDATE notifications
   SET cle_dedoublonnage = type || ':' || reference_id::text
 WHERE canal = 'application'
   AND cle_dedoublonnage IS NULL
   AND type IS NOT NULL
   AND reference_id IS NOT NULL;

-- L'ancien index type et référence bloquerait une deuxième modification
-- importante de la même activité. La clé porte l'événement exact.
DROP INDEX IF EXISTS uq_notifications_application_reference_user;
CREATE UNIQUE INDEX IF NOT EXISTS uq_notifications_cle_dedoublonnage
  ON notifications (church_id, user_id, cle_dedoublonnage)
  WHERE canal = 'application'
    AND user_id IS NOT NULL
    AND cle_dedoublonnage IS NOT NULL;
