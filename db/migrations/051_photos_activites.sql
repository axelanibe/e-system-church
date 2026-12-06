-- 051_photos_activites.sql — Photos des activités à venir
--
-- Colonne `photos` sur `activites` : URLs des photos du programme
-- (4 au plus, `/activites-photos/<fichier>`, fichiers stockés sous
-- server/uploads/activites/, même pattern que les logos sous
-- server/uploads/logos/ en attendant la décision de stockage durable).
-- POST /activites/:id/photos ajoute une photo, DELETE
-- /activites/:id/photos/:fichier la retire. Lecture : GET /activites
-- (SELECT *) et GET /moi/activites renvoient la colonne.
ALTER TABLE activites ADD COLUMN IF NOT EXISTS photos TEXT[] NOT NULL DEFAULT '{}';
