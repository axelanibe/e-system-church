-- 086 — Références automatiques séquentielles et listes préétablies.
-- Compteur atomique par église, type et année. Aucune référence
-- choisie par le client, aucun doublon concurrent.
CREATE TABLE IF NOT EXISTS compteurs_references (
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    type_reference TEXT NOT NULL,
    annee INT NOT NULL,
    dernier INT NOT NULL DEFAULT 0 CHECK (dernier >= 0),
    PRIMARY KEY (church_id, type_reference, annee)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_factures_abonnement_numero_unique
    ON factures_abonnement (numero) WHERE numero IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_caisse_reference_auto_unique
    ON caisse_mouvements (church_id, reference)
    WHERE reference LIKE 'CAI-%';
CREATE UNIQUE INDEX IF NOT EXISTS idx_documents_reference_auto_unique
    ON documents (church_id, reference)
    WHERE reference LIKE 'DOC-%';

-- Départements préétablis pour toute église existante, sans doublon.
-- Ajout, modification et archivage restent ouverts selon les droits.
INSERT INTO departements (church_id, nom, description)
SELECT c.id, d.nom, 'Pôle : ' || d.pole
  FROM churches c
 CROSS JOIN (VALUES
   ('Prière et intercession', 'Spiritualité et ministère'),
   ('Évangélisation et missions', 'Spiritualité et ministère'),
   ('Formation biblique', 'Spiritualité et ministère'),
   ('Louange et adoration', 'Spiritualité et ministère'),
   ('Accompagnement pastoral', 'Spiritualité et ministère'),
   ('Administration générale', 'Administration et gestion'),
   ('Finances et comptabilité', 'Administration et gestion'),
   ('Ressources humaines', 'Administration et gestion'),
   ('Logistique et patrimoine', 'Administration et gestion'),
   ('Protocole, accueil et sécurité', 'Administration et gestion'),
   ('Communication et médias', 'Communication et développement'),
   ('Informatique et numérique', 'Communication et développement'),
   ('Événementiel', 'Communication et développement'),
   ('Jeunesse et enfants', 'Communauté et action sociale'),
   ('Femmes, hommes et familles', 'Communauté et action sociale'),
   ('Action sociale et solidarité', 'Communauté et action sociale')
 ) AS d(nom, pole)
ON CONFLICT (church_id, nom) DO NOTHING;
