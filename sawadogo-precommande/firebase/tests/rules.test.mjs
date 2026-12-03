// Tests des règles de sécurité avec l'émulateur Firebase.
// Lancer : npm test (dans le dossier firebase/)
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, serverTimestamp, setDoc, deleteDoc, collection, getDocs,
  query, where, updateDoc,
} from 'firebase/firestore';
import { ref, uploadBytes, getBytes, deleteObject } from 'firebase/storage';

let env;
const ADMIN = 'admin-uid';
const OTHER = 'other-uid';

const product = (uid, rev, extra = {}) => ({
  id: 'p1', name: 'iPhone 15', description: 'Neuf', specs: [{ label: 'Mémoire', value: '256 Go' }],
  price: 650000, categoryId: 'cat-telephones-et-tablettes', availability: 'preorder',
  media: [], mainMediaId: null, createdAt: 1, updatedAt: 2, deleted: false,
  rev, updatedBy: uid, serverUpdatedAt: serverTimestamp(), ...extra,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-sawadogo',
    firestore: { rules: readFileSync('firestore.rules', 'utf8') },
    storage: { rules: readFileSync('storage.rules', 'utf8') },
  });
});
after(async () => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'admins', ADMIN), { role: 'owner' });
  });
});

describe('Firestore', () => {
  it('le public lit le catalogue mais ne peut rien écrire', async () => {
    const anon = env.unauthenticatedContext().firestore();
    await assertSucceeds(getDocs(query(collection(anon, 'products'), where('deleted', '==', false))));
    await assertSucceeds(getDoc(doc(anon, 'config', 'shop')));
    await assertFails(setDoc(doc(anon, 'products', 'p1'), product('x', 1)));
  });

  it('un compte connecté non administrateur ne peut pas écrire', async () => {
    const db = env.authenticatedContext(OTHER).firestore();
    await assertFails(setDoc(doc(db, 'products', 'p1'), product(OTHER, 1)));
    await assertFails(setDoc(doc(db, 'admins', OTHER), { role: 'owner' }));
  });

  it('l\'administrateur crée puis modifie avec rev +1', async () => {
    const db = env.authenticatedContext(ADMIN).firestore();
    await assertSucceeds(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 1)));
    await assertFails(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 1, { price: 1 })),
      'même révision : refusé (écrasement silencieux)');
    await assertFails(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 3)));
    await assertSucceeds(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 2, { price: 600000 })));
  });

  it('refuse les données invalides', async () => {
    const db = env.authenticatedContext(ADMIN).firestore();
    await assertFails(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 1, { price: -5 })));
    await assertFails(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 1, { name: '' })));
    await assertFails(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 1, { availability: 'gratuit' })));
    await assertFails(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 1, { pirate: true })));
    await assertFails(setDoc(doc(db, 'products', 'p2'), product(ADMIN, 1)), 'id incohérent');
    await assertFails(setDoc(doc(db, 'products', 'p1'), product(OTHER, 1)), 'auteur usurpé');
    await assertFails(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 1, { serverUpdatedAt: new Date(0) })));
  });

  it('aucune suppression physique, seulement des marqueurs', async () => {
    const db = env.authenticatedContext(ADMIN).firestore();
    await assertSucceeds(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 1)));
    await assertFails(deleteDoc(doc(db, 'products', 'p1')));
    await assertSucceeds(setDoc(doc(db, 'products', 'p1'), product(ADMIN, 2, { deleted: true, media: [] })));
  });

  it('catégories et paramètres', async () => {
    const db = env.authenticatedContext(ADMIN).firestore();
    await assertSucceeds(setDoc(doc(db, 'categories', 'cat-gaming'), {
      id: 'cat-gaming', name: 'Gaming', position: 7, updatedAt: 1, deleted: false,
      rev: 1, updatedBy: ADMIN, serverUpdatedAt: serverTimestamp(),
    }));
    const shop = {
      shopName: 'SAWADOGO PRÉCOMMANDE', description: 'Desc', whatsappNumber: '+226 54 23 18 37',
      whatsappMessage: 'Bonjour [NOM DU PRODUIT] [PRIX]', deliveryInfo: '', airFreightDelay: '10 j',
      seaFreightDelay: '60 j', preorderTerms: 'Acompte', primaryColor: 0xFF111111,
      accentColor: 0xFFB8963E, backgroundColor: 0xFFFAF8F4, logo: null, banner: null,
      updatedAt: 1, deleted: false, rev: 1, updatedBy: ADMIN, serverUpdatedAt: serverTimestamp(),
    };
    await assertSucceeds(setDoc(doc(db, 'config', 'shop'), shop));
    await assertFails(setDoc(doc(db, 'config', 'autre'), shop));
    const other = env.authenticatedContext(OTHER).firestore();
    await assertFails(updateDoc(doc(other, 'config', 'shop'), { whatsappNumber: '+226 00 00 00 00' }));
  });

  it('un administrateur lit sa fiche admin, pas celle des autres', async () => {
    await assertSucceeds(getDoc(doc(env.authenticatedContext(ADMIN).firestore(), 'admins', ADMIN)));
    await assertSucceeds(getDoc(doc(env.authenticatedContext(OTHER).firestore(), 'admins', OTHER)));
    await assertFails(getDoc(doc(env.authenticatedContext(OTHER).firestore(), 'admins', ADMIN)));
    await assertFails(getDocs(collection(env.authenticatedContext(ADMIN).firestore(), 'admins')));
  });
});

