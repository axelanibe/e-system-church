# Télévision intelligente, inventaire des boutons

Base exacte : `c688daa432c3c211c05fe5502e84bce8b223f410`.
Entrée unique : Menu Projection, bouton Télévision intelligente.
Aucune deuxième porte. Bureau Projection sans ce bouton.
Prototype Android Google Cast, Chromecast et Android TV.
DLNA et AirPlay indisponibles, jamais simulés.
Source HDMI indisponible, Chromecast ne commande pas les entrées.
Matériel réel non testé avant rapport de fusion.

## Règles communes

- Chaque toucher donne un effet visible immédiat.
- Chargement visible pendant recherche, autorisation, connexion et envoi.
- Succès visible dans une alerte fixe en haut de l'écran.
- Erreur visible dans la même alerte, sans faux succès.
- Bouton désactivé toujours expliqué par un texte proche.
- Action en cours désactive les autres boutons, texte explicatif affiché.
- Journal serveur échoué reste visible après l'action réelle.
- Repli régie HDMI présent recherche, appairage, contrôle et accès refusé.

## Entrée et navigation

| Bouton | Effet testé | Chargement | Succès | Erreur ou désactivé |
|---|---|---|---|---|
| Télévision intelligente | Ouvre l'écran depuis Projection | Écran de vérification | Titre et Même Wi-Fi requis | Absent du bureau Projection |
| Retour | Revient à Projection | Transition immédiate | Écran précédent visible | Aucun état mort |
| Repli régie HDMI | Revient à Projection | Transition immédiate | Régie HDMI active | Désactivé seulement pendant action, expliqué |
| Repli régie HDMI accès refusé | Revient à Projection | Transition immédiate | Régie HDMI active | Rôle refusé expliqué |

## Recherche

| Bouton | Effet testé | Chargement | Succès | Erreur ou désactivé |
|---|---|---|---|---|
| Rechercher les télévisions | Découverte réseau Android | Recherche en cours, spinner | Nombre trouvé | Aucune télévision, Wi-Fi à vérifier |
| Relancer la recherche | Nouvelle découverte | Recherche en cours, spinner | Liste actualisée | Erreur réseau visible |
| Télévision découverte | Sélectionne la télévision | Aucun | Nom choisie, coche visible | Désactivée pendant action, expliqué |
| Appairer | Ouvre appairage | Aucun | Étape Appairage | Sans sélection, choix requis expliqué |
| Reconnecter sans code | Ouvre appairage autorisé | Aucun | Appairage déjà autorisé | Session expirée effacée et expliquée |

## Appairage

| Bouton | Effet testé | Chargement | Succès | Erreur ou désactivé |
|---|---|---|---|---|
| Chromecast | Confirme le protocole réel | Aucun | Chromecast choisi | Désactivé pendant action, expliqué |
| Android TV | Confirme Android TV via Cast intégré | Aucun | Message visible | Désactivé pendant action, expliqué |
| DLNA indisponible | Aucun faux envoi | Aucun | Aucun succès fabriqué | Désactivé, non prouvé expliqué |
| AirPlay indisponible | Aucun faux envoi | Aucun | Aucun succès fabriqué | Désactivé, non prouvé expliqué |
| Reconnecter | Connecte sans nouveau code | Connexion en cours | Connecté, journal connexion | Refus télévision visible |
| Scanner le QR | Ouvre scanner responsable | Caméra ou retour | QR valide connecte | QR invalide, code manuel proposé |
| Retour scanner | Ferme scanner | Aucun | Scan annulé, code disponible | Aucun état mort |
| Code manuel scanner | Ferme scanner, focus code | Aucun | Entrez le code responsable | Aucun état mort |
| Valider le code | Vérifie code responsable | Autorisation en cours | Connecté | Format invalide, code expiré, refus visibles |
| Responsable autoriser | Crée session, appaire, connecte | Autorisation en cours | Connecté | Accueil désactivé, rôle expliqué |
| Refuser l'appairage | Revient recherche | Aucun | Appairage refusé visible | Aucune connexion lancée |
| Retour aux télévisions | Revient liste | Aucun | Liste des télévisions | Désactivé pendant action, expliqué |

## Contenu

