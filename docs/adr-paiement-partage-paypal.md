# ADR. API paiement partagée PayPal, CONNEXION PROPHÉTIQUE et e-System Church

Date : 16 décembre 2026. Statut : proposé, code e-System conforme livré dans ce lot, code CP hors périmètre.

## Contexte

Axel a fait PayPal pour CONNEXION PROPHÉTIQUE. Idée retenue, un seul modèle d'API paiement utilisable par toutes les applications. Les deux applications restent séparées. Comptes, bases, factures et données ne se mélangent jamais.

Chaque application garde son propre serveur, sa propre base et ses propres secrets Render. Le partage porte sur le contrat et le code d'adaptateur, jamais sur les données. Un même compte marchand PayPal peut servir les deux applications seulement si Axel le décide. Même dans ce cas, chaque application utilise sa propre application PayPal, son propre webhook et ses propres identifiants.

## Décision

Un adaptateur PayPal serveur, copié à l'identique dans chaque application, derrière l'interface prestataire unique déjà en place. Chaque application déclare ses produits, sa devise de facturation et son total figé. Le client ne fournit jamais un montant. Le serveur calcule, fige, crée la commande, capture et active seulement sur preuve vérifiée.

```mermaid
flowchart LR
  subgraph CP["CONNEXION PROPHÉTIQUE, données CP seulement"]
    CPAPP["Client CP Android et site"] --> CPSRV["Serveur CP"]
    CPSRV --> CPDB[("Base CP")]
    CPSRV --> CPADAPT["Adaptateur PayPal CP"]
  end
  subgraph ESC["e-System Church, données e-System seulement"]
    ESCAPP["Client e-System Android et site"] --> ESCSRV["Serveur e-System"]
    ESCSRV --> ESCDB[("Base e-System")]
    ESCSRV --> ESCADAPT["Adaptateur PayPal e-System"]
  end
  CPADAPT -->|"application PayPal CP, webhook CP"| PP["PayPal Orders API"]
  ESCADAPT -->|"application PayPal e-System, webhook e-System"| PP
  PP -->|"webhook signé, URL CP"| CPSRV
  PP -->|"webhook signé, URL e-System"| ESCSRV
  IOS["iOS, statut seulement"] -.->|"aucun prix, aucun bouton, aucun lien"| CPAPP
  IOS -.->|"aucun prix, aucun bouton, aucun lien"| ESCAPP
```

## Isolation par application

- Un serveur par application. Aucun appel croisé. Aucune base commune.
- Une application PayPal par application, donc un identifiant client, un secret et un webhook par application.
- La référence interne porte le préfixe de l'application. e-System utilise l'identifiant de facture comme `custom_id` et `reference_id`, préfixé dans la clé d'idempotence par le numéro de facture de l'application.
- Le webhook arrive sur l'URL de sa propre application. Il ne peut activer que des factures de la base de cette application, résolues par `custom_id` ou par l'identifiant de commande stocké localement.
- Un événement d'une autre application ne trouve aucune facture locale. Il est journalisé ignoré, sans effet.
- Les journaux ne contiennent ni secret, ni signature, ni charge utile brute. Empreinte SHA-256 du corps seulement, comme les webhooks Wave, Orange et MTN existants.

## Contrat API, par application

Mêmes routes dans chaque application, montées sur son propre serveur.

| Route | Accès | Rôle |
|---|---|---|
| `POST /moi/abonnement/paypal/commande` | session, rôle payeur de l'application | Crée la facture en attente et la commande PayPal. Corps, durée et code promo seulement, aucun montant. Réponse, total CAD figé, taux, date, source, lien d'approbation PayPal. |
| `POST /moi/abonnement/paypal/capture` | session, rôle payeur de l'application | Capture côté serveur après approbation, vérifie montant et devise contre le total figé, active une seule fois. Corps, identifiant de commande seulement. |
| `POST /webhooks/paypal` | public, signature vérifiée par l'API PayPal | `CHECKOUT.ORDER.APPROVED` déclenche la capture serveur. `PAYMENT.CAPTURE.COMPLETED` confirme. Idempotent par identifiant d'événement. |
| `GET /plateforme/paypal/configuration` | super admin de l'application | Présence des variables par nom, booléens seulement, aucune valeur. |
| `POST /plateforme/paypal/test-oauth` | super admin de l'application | Diagnostic OAuth forcé hors cache. Environnement et succès seulement, aucun jeton, aucune valeur, aucune commande, aucun paiement. |