describe('Storage', () => {
  const img = new Uint8Array([1, 2, 3]);
  it('lecture publique, envoi réservé aux administrateurs', async () => {
    const admin = env.authenticatedContext(ADMIN).storage();
    await assertSucceeds(uploadBytes(ref(admin, 'products/p1/m1.jpg'), img, { contentType: 'image/jpeg' }));
    await assertSucceeds(getBytes(ref(env.unauthenticatedContext().storage(), 'products/p1/m1.jpg')));
    await assertFails(uploadBytes(ref(env.unauthenticatedContext().storage(), 'products/p1/m2.jpg'), img, { contentType: 'image/jpeg' }));
    await assertFails(uploadBytes(ref(env.authenticatedContext(OTHER).storage(), 'products/p1/m2.jpg'), img, { contentType: 'image/jpeg' }));
    await assertFails(deleteObject(ref(env.authenticatedContext(OTHER).storage(), 'products/p1/m1.jpg')));
    await assertSucceeds(deleteObject(ref(admin, 'products/p1/m1.jpg')));
  });

  it('types de fichiers et emplacements contrôlés', async () => {
    const admin = env.authenticatedContext(ADMIN).storage();
    await assertSucceeds(uploadBytes(ref(admin, 'products/p1/v.mp4'), img, { contentType: 'video/mp4' }));
    await assertFails(uploadBytes(ref(admin, 'products/p1/x.exe'), img, { contentType: 'application/octet-stream' }));
    await assertFails(uploadBytes(ref(admin, 'branding/v.mp4'), img, { contentType: 'video/mp4' }));
    await assertFails(uploadBytes(ref(admin, 'ailleurs/a.jpg'), img, { contentType: 'image/jpeg' }));
  });
});

describe('Données publiées par l\'application Flutter', () => {
  // Fichier généré par `flutter test test/remote_payload_test.dart`.
  const payloads = JSON.parse(readFileSync('tests/fixtures/payloads.json', 'utf8'));
  // Ce qu'ajoute FirebaseRemoteGateway.pushDoc à chaque écriture.
  const meta = (rev, deleted = false) => ({
    deleted, rev, updatedBy: ADMIN, serverUpdatedAt: serverTimestamp(),
  });

  it('produit, produit sans catégorie, produit supprimé', async () => {
    const db = env.authenticatedContext(ADMIN).firestore();
    await assertSucceeds(setDoc(doc(db, 'products', 'p1'), { ...payloads.product, ...meta(1) }));
    await assertSucceeds(setDoc(doc(db, 'products', 'p1'), { ...payloads.productNoCategory, ...meta(2) }));
    await assertSucceeds(setDoc(doc(db, 'products', 'p1'), { ...payloads.productDeleted, ...meta(3, true) }));
  });

  it('catégorie et paramètres', async () => {
    const db = env.authenticatedContext(ADMIN).firestore();
    await assertSucceeds(setDoc(doc(db, 'categories', 'cat-gaming'), { ...payloads.category, ...meta(1) }));
    await assertSucceeds(setDoc(doc(db, 'config', 'shop'), { ...payloads.settings, ...meta(1) }));
  });
});
