-- 052_essai_eglises_existantes.sql — Essai gratuit pour les églises
-- existantes (point O).
--
-- Toute église mère sans ligne d'abonnement reçoit un essai de 30 jours
-- à compter de l'application de la migration : statut 'essai', début
-- aujourd'hui, expiration dans 30 jours. Les annexes sont couvertes par
-- l'abonnement de leur mère et n'ont pas de ligne propre. Les nouvelles
-- églises reçoivent leur essai à la création (server/src/auth.ts).
-- Après l'expiration + 30 jours de grâce, le serveur les met en lecture
-- seule (voir server/src/lecture_seule.ts) : sans cette migration, les
-- églises créées avant le verrouillage resteraient actives sans fin.
-- Idempotente (NOT EXISTS).
INSERT INTO abonnements
  (church_id, plan, duree_annees, montant_fcfa, statut,
   date_debut, date_expiration)
SELECT id, 'annuel', 1, 200000, 'essai',
       CURRENT_DATE, CURRENT_DATE + 30
  FROM churches c
 WHERE c.parent_church_id IS NULL
   AND NOT EXISTS (SELECT 1 FROM abonnements a WHERE a.church_id = c.id);
