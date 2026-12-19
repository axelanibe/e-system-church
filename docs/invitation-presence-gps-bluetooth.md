# Invitation présence GPS et Bluetooth, lot C

Base main 5313bb8. Migration 094.
Invitation seulement, jamais pointage automatique.
Le QR signé reste la seule preuve de présence membre.

## Règles vie privée

- Rien ne démarre sans toucher du membre.
- GPS, une position unique, permission pendant utilisation.
- Distance calculée sur le téléphone, coordonnées membre jamais envoyées.
- Position membre jamais stockée, aucun arrière-plan, aucun suivi.
- Refus GPS ou Bluetooth, scan QR immédiat proposé.
- Bluetooth, recherche courte premier plan, signal jamais preuve unique.
- Coordonnées église et balise en cache local membre après lecture.
- Lecture invitation serveur sans écriture, aucun jeton QR livré.

## Réglages bureau et paramètres

Même formulaire mère et tutelle, périmètre église de la session.

- Latitude et longitude du temple, saisies manuellement.
- Rayon invitation, réglé sur la session QR, 50 à 500 mètres.
- UUID iBeacon de la balise entrée.
- Majeur facultatif, mineur libre.
- Seuil RSSI, défaut -75 dBm, plage -100 à -30.
- Seuil plus proche de zéro, balise plus proche exigée.

Endpoints, périmètre session :

- `GET /qr-presence/reglages`, bureau seulement.
- `PATCH /qr-presence/reglages`, bureau seulement.
- `GET /qr-presence/invitation?culte_id=...`, membre connecté.
- Session QR existante, réglages aussi acceptés en création et modification.

## Matériel réel requis, pilote balise

Aucun achat fait dans ce lot. Matériel à fournir par l'église pilote :

- Une balise BLE compatible iBeacon, émission continue.
- UUID, majeur et mineur configurables sur la balise.
- Alimentation pile ou USB, fixée près de l'entrée, hauteur dégagée.
- Puissance émission réglable, portée courte visée à l'entrée.
- Téléphone Android réel et iPhone réel pour validation terrain.
- QR affiché à l'entrée ou sur écran, toujours requis ensuite.

Réglage terrain conseillé, départ seulement :

- UUID unique par église, généré une fois, noté au bureau.
- Majeur 1 pour l'entrée principale.
- Mineur libre, plusieurs balises même majeur acceptées.
- Seuil départ -75 dBm, ajusté après mesures à la porte.
- Test porte, intérieur proche, extérieur éloigné, foule présente.

## Permissions

Android :

- `ACCESS_FINE_LOCATION` et `ACCESS_COARSE_LOCATION`, GPS unique.
- Android exige localisation précise pour iBeacon Bluetooth.
- `BLUETOOTH_SCAN` et `BLUETOOTH_CONNECT`, recherche balise.
- Anciennes permissions Bluetooth limitées à Android 11 et moins.
- Aucune permission arrière-plan, aucun service premier plan localisation.

iOS :

- `NSLocationWhenInUseUsageDescription`, pendant utilisation.
- `NSBluetoothAlwaysUsageDescription`, recherche balise entrée.
- iBeacon lu par CoreLocation natif, premier plan seulement.
- CoreBluetooth ne livre pas les annonces iBeacon sur iOS.
- Aucun mode arrière-plan, aucune région surveillée.

Paquets :

- `geolocator` 14.0.2, position unique.
- `flutter_blue_plus` 2.3.17, BLE Android et autres plateformes.
- Canal natif iOS `e_system_church/balise_entree`, CoreLocation.

## Limites connues

- Aucune balise réelle testée dans ce lot, matériel absent.
- Aucun téléphone réel testé, GPS et Bluetooth terrain à valider.
- Web, Bluetooth selon navigateur, repli QR toujours présent.
- Bureau ordinateur, invitation membre non utilisée, réglages seulement.
- Signal Bluetooth variable, murs, foule, poche, modèle téléphone.
- Position GPS variable, intérieur temple souvent moins précis.
- Invitation fausse possible, sans effet, QR signé toujours exigé.

## Goldens bureau

- Inventaire base, goldens bureau référencés absents, sauf Personnel 1440.
- Comparaisons bureau rendues inconditionnelles, échec si absent ou écart.
- Modules bureau, douze modules, largeurs 1440 et 1280.
- Goldens générés localement, aucun golden existant remplacé.
- Tolérance raster existante 0,5 pour cent, écart réel en échec.
