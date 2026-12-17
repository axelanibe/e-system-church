# Logiciel ordinateur, lot 7 lancement

Date, 17 décembre 2026.
Base cc162d0, PR application 245, 244, 241 intactes au départ.
Aucune donnée réelle touchée.
Aucun achat certificat, aucune souscription lancée.

## Livré dans PR

Version bureau 0.2.0.
Icônes Windows et macOS logo pro existantes vérifiées.
Icône Linux générée depuis logo pro transparent intact.
Installateur Windows Inno Setup, raccourci Bureau, désinstallation.
Image disque macOS, glisser Applications.
Paquet Debian Linux et archive portable.
Workflow GitHub Actions Windows, macOS, Linux préparé localement.
Poussée workflow refusée GitHub 403, permission intégration absente.
Fichier local `.github/workflows/bureau-release.yml`, dépôt interface requis.
Build natif entrée `main_bureau.dart`, tests bureau lot 1 à 7.
Page `website/telechargement.html`.
Guide `docs/guide-installation-bureau.md`.
Empreintes SHA256SUMS générées release.
Manifeste mise à jour signé Ed25519 si secret présent.
Logiciel vérifie signature, version, empreinte avant téléchargement.
Signature absente, mise à jour refusée.
Retour arrière par version précédente, données locales conservées.
Désinstallation conserve profil et coffre système.

## Signature et comptes requis

Windows, certificat Authenticode absent ici.
Workflow signe si secrets `WINDOWS_CERTIFICATE_BASE64` et mot de passe fournis.
Azure Artifact Signing Basic, 9,99 USD par mois, 5 000 signatures.
Organisation Canada admissible selon Microsoft, validation identité requise.
Alternative certificat OV ou EV, prix fournisseur variable.
Aucun compte Azure créé, aucun achat fait.

macOS, Developer ID et notarisation absents ici.
Apple Developer Program, 99 USD par an, prix local possible.
Compte organisation, entité légale et D-U-N-S requis.
Workflow signe et notarise si certificat et secrets Apple fournis.
Aucun compte Apple créé ou payé ici.

Linux, clé GPG absente ici.
Workflow signe paquets si secret `LINUX_GPG_PRIVATE_KEY` fourni.
Empreintes SHA-256 toujours générées.

Mise à jour, paire Ed25519 à créer par Axel ou service sécurisé.
Clé publique variable `ESC_UPDATE_PUBLIC_KEY`.
Clé privée secret `ESC_UPDATE_PRIVATE_KEY`, jamais chat ni dépôt.
Manifeste multiplateforme signé en une charge canonique.
Windows, macOS, Linux, version, notes couverts par signature.

## Preuves locales

Analyse complète zéro problème.
Tests bureau lot 1 à 7, 36 sur 36 verts.
Paquet Debian et archive validés localement avec bundle Linux lot 6.
Empreintes locales de validation, deb 8d224c35, archive 9e4af612.
Installation isolée et désinstallation, données fictives conservées.
Build Linux lot 7 bloqué ici, compilateur C++ et GTK absents.
Captures Paramètres mère 1440 et tutelle 1280 regardées.
Capture page téléchargement bloquée Chromium local, page statique relue.
Windows, macOS, Linux lot 7 prouvés seulement après workflow release.
Signature réelle prouvée seulement après certificats fournis.
Terrain MEC SHILO réel toujours séparé, date accord responsables restants.
