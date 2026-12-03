# SAWADOGO PRÉCOMMANDE 🇨🇳🇧🇫

Application Android (Flutter) et catalogue web pour vendre des produits
importés de Chine et livrés au Burkina Faso, avec commande sur WhatsApp
(**+226 54 23 18 37** par défaut).

- **Espace client** (sans compte) : boutique, recherche, catégories, fiches
  produits avec photos, vidéo, prix en FCFA, caractéristiques, disponibilité
  et bouton WhatsApp avec message prérempli.
- **Espace administrateur** (mot de passe) : tableau de bord, produits,
  catégories, paramètres, synchronisation, sauvegarde.
- **Catalogue web** (`web_catalogue/`) : le même catalogue dans un simple
  lien Internet, sans installer d'APK.

---

## 1. Télécharger et installer l'APK

Les APK sont compilés automatiquement par GitHub à chaque envoi de code
(onglet **Actions** du dépôt) et publiés dans **Releases › apk-latest** :

| Fichier | Usage |
|---|---|
| `sawadogo-precommande-debug.apk` | premiers tests |
| `sawadogo-precommande-release.apk` | **à distribuer** (signé avec votre clé) |
| `sawadogo-precommande-release-unsigned.apk` | produit si la clé n'est pas encore configurée (voir § 5) : non installable tel quel |

Installation sur le téléphone :

1. Ouvrez le lien de la Release dans Chrome sur le téléphone et téléchargez l'APK.
2. Ouvrez le fichier téléchargé. Android demande d'**autoriser l'installation
   d'applications inconnues** pour Chrome (ou « Fichiers ») : acceptez.
3. Appuyez sur **Installer**. Play Protect peut afficher un avertissement
   pour une application hors Play Store : choisissez « Installer quand même ».

Android 7.0 minimum. Pour envoyer l'application à vos clients, partagez le
fichier APK release (WhatsApp, lien de la Release…) ou, plus simple, le lien
du **catalogue web**.

> Une mise à jour s'installe par-dessus l'ancienne version **uniquement si elle
> est signée avec la même clé**. Gardez précieusement votre fichier `.jks`.

## 2. Premier lancement

1. L'application s'ouvre sur la **boutique**.
2. Menu ⋮ › **Espace administrateur** : la première fois, créez votre mot de
   passe (8 caractères minimum, lettres et chiffres). Il n'est jamais stocké en
   clair (empreinte PBKDF2 dans le coffre sécurisé Android) et aucun mot de
   passe n'est écrit dans le code.
3. Après 5 essais erronés, l'accès est bloqué temporairement (30 s, puis 1 min,
   2 min… jusqu'à 1 h). L'espace se verrouille seul après 5 minutes en
   arrière-plan.
4. Mot de passe oublié : il se réinitialise avec votre compte administrateur
   cloud (si Firebase est configuré) ; sinon il faut effacer les données de
   l'application et restaurer une sauvegarde.

## 3. Fonctionnement hors ligne et synchronisation

- Toutes les données sont dans une base **SQLite** sur le téléphone, les
  photos et vidéos dans le stockage de l'application
  (`media/products/<produit>/…`). Tout fonctionne sans Internet.
- Si Firebase est configuré (§ 4), l'application **reçoit** le catalogue en
  ligne au démarrage, au retour du réseau et en tirant l'écran vers le bas.
- L'administrateur connecté à son **compte cloud** (Admin › Synchronisation)
  **envoie** ses modifications : d'abord les fichiers vers Firebase Storage,
  puis les données par transaction Firestore. Un élément n'est marqué
  « synchronisé » qu'**après confirmation du serveur**.
- **Doublons** : chaque produit reçoit un identifiant unique à sa création ;
  le renvoyer écrase le même document. Les catégories par défaut ont des
  identifiants fixes.
- **Conflits** : chaque document a une révision (`rev`) que le serveur
  impose d'incrémenter. Si un élément a été modifié ailleurs entre-temps, il
  apparaît dans Admin › Synchronisation › « À traiter » avec le choix
  **Garder ma version** / **Garder la version en ligne**.