Produit, devise et total par application. e-System, abonnement église mère, prix de base FCFA des réglages Plateforme, conversion CAD au taux du jour, total CAD figé sur la facture. CP déclarera ses propres produits, par exemple carte physique et camp, avec ses propres prix et sa propre devise de règlement, dans son propre lot. Aucun produit CP n'est codé ici.

## Total figé et preuve

- Prix de base lu côté serveur, réglages de l'application. Jamais le montant du client.
- Taux du jour, source nommée ExchangeRate-API, même source que le client existant. Sans taux réel, refus clair, aucun taux inventé, aucune commande créée.
- Facture en attente créée avant la commande. Devise CAD, montant converti, taux, date du taux et source figés sur la facture, jamais recalculés ensuite.
- Capture vérifiée contre le total figé. Montant brut égal au centime, devise CAD. Sinon aucune activation, événement à vérifier.
- Montant net réellement reçu stocké à part, `montant_recu_cad`, quand PayPal le fournit.
- Activation seulement sur capture complétée vérifiée, par capture serveur ou par webhook signé. Jamais sur le retour du client, jamais sur parole.

## Idempotence

- Création, `PayPal-Request-Id` vaut la référence de facture. Un renvoi rend la même commande.
- Capture, `PayPal-Request-Id` fixe par commande. Commande déjà capturée, relecture de la capture existante.
- Webhook, unicité `(fournisseur, evenement_id)` dans le journal local. Un événement déjà confirmé rend `deja_traite`, sans effet.
- Activation, facture verrouillée `FOR UPDATE`, prolongation appliquée une seule fois, drapeau `prolongation_appliquee` existant.

## Secrets Render, noms seulement

Par application, dans le service Render de cette application seulement. Aucune valeur dans le code, le dépôt ou ce document.

| Nom | Rôle |
|---|---|
| `PAYPAL_CLIENT_ID` | Identifiant de l'application PayPal de cette application. |
| `PAYPAL_CLIENT_SECRET` | Secret de l'application PayPal de cette application. |
| `PAYPAL_MODE` | `sandbox` ou `live`, nom Render actuel. `production` vaut `live`. Absent ou autre valeur, `sandbox`, aucun paiement réel. `PAYPAL_ENV` lu en repli seulement. |
| `PAYPAL_WEBHOOK_ID` | Identifiant du webhook déclaré pour l'URL de cette application. Absent tant que le webhook n'est pas déclaré, aucun identifiant inventé, webhook indisponible, commande et capture serveur restent possibles. |

Variables facultatives, jamais requises pour démarrer. `PAYPAL_API_BASE_URL`, tests seulement. `PAYPAL_RETURN_URL` et `PAYPAL_CANCEL_URL`, retour navigateur après approbation.

État vérifié sur Render le 16 décembre 2026, noms seulement. `PAYPAL_CLIENT_ID`, `PAYPAL_CLIENT_SECRET` et `PAYPAL_MODE` présents. `PAYPAL_WEBHOOK_ID` et `PAYPAL_ENV` absents. Aucune valeur lue.

## iOS

iOS affiche le statut seulement. Aucun prix, aucun bouton d'achat, aucun lien, aucune mention d'achat ailleurs. Android et site seulement pour la commande et le paiement. Le serveur reconnaît le paiement par le compte, l'accès suit sur iOS sans paiement intégré.

## Conséquences

- Le même adaptateur se recopie dans CP avec ses produits et ses secrets. Aucune donnée CP n'est lue ni écrite par e-System.
- Deux webhooks PayPal à déclarer, un par URL d'application, chacun avec son `PAYPAL_WEBHOOK_ID`. Tant que l'identifiant e-System est absent, le webhook répond indisponible, aucune activation par webhook, la capture serveur après approbation reste le chemin de confirmation.
- Le compte PayPal ivoirien reste en envoi seulement selon l'état connu. La réception CAD suppose le compte marchand décidé par Axel, hors code.
- Remboursements et litiges, hors périmètre. Le webhook les journalise ignorés, aucun effet automatique.
