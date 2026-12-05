# Configuration Firebase — Sawadogo Précommande

Ce guide active la synchronisation cloud, l'administration à distance et le
catalogue web. Comptez 30 minutes. Vous avez besoin d'un compte Google.

> Tant que ces étapes ne sont pas faites, l'application fonctionne en
> **mode local** uniquement : rien n'est publié en ligne.

## Étape 1 — Créer le projet

1. Allez sur <https://console.firebase.google.com> › **Créer un projet**.
2. Nom : `sawadogo-precommande` (l'identifiant réel peut recevoir un suffixe,
   ex. `sawadogo-precommande-1a2b3` : notez-le).
3. Google Analytics : inutile, vous pouvez le désactiver.

## Étape 2 — Activer les services

1. **Authentication** › Commencer › **E-mail/Mot de passe** › Activer.
2. **Firestore Database** › Créer une base › mode **production** ›
   emplacement `europe-west1` (Belgique, le plus proche avec un bon débit).
3. **Storage** › Commencer. Firebase demande de passer au forfait **Blaze**
   (paiement à l'usage, carte bancaire requise). Le quota gratuit reste
   appliqué (environ 5 Go stockés et 1 Go téléchargé par jour pour les
   buckets de la région US) : un petit catalogue reste en général gratuit.
   Fixez une **alerte de budget** (ex. 5 €) dans Google Cloud › Facturation.

### Sans carte bancaire : photos et vidéos sur Cloudinary

Si le forfait Blaze est refusé, les fichiers peuvent être hébergés sur
Cloudinary (gratuit, sans carte). Compte cloudinary.com › Settings › Upload ›
Upload presets › Add : nom `sawadogo_catalogue`, Signing mode **Unsigned**,
Asset folder `sawadogo`, « Disallow public ID » activé. Renseignez ensuite
`CLOUDINARY_CLOUD_NAME` et `CLOUDINARY_UPLOAD_PRESET` dans
`config/firebase.json`. Quand ces deux valeurs sont présentes, l'application
envoie les fichiers sur Cloudinary au lieu de Firebase Storage. Aucun secret
n'est placé dans l'APK ; les anciens fichiers ne sont pas supprimés
automatiquement (console Cloudinary › Assets).

## Étape 3 — Déclarer l'application Android et le site

1. Paramètres du projet (roue dentée) › **Vos applications** › icône Android :
   - Nom du package : `com.sawadogo.precommande`
   - Enregistrer. Le fichier `google-services.json` proposé n'est **pas**
     nécessaire (la configuration passe par `config/firebase.json`).
2. Même écran › **Ajouter une application** › icône Web `</>` › nom
   « Catalogue web » › cochez **Firebase Hosting** › Enregistrer.
3. Relevez les valeurs affichées (`firebaseConfig`) et l'**ID d'application
   Android** (`1:…:android:…`).

## Étape 4 — Remplir `config/firebase.json`

Sur GitHub, ouvrez `config/firebase.json` › crayon (Modifier) :

```json
{
  "FIREBASE_API_KEY": "AIza…",
  "FIREBASE_PROJECT_ID": "sawadogo-precommande-1a2b3",
  "FIREBASE_STORAGE_BUCKET": "sawadogo-precommande-1a2b3.firebasestorage.app",
  "FIREBASE_MESSAGING_SENDER_ID": "123456789012",
  "FIREBASE_ANDROID_APP_ID": "1:123456789012:android:abc123…",
  "FIREBASE_WEB_APP_ID": "1:123456789012:web:def456…",
  "FIREBASE_AUTH_DOMAIN": "sawadogo-precommande-1a2b3.firebaseapp.com"
}
```

Ces valeurs identifient le projet mais ne sont pas des mots de passe : la
protection repose sur les règles de sécurité (étape 5). Validez le commit :
GitHub recompile automatiquement les APK avec le cloud activé.

Remplacez aussi `REMPLACER-PAR-ID-DU-PROJET` dans `.firebaserc` par l'ID du
projet.

## Étape 5 — Déployer les règles de sécurité et le site

Sur un ordinateur avec Node.js 20+ :

```bash
npm install -g firebase-tools
firebase login
git clone <url-du-dépôt> && cd Traductor
cd web_catalogue && npm install && cd ..
firebase deploy --only firestore:rules,storage,hosting
```

- Lors du déploiement des règles Storage, acceptez la demande d'autorisation
  « cross-service » (Storage doit lire la liste `admins` de Firestore).
- Le site est publié sur `https://<ID-du-projet>.web.app` : c'est le lien à
  donner à vos clients (WhatsApp, statut, Facebook…).

Règles appliquées (fichiers `firebase/*.rules`, testées avec l'émulateur) :

- tout le monde peut **lire** produits, catégories et paramètres ;
- seuls les comptes présents dans la collection `admins` peuvent **écrire** ;
- chaque écriture doit incrémenter la révision, porter l'horodatage serveur
  et l'identifiant de son auteur ; les champs et leurs tailles sont validés ;
- aucune suppression physique (marqueurs `deleted`) ;
- Storage : images < 10 Mo, vidéos < 100 Mo, uniquement dans `products/` et
  `branding/`.

## Étape 6 — Créer le premier compte administrateur (procédure sécurisée)

L'application ne peut **pas** se déclarer administratrice elle-même : la
collection `admins` est interdite en écriture à tous les clients.

1. Console › **Authentication** › Utilisateurs › **Ajouter un utilisateur** :
   votre e-mail et un mot de passe solide (12 caractères ou plus).
2. Copiez l'**UID** affiché pour ce compte.
3. Console › **Firestore Database** › **Commencer une collection** :
   - ID de collection : `admins`
   - ID du document : *collez l'UID*
   - Champ : `role` (chaîne) = `owner`
4. Dans l'application : Admin › **Synchronisation** › connectez-vous avec cet
   e-mail. Le message « Administrateur vérifié par le serveur » doit
   apparaître, puis **Synchroniser maintenant**.

Pour retirer un administrateur : supprimez son document dans `admins` (et
désactivez son compte dans Authentication).

## Étape 7 — Vérifier

1. Ajoutez un produit avec photo dans l'application, synchronisez : l'icône
   du produit passe au nuage vert.
2. Ouvrez `https://<ID-du-projet>.web.app` : le produit apparaît.
3. Installez l'APK sur un autre téléphone : le produit apparaît dans la
   boutique (tirer vers le bas pour actualiser).

## Dépannage

| Message | Cause probable |
|---|---|
| « Cloud non configuré » | APK compilé avant le remplissage de `config/firebase.json` : réinstallez la dernière version |
| « Ce compte n'est pas déclaré administrateur » | document `admins/<UID>` absent ou UID mal copié |
| « Accès refusé par le serveur » | règles non déployées, ou compte non admin |
| Photos absentes sur le site | règles Storage non déployées / autorisation cross-service refusée |
| « Serveur injoignable » | pas d'Internet : les modifications partiront au retour du réseau |
