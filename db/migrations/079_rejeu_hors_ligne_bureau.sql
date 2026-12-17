-- Lot 5 bureau : rejeu hors ligne complet.
-- La file accepte les types bureau en plus de presence.pointer et
-- contribution.creer. Sans cette migration, la contrainte de la 029
-- rejette toute action bureau à l'insertion.
DO $$ BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_constraint
     WHERE conname = 'actions_hors_ligne_type_action_check'
       AND conrelid = 'actions_hors_ligne'::regclass
  ) THEN
    ALTER TABLE actions_hors_ligne
      DROP CONSTRAINT actions_hors_ligne_type_action_check;
  END IF;
END $$;

ALTER TABLE actions_hors_ligne
  ADD CONSTRAINT actions_hors_ligne_type_action_check
  CHECK (type_action IN (
    'bureau.membre.creer',
    'bureau.membre.modifier',
    'bureau.membre.statut',
    'bureau.groupe.departement',
    'bureau.groupe.famille',
    'bureau.groupe.cellule',
    'bureau.groupe.affectation',
    'bureau.culte.creer',
    'bureau.culte.modifier',
    'presence.pointer',
    'bureau.presence.retirer',
    'bureau.visiteur.creer',
    'bureau.visiteur.modifier',
    'bureau.visiteur.membre',
    'contribution.creer',
    'bureau.depense.creer',
    'bureau.contribution.statut',
    'bureau.depense.statut',
    'bureau.caisse.mouvement'
  ));
