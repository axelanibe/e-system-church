-- 049_motifs_signalement_parite_cp.sql — Parité des motifs de signalement
-- avec CONNEXION PROPHÉTIQUE (tranche T8, maquette admin ESC, 30 novembre 2026).
--
-- La migration 034 n'en comptait que 7 ; CONNEXION PROPHÉTIQUE en compte
-- 10 depuis la décision d'Axel du 16 nov. 2026 (erreur doctrinale, trafic
-- d'influence, mauvaise gestion des finances). La contrainte CHECK de
-- reports.reason est élargie aux 3 motifs manquants : doctrinal_error,
-- influence_peddling, financial_mismanagement. Les libellés côté
-- application sont ceux de CONNEXION PROPHÉTIQUE (Erreur doctrinale,
-- Trafic d’influence, Mauvaise gestion des finances).
--
-- Idempotente : la contrainte est supprimée puis recréée avec la liste
-- complète ; une seconde application redonne la même contrainte.
-- Aucune écriture en base lors d'une lecture (règle d'or read-heavy) :
-- cette migration ne fait qu'élargir une contrainte, sans toucher aux lignes.

ALTER TABLE IF EXISTS reports DROP CONSTRAINT IF EXISTS reports_reason_check;
ALTER TABLE IF EXISTS reports
    ADD CONSTRAINT reports_reason_check
    CHECK (reason IN ('harassment', 'hate_speech', 'threat', 'misinformation', 'spam', 'child_safety', 'doctrinal_error', 'influence_peddling', 'financial_mismanagement', 'other'));
