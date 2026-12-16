# Logiciel ordinateur e-System Church, lot 1 socle

Base : main 1c73fb3, PR 225 fusionnée et déployée.
Maquette : logiciel-e-system-church-maquette-projection, validée par Axel.
Pilote : MEC SHILO, lecture seulement au lot 1.
Aucune donnée réelle écrite au lot 1.
Logiciel inclus dans l'abonnement, aucun prix affiché.

## Livré au lot 1

Cibles natives Windows, macOS, Linux dans le code Flutter existant.
Point d'entrée distinct : app/lib/main_bureau.dart.
Fenêtre 1440 x 900, minimum bureau, clavier et souris.
Raccourcis Ctrl K recherche, Ctrl R actualiser, Cmd K et Cmd R sur macOS.

Connexion compte église par l'API existante.
Session dans le coffre du système, mécanisme existant.
Déconnexion, rôles serveur, église mère, annexe sous tutelle.
Fidèle et Plateforme refusés dans le logiciel bureau.
Sélecteur des églises du compte, annexes visibles selon droits.
Aucune écriture en base lors d'une lecture.

Navigation copie maquette : Pilotage, Vie de l'église, Administration.
Douze entrées, compteurs réels quand l'API les donne.
Tableau de bord chiffres réels, alertes, cultes, comptabilité du mois.
Modules en lecture réelle, gestion annoncée par lot, rien simulé terminé.
Projection honnête lot 4, aucun envoi à la salle au lot 1.

Recherche globale Ctrl K : modules, membres, cultes, événements,
annonces, annexes, selon rôle.
Notifications à traiter en lecture.

Hors ligne : état visible, dernier instantané lu dans le coffre
chiffré du système, file d'écriture existante visible et rejouable.
Conflit jamais écrasé : version serveur bougée, action gardée en file,
choix humain requis. Serveur déduplique par clé cliente.

## Compromis assumés

Pas de base SQL chiffrée nouvelle au lot 1.
Coffre système existant pour session, file et cache de lecture.
Base locale complète et synchronisation complète au lot 5.
Impression directe au lot 2 et lot 3, aucun faux bouton au lot 1.
Double écran au lot 4, aucun faux bouton au lot 1.
Icônes binaires Windows et macOS au lot lancement, avec installateurs.
Aucun installateur signé payant sans nouveau mot d'Axel.

## Lancement local

flutter run -t lib/main_bureau.dart
flutter build windows --release -t lib/main_bureau.dart
flutter build macos --release -t lib/main_bureau.dart
flutter build linux --release -t lib/main_bureau.dart

## Lots suivants

Lot 2 membres, cultes, présences, visiteurs, impression listes.
Lot 3 comptabilité complète, rapports SYCEBNL, impression.
Lot 4 projection double écran, télécommande téléphone.
Lot 5 synchronisation complète, conflits, sauvegarde, restauration.
Lot 6 pilote MEC SHILO, un dimanche complet.
Lot 7 installateurs signés, mise à jour automatique, téléchargement.

## Correction design du 16 décembre 2026

Demandée par Axel sur PR 226 tête 3c49b11, avant fusion.
Cartes du tableau de bord en colonnes équilibrées, sans grand vide.
Actions rapides doublées remplacées par Annexes, Communication,
Documents récents, contenu réel.
Synchronisation une seule fois, en pied de fenêtre.
Écritures explicatives retirées, titres courts.
Montants avec espaces, dates courtes, navigation une ligne.
Badge PRÊT et avatar initiales retirés, nom et rôle lisibles.
Logo pro approuvé intact, version transparente identique à la source.
Icônes binaires bureau au lot lancement, limite inchangée.

## Refonte vrai logiciel ordinateur du 16 décembre 2026

Demandée par Axel sur PR 226 tête 23c8ed7, avant fusion.
Recherche sourcée comparée, aucun écran tiers copié.
Barre haute unique 52 px : logo et nom, sélecteur église
mère ou annexe, recherche Ctrl K au centre, Nouveau unique
filtré par rôle avec lot annoncé, pastille En ligne ou
Hors ligne avec en attente, notifications, aide, avatar
nom et rôle, sortie dans le menu compte.
Navigation gauche 236 px repliable 64 px, 200 px à
1280 x 800 : Tableau de bord, Cultes et présences,
Membres, Comptabilité, Annexes, Documents et actes,
Communication, Rapports. Sous-entrées Événements,
Visiteurs, Départements et cellules, Patrimoine.
Douze modules accessibles, aucun doublon.
Projection secondaire séparée, Paramètres et Replier en bas.
Tableau de bord sans défilement de page : en-tête titre
date périmètre période, quatre chiffres clés du mois,
graphique unique barres réelles recettes dépenses solde,
tableau à onglets défilement interne lignes 36 px,
rail droit 300 px prochain culte et agenda, à traiter,
projection en retrait. Rail 272 px à 1280 x 800.
Pied d'état 28 px : base locale, dernière synchro,
en attente, projection, version.
Modules même coquille, barre d'outils filtre, tableaux.
Aucune comparaison inventée, API sans période précédente.
Captures bureau 1440 et 1280, comptabilité, projection,
régénérées localement, PNG hors poussée texte.
