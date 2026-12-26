# Déploiement vitrine production

Base main, `b346e3b467a994c8ce59eacad27e42aa8f0a9870`. Maquette validée sur base `3a4a20523cc57419246657534416a16700985263`.

## Routes statiques Render

Ordre obligatoire, avant tout déploiement.

1. `/app/*` vers `/app/index.html`, réécriture.
2. `/i/*` vers `/app/index.html`, réécriture.
3. `/reinitialiser`, `/initialiser`, `/contester-suppression` vers `/app/index.html`, réécriture.
4. `/*` vers `/index.html`, réécriture.

Sans ces règles, les liens profonds application peuvent recevoir la vitrine ou une erreur 404.
La vitrine redirige aussi les anciens liens racine avec `token` ou `accueil` vers `/app/`, paramètres gardés.

## Variables

- `APP_URL=https://e-system-church-web.onrender.com/app`
- Anciens courriels racine gardés par redirection vitrine.
- Nouveaux liens invitation et QR générés sous `/app/`.

## Build application

```bash
cd app
flutter build web
```

Copier le contenu de `app/build/web/` dans `website/`, sans écraser la vitrine `website/index.html`. Copier ensuite `app/build/web/index.html` vers `website/app/index.html`. Sa base `/` charge les fichiers Flutter gardés à la racine, accès direct `/app/` sans vitrine.
Garder `website/firebase-messaging-sw.js` à la racine, portée notifications origine entière.
Garder `privacy.html`, `suppression-compte.html`, `telechargement.html` à la racine.

## Preuves avant fusion

- Vitrine racine mobile tablette ordinateur.
- Application directe `/app/`, session gardée.
- Ancien lien `/i/CODE`, nouveau lien `/app/i/CODE`.
- Ancien lien racine avec jeton, nouveau lien `/app/` avec jeton.
- Confidentialité, suppression, téléchargement HTTP 200.
- Aucune fusion ni déploiement sans tête exacte et mot Axel.
