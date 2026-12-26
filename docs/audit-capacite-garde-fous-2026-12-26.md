# Audit capacité et garde-fous, 26 décembre 2026

Garde-fous approuvés par Axel le 26 décembre 2026, construits PR347.
Alertes 80 et 100 pour cent, blocage ajouts seulement.
Lecture et culte jamais coupés brutalement.
Aucune fusion avant mot Axel sur tête exacte.

## Défaut actuel

Le plafond compte les fiches membres, pas l'activité réelle.
Une fiche inactive coûte presque rien.
Un membre actif dimanche coûte requêtes, notifications, bande passante.
Base 5 000 fiches à 150 000 FCFA, soit 30 FCFA par fiche et par an.
Si 5 000 membres sont réellement actifs chaque dimanche,
le coût infrastructure peut dépasser le prix vendu.
Risque principal, Base vendu à une église très active,
plusieurs annexes actives en même temps le dimanche matin.

État code vérifié, plafonds fiches, annexes et stockage existants.
Import limité à 2 000 lignes par lot.
Corps requête limité à 2 Mo hors routes lourdes.
Routes publiques limitées par IP, authentifié normal non bridé.
Aucun plafond par église, requêtes, bande passante, notifications.
Aucun plafond comptes administrateurs par plan.
Pool base sans maximum explicite dans le code.

## Limites exactes proposées par plan

| Garde-fou | Gratuit | Mission | Base | Croissance | Grande | Réseau |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Fiches membres | 50 | 500 | 5 000 | 15 000 | 50 000 | 150 000 |
| Comptes actifs 90 jours | 50 | 300 | 2 000 | 6 000 | 20 000 | 60 000 |
| Sessions simultanées | 10 | 50 | 250 | 750 | 2 500 | 7 500 |
| Administrateurs | 2 | 5 | 15 | 40 | 100 | 250 |
| Annexes | 0 | 1 | 5 | 15 | 50 | 150 |
| Stockage inclus | 0 Go | 0 Go | 1 Go | 1 Go | 1 Go | 1 Go |
| Bande passante mois | 5 Go | 20 Go | 100 Go | 300 Go | 1 000 Go | 3 000 Go |
| Notifications mois | 1 000 | 10 000 | 100 000 | 300 000 | 1 000 000 | 3 000 000 |
| Requêtes API minute église | 60 | 300 | 1 000 | 2 500 | 7 500 | 20 000 |
| Imports jour | 2 | 5 | 10 | 20 | 40 | 80 |
| Exports jour | 5 | 20 | 50 | 100 | 200 | 400 |

Requêtes par utilisateur, 120 par minute tous plans.
Lignes par import, 2 000 gardées tous plans.
Sur mesure, limites écrites au devis, jamais illimité réel.

## Comportement proposé au plafond

Alerte 80 pour cent, alerte 100 pour cent, blocage ajouts seulement.
Jamais couper culte en cours, lecture et présences gardées.
Notifications bloquées au plafond, aucune file prioritaire prouvée.
Import refusé avant traitement, message clair, aucun lot partiel.
Export refusé au plafond, aucune file hors pointe construite.
Dépassement bande passante, médias lourds différés, texte gardé.
Mesure par église mère, annexes incluses dans le même compteur.
Compteurs visibles Abonnement, chiffres seulement, détails au toucher.

## Capacité et coûts, ordre de grandeur

Base plein usage, 100 Go bande passante mensuelle incluse.
Dépassement Render observé environ 0,15 dollar US par Go.
Cent Go coûteraient environ 15 dollars US si entièrement consommés.
Prix Base 150 000 FCFA annuel couvre ce poste seul.
Notifications FCM sans coût unitaire connu.
Risque réel, pointe dimanche simultanée, pas les fiches inactives.
Sessions Base limitées à 250 simultanées, écritures API bridées.
Lecture gardée, médias lourds et exports différés au plafond.
Aucun prix nouveau inventé, limites seulement.

## Limites construites

API écritures par plan sur racine, lecture gardée.
Présences, accueil et envoi culte exemptés du plafond API église.
Limite utilisateur 120 requêtes minute gardée partout.
Administrateurs distincts mère et descendants, déclencheur base.
Nouvelle nomination bloquée au plafond, existants gardés.
Comptes actifs 90 jours depuis jetons refresh créés ou utilisés.
Sessions simultanées, utilisateurs distincts avec jeton courant récent.
Nouvelle activation membre bloquée au plafond, session existante gardée.
Rôles culte gardés à la connexion, aucun culte coupé brutalement.
Notifications, imports, exports et bande passante comptés sur racine.
Bande passante atteinte, notifications imports exports et écritures lourdes bloqués.
Interface Abonnement, usage complet, limites, alertes 80 et 100.
Annexes Gratuit 0, Mission 1, Base 5, Croissance 15, Grande 50, Réseau 150.
Transition, annexes existantes gardées, ajouts bloqués au plafond.
Gratuit Mission 0 Go, Base et plus 1 Go inclus, packs payants ensuite.

## Défauts restants

Mouvement, cellule et association exemptés du blocage, grille non validée.
Risque saturation cellule gratuite toujours ouvert.
Sessions simultanées approximées par jetons refresh, pas présence temps réel.
Bande passante approximative, flux sans content-length non mesurés.
Compteur API en mémoire par instance, redémarrage et multi-instance non partagés.
Sur mesure sans limites écrites au devis, aucun plafond automatique.
Taxes Canada et paiement CAD fixe non branchés.
Matériel réel dimanche non prouvé.