- **Erreurs** : affichées par élément (icône) et dans l'écran de
  synchronisation ; les éléments restent en attente et repartent
  automatiquement.
- **Sauvegarde manuelle** : Admin › Sauvegarde crée un `.zip` (données +
  photos + vidéos) à enregistrer ou partager ; **Restaurer** remplace les
  données du téléphone après confirmation.

Sans configuration Firebase, l'application fonctionne entièrement en mode
local (l'écran Synchronisation l'indique clairement) : rien n'est publié.

## 4. Activer le cloud et le catalogue web

Suivez **[FIREBASE_SETUP.md](FIREBASE_SETUP.md)**. En résumé : créer un
projet Firebase, remplir `config/firebase.json`, déployer les règles de
sécurité, créer le compte administrateur, publier le site.

## 5. Signature de l'APK release

La clé de signature ne doit **jamais** être placée dans le dépôt (il est
public). La compilation GitHub la lit dans des secrets :

1. Dépôt GitHub › **Settings › Secrets and variables › Actions › New
   repository secret**, créez :
   - `ANDROID_KEYSTORE_BASE64` : contenu du fichier `.jks` encodé en base64
     (`base64 -w0 sawadogo-release.jks` sous Linux, ou
     `certutil -encode` sous Windows puis retirer les lignes BEGIN/END) ;
   - `ANDROID_KEYSTORE_PASSWORD` ; `ANDROID_KEY_ALIAS` ; `ANDROID_KEY_PASSWORD`.
2. Relancez la compilation (Actions › « Tests et APK Android » › Run
   workflow, ou envoyez un commit) : la Release contiendra
   `sawadogo-precommande-release.apk` signé.

Pour créer une clé (Java installé) :

```bash
keytool -genkeypair -v -keystore sawadogo-release.jks -alias sawadogo \
  -keyalg RSA -keysize 4096 -validity 10000
```

Compilation locale signée : créez `android/key.properties` (ignoré par git) :

```
storeFile=app/sawadogo-release.jks
storePassword=...
keyAlias=sawadogo
keyPassword=...
```

## 6. Compiler soi-même

Prérequis : Flutter 3.50 (stable), Android SDK, Java 17.

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug   --dart-define-from-file=config/firebase.json
flutter build apk --release --dart-define-from-file=config/firebase.json
# APK : build/app/outputs/flutter-apk/
```

Tests des règles Firebase (émulateur, Java 21 + Node 22) :

```bash
cd firebase && npm install && npm test
```

## 7. Organisation du code

```
lib/
  models/      Produit, catégorie, média, paramètres, état de synchro
  database/    SQLite (schéma, catégories par défaut, dépôt de données)
  services/    Firebase, synchronisation, médias, sauvegarde, mots de passe, WhatsApp
  providers/   État de l'application (provider)
  screens/     client/ (boutique, fiche, infos) et admin/ (tableau de bord…)
  widgets/     Logo typographique, cartes, lecteur vidéo, dialogues…
  utils/       Thème, formats FCFA, validations, PBKDF2, constantes
firebase/      firestore.rules, storage.rules et leurs tests (émulateur)
web_catalogue/ Catalogue web responsive (public/ = site à héberger)
config/        firebase.json (configuration partagée app + site)
.github/       Compilation automatique des APK
```

## 8. Limites connues

- Les vidéos ne sont pas recompressées sur le téléphone (aucune bibliothèque
  de compression vidéo fiable et maintenue) : la taille est limitée à 100 Mo
  et 3 minutes ; filmez en 720p pour des fichiers légers. Les photos sont
  redimensionnées (1600 px) et compressées automatiquement.
- Firebase Storage exige désormais le forfait **Blaze** (paiement à l'usage,
  avec un quota gratuit) pour les nouveaux projets : voir FIREBASE_SETUP.md.
