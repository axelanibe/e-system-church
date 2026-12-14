-- Fondateur église, Pasteur Principal partout.
-- Aucun responsable générique pour le fondateur.
INSERT INTO fonctions (church_id, nom)
SELECT id, 'Pasteur Principal' FROM churches
ON CONFLICT (church_id, nom) DO NOTHING;

-- Fiche existante du fondateur, fonction corrigée.
UPDATE members m
   SET fonction = 'Pasteur Principal',
       department = COALESCE(m.department, 'Conseil de l’église'),
       updated_at = now()
  FROM users u
  JOIN church_users cu ON cu.user_id = u.id AND cu.role = 'admin_eglise'
 WHERE u.member_id = m.id
   AND m.church_id = cu.church_id
   AND (m.fonction IS NULL OR m.fonction IN ('Responsable','Pasteur','Aucun'));

-- Fiche absente, créée pour le fondateur admin sans membre lié.
INSERT INTO members
  (church_id, user_id, matricule, full_name, phone, email,
   department, fonction, status)
SELECT cu.church_id, u.id,
       'M-PP-' || right(c.code, 4),
       u.full_name, u.phone, u.email,
       'Conseil de l’église', 'Pasteur Principal', 'actif'
  FROM church_users cu
  JOIN users u ON u.id = cu.user_id
  JOIN churches c ON c.id = cu.church_id
 WHERE cu.role = 'admin_eglise'
   AND u.member_id IS NULL
   AND NOT EXISTS (
     SELECT 1 FROM members m
      WHERE m.church_id = cu.church_id AND m.user_id = u.id
   )
ON CONFLICT DO NOTHING;

UPDATE users u
   SET member_id = m.id
  FROM members m
 WHERE m.user_id = u.id
   AND m.fonction = 'Pasteur Principal'
   AND u.member_id IS NULL;

INSERT INTO membre_departements (church_id, member_id, departement_id)
SELECT m.church_id, m.id, d.id
  FROM members m
  JOIN departements d
    ON d.church_id = m.church_id AND d.nom = 'Conseil de l’église'
 WHERE m.fonction = 'Pasteur Principal'
ON CONFLICT DO NOTHING;
