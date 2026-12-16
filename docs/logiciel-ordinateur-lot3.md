# Logiciel ordinateur e-System Church, lot 3

Base : main f7e0fb8, copie du lot 2.
Pilote : MEC SHILO, lecture seulement, aucune donnée réelle écrite.
Mère et tutelle, mêmes interfaces, séparation par les accès.
Fidèle et Plateforme refusés au bureau, déjà en place.
Argent de l’église sur son compte marchand, plateforme sans détention.

## Livré au lot 3

Comptabilité, onglets Journal, Recettes, Dépenses, Caisse,
Cotisations, Objectifs. Chiffres recettes, dépenses, solde,
caisse, comparaison période précédente quand elle existe.
Graphique barres réel par mois, clic mois filtre le tableau.
Années et mois cliquables, réaction immédiate, recherche dense.
Tableau dense date, libellé, type, membre, canal, statut, montant.
Actions valider et refuser selon statut et droit finances.
Contribution en attente vers confirmée ou annulée.
Dépense soumise, validée trésorier, validée pasteur, payée,
ou refusée. Total présenté avant confirmation.
Reçu PDF serveur pour contribution confirmée, enregistré localement.
Nouvelle écriture, recette, dépense, entrée caisse, sortie caisse.
Type, montant, canal, date, motif ou note, référence.
Membre par matricule tapé ou scanné au clavier, ou recherche.
Total présenté, étape Vérifier, confirmation avant enregistrement.
Cotisations, période, montant configuré, dû, payé, reste, statut.
Objectifs campagnes, collecté, cible, reste, progression, statut.
Rail droit résumé période et validations en attente.
Bouton Nouveau, Écriture ouvre le dialogue en Comptabilité.

Rapports, modèle pays verrouillé, drapeau réel, libellé Verrouillé.
Aucun choix de modèle, pays d’inscription seul juge.
Années cliquables, états SYCEBNL rechargés pour l’année choisie.
Bilan, résultat, flux, notes, tableau dense poste et montant.
Exports enregistrés par sélecteur de fichier, comme le lot 2.
PDF SYCEBNL bilan serveur, Excel quatre états, CSV écritures.
PDF finances détail et résumé serveur, impression états locale.
CSV et PDF listes depuis Comptabilité aussi.
Impression reçus et listes en PDF enregistré, système ensuite.

Lecture API existante seulement, contributions, dépenses,
caisse solde et mouvements, cotisations suivi et configuration,
campagnes, SYCEBNL année courante, rapport financier.
Aucune écriture en base lors d’une lecture.
Cache hors ligne finances sérialisable, mère et tutelle pareils.
Écritures par la file existante, avant, après, auteur, motif.
Hors ligne, action en file rejouable, conflit jamais écrasé.
Caisse tenue à part des totaux journal, aucun double compte.
Totaux hors refusées et annulées.

## Limites

Impression directe sans dialogue système, plugin absent,
PDF enregistré puis imprimé par le système, comme le lot 2.
Export PDF SYCEBNL branché sur l’état bilan, seul état confirmé
dans le mobile actuel. Excel couvre les quatre états.
Types file bureau hors contribution créée, rejeu serveur à
confirmer. Action refusée gardée en file avec erreur, jamais perdue.
Historique bureau local chiffré, synchronisation au lot 5.
Cotisations et objectifs en lecture, configuration et création
campagne restent sur les écrans existants.
Année rapport sans réponse serveur, aucun état inventé affiché.
Workflow bureau absent, natif non prouvé en CI, comme les lots 1 et 2.
Captures PNG livrées avec le rapport, hors poussée texte.

## Lots suivants

Lot 4 projection double écran, télécommande téléphone.
Lot 5 synchronisation complète, conflits, sauvegarde.