| Bouton | Effet testé | Chargement | Succès | Erreur ou désactivé |
|---|---|---|---|---|
| Verset | Affiche formulaire et aperçu | Aucun | Verset choisi | Désactivé pendant action, expliqué |
| Chant | Affiche titre, paroles, aperçu | Aucun | Chant choisi | Désactivé pendant action, expliqué |
| Média | Affiche choix média et aperçu | Aucun | Média choisi | Désactivé pendant action, expliqué |
| Nom | Affiche nom, consentement, aperçu | Aucun | Nom choisi | Désactivé pendant action, expliqué |
| Choisir un média | Ouvre sélecteur Android | Action en cours | Nom et type prêts | Annulé, format refusé, limite 60 Mo |
| Changer le média | Remplace le média | Action en cours | Nouveau média prêt | Annulé, format refusé, limite 60 Mo |
| Consentement nom | Autorise ou retire affichage | Aucun | Consentement activé ou retiré | Envoi bloqué sans consentement, expliqué |
| Louis Segond 1910 | Bible française entière, passage rechargé | Bible en chargement | Version et référence prêtes | Erreur Bible visible |
| King James Version | Bible anglaise entière, passage rechargé | Bible en chargement | Version et référence prêtes | Erreur Bible visible |
| Suggestion livre Bible | Complète la référence, exemple 1 J vers 1 Jean | Aucun | Livre canonique dans le champ | Ambiguïté affichée, saisie gardée |
| Précédent Bible | Déplace intervalle fermé au passage précédent | Bible en chargement | Référence et texte automatiques | Sans référence ou premier verset, désactivé ou erreur expliqué |
| Suivant Bible | Déplace intervalle fermé au passage suivant | Bible en chargement | Référence et texte automatiques | Sans référence ou dernier verset, désactivé ou erreur expliqué |
| Envoyer à la télévision | Envoie contenu réel Cast | Envoi en cours | Envoyé, journal sans contenu | Refus visible, champs requis expliqués |

## Contrôles

| Bouton | Effet testé | Chargement | Succès | Erreur ou désactivé |
|---|---|---|---|---|
| Écran noir | Envoie image noire | Action en cours | Écran noir actif | Refus visible |
| Rallumer l'écran | Renvoie dernier contenu | Action en cours | Écran rallumé | Sans contenu, erreur expliquée |
| Pause | Pause vidéo ou audio | Action en cours | Lecture en pause | Sans média, désactivé expliqué |
| Lecture | Reprend vidéo ou audio | Action en cours | Lecture reprise | Refus visible |
| Source indisponible | Aucun faux changement HDMI | Aucun | Aucun succès fabriqué | Désactivé, limite Cast expliquée |
| Déconnecter | Ferme session Cast, garde appairage | Action en cours | Déconnectée, appairage gardé | Refus visible |
| Volume moins | Baisse de 5 | Action en cours | Volume affiché | Minimum et refus expliqués |
| Curseur volume | Règle de 0 à 100 | Action en cours au relâcher | Volume affiché | Refus visible, ancienne valeur restaurée |
| Volume plus | Monte de 5 | Action en cours | Volume affiché | Maximum et refus expliqués |
| Révoquer l'accès | Ouvre confirmation | Aucun | Dialogue visible | Désactivé pendant action, expliqué |
| Annuler révocation | Ferme dialogue | Aucun | Révocation annulée | Accès gardé |
| Confirmer la révocation | Révoque serveur, Cast, stockage | Action en cours | Accès révoqué | Refus visible, nouvel appairage requis |

## Rôles, isolation, audit

- Admin église, responsable culte, régie, super admin peuvent autoriser.
- Accueil culte exige QR ou code responsable, jamais auto-autorisation.
- Fidèle et rôles non autorisés voient écran verrouillé et repli HDMI.
- Session stockée par église et utilisateur, vérifiée serveur au démarrage.
- Session expirée ou révoquée effacée du téléphone.
- Journal exige session active, même église, même utilisateur.
- Journal refuse autre utilisateur, autre église, fidèle, protocole non prouvé.
- Journal ne stocke ni nom télévision, ni contenu, ni nom Centre Accueil.
- Journal ne stocke ni adresse réseau, ni identifiant route.
- Révocation propre session ou régie seulement, autre utilisateur refusé.
- Nom Centre Accueil envoyé seulement avec consentement explicite.
- Contenu local servi par chemin aléatoire, un seul contenu gardé.
- Serveur local lié à l'adresse Wi-Fi du téléphone, fermé à la révocation.
- Transport local HTTP tokenisé, pas chiffré, risque à dire avant fusion.

## Preuves automatiques

- Tests widget télévision, boutons, erreurs, chargements, rôles, session.
- Bible entière téléphone, référence seule, 1 J, V1-2, intervalle fermé, Louis Segond, King James, précédent, suivant, erreur verset.
- Tests Projection, entrée unique, retour HDMI, bureau sans bouton.
- Captures téléphone recherche, appairage, contrôle, indisponible.
- Tests serveur journal, isolation, révocation, protocole refusé.
- Analyse Flutter ciblée sans issue.
- Compilation Android et matériel réel restent à prouver avant fusion.
