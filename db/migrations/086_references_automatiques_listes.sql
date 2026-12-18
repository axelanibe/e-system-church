-- 086 — Références automatiques séquentielles et listes préétablies.
-- Compteur atomique par église, type et année. Aucune référence
-- choisie par le client, aucun doublon concurrent.
CREATE TABLE IF NOT EXISTS compteurs_references (
    church_id UUID REFERENCES churches (id) ON DELETE CASCADE,
    portee TEXT NOT NULL,
    type_reference TEXT NOT NULL,
    annee INT NOT NULL,
    dernier INT NOT NULL DEFAULT 0 CHECK (dernier >= 0),
    PRIMARY KEY (portee, type_reference, annee)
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
   ('Conseil de l’église', 'Gouvernance'),
   ('Collège pastoral', 'Gouvernance'),
   ('Secrétariat', 'Gouvernance'),
   ('Écodim', 'Vie de l’église'),
   ('Jeunesse', 'Vie de l’église'),
   ('Musical et choral', 'Vie de l’église'),
   ('Accueil', 'Vie de l’église'),
   ('Prière et intercession', 'Vie de l’église'),
   ('Évangélisation et missions', 'Vie de l’église'),
   ('Département social', 'Service'),
   ('Département financier', 'Service'),
   ('Formation biblique', 'Service'),
   ('Femmes, hommes et familles', 'Service'),
   ('Logistique et patrimoine', 'Service'),
   ('Communication et médias', 'Service')
 ) AS d(nom, pole)
ON CONFLICT (church_id, nom) DO NOTHING;
