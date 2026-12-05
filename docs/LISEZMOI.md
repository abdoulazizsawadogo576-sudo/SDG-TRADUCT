# Catalogue web publié (GitHub Pages)

Ce dossier est généré depuis `sawadogo-precommande/web_catalogue` :

    cd sawadogo-precommande/web_catalogue && npm ci && node build.mjs --out=../../docs/app.js
    cp public/{index.html,styles.css,manifest.webmanifest,icon-192.png,icon-512.png} ../../docs/

Les produits sont lus en direct dans Firestore : il n'est nécessaire de
reconstruire que si `config/firebase.json` ou le code du site change.
