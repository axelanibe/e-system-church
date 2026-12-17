# Logiciel ordinateur, lot 5 synchronisation

Base e58b543.
Même compte église, même API, mêmes données.
Église mère et tutelle, mêmes interfaces, accès seuls différents.
Fidèle et Plateforme refusés au bureau.

## Base locale

Enveloppe versionnée dans le coffre chiffré du système.
Données bureau, historique, file écriture.
Empreinte SHA-256 vérifiée avant restauration.
Compte et église vérifiés, autre périmètre refusé.
Trois sauvegardes datées gardées, automatique après 24 heures.
Restauration dernière sauvegarde, file restaurée telle quelle.
Aucune action rejouée en silence après restauration.

## File et rejeu

Tous types lots 2 et 3 rejoués côté serveur.
Présences, membres, groupes, cultes, visiteurs.
Recettes, dépenses, validations, caisse.
Clé cliente idempotente, doublon jamais réappliqué.
Ordre gardé, action bloquée bloque les suivantes.
Tentatives, erreur, conflit gardés localement.
Reprise après coupure, file persistée avant envoi.

## Conflits

Avant, local, serveur, auteur, date, motif affichés.
Choix humain seulement, garder serveur ou garder local.
Aucun écrasement silencieux.
Historique avant après auteur date motif gardé.
État visible barre haute, pied état, Paramètres.

## Limites

Workflow bureau absent, constructions natives non prouvées CI.
Base locale coffre système, pas SQL chiffrée séparée.
Pilote matériel réel au lot 6.
Aucune donnée réelle touchée, MEC SHILO lecture seulement.

Migration 079, rejeu hors ligne bureau. Migration 078 gardée par PR 238.
