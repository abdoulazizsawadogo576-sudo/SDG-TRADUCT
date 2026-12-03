// Test de bout en bout du catalogue web avec l'émulateur Firebase.
//   cd firebase && npx firebase emulators:exec --only firestore,storage \
//     --project demo-sawadogo "node tests/web_e2e.mjs <dossier_images> <dossier_captures>"
import { createServer } from 'node:http';
import { readFileSync, existsSync, mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join, extname, resolve } from 'node:path';
import { execFileSync } from 'node:child_process';
import assert from 'node:assert/strict';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc, Timestamp } from 'firebase/firestore';
import { ref, uploadBytes } from 'firebase/storage';

const [imagesDir, shotsDir] = process.argv.slice(2).map((p) => resolve(p));
mkdirSync(shotsDir, { recursive: true });
const webDir = resolve('../web_catalogue');
const outDir = resolve(shotsDir, 'site');
mkdirSync(outDir, { recursive: true });
execFileSync('node', [join(webDir, 'build.mjs'), '--emulator', `--out=${join(outDir, 'app.js')}`], { stdio: 'inherit' });

const env = await initializeTestEnvironment({
  projectId: 'demo-sawadogo',
  firestore: { rules: readFileSync('firestore.rules', 'utf8') },
  storage: { rules: readFileSync('storage.rules', 'utf8') },
});
await env.clearFirestore();
const BUCKET = 'demo-sawadogo.appspot.com';
const url = (p) => `http://127.0.0.1:9199/v0/b/${BUCKET}/o/${encodeURIComponent(p)}?alt=media`;

await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  const st = ctx.storage(`gs://${BUCKET}`);
  const ts = Timestamp.now();
  const meta = { rev: 1, updatedBy: 'admin', serverUpdatedAt: ts, updatedAt: 1 };
  const cats = [['cat-telephones-et-tablettes', 'Téléphones et tablettes'], ['cat-montres-connectees', 'Montres connectées'],
    ['cat-chaussures', 'Chaussures'], ['cat-accessoires', 'Accessoires'], ['cat-gaming', 'Gaming']];
  for (const [i, [id, name]] of cats.entries()) {
    await setDoc(doc(db, 'categories', id), { id, name, position: i, deleted: false, ...meta });
  }
  const items = [
    ['p1', 'iPhone 15 Pro Max 256 Go', 650000, 'cat-telephones-et-tablettes', 'preorder', 'phone'],
    ['p2', 'Montre connectée GT4 Pro', 45000, 'cat-montres-connectees', 'in_stock', 'watch'],
    ['p3', 'Baskets Runner Edition', 27500, 'cat-chaussures', 'unavailable', 'shoe'],
    ['p4', 'Sac à main <img src=x onerror=alert(1)>', 18000, 'cat-accessoires', 'preorder', 'bag'],
  ];
  for (const [i, [id, name, price, categoryId, availability, img]] of items.entries()) {
    const path = `products/${id}/m-${id}.jpg`;
    await uploadBytes(ref(st, path), readFileSync(join(imagesDir, `${img}.jpg`)), { contentType: 'image/jpeg' });
    await setDoc(doc(db, 'products', id), {
      id, name, price, categoryId, availability, createdAt: 100 - i, deleted: false, mainMediaId: `m-${id}`,
      description: 'Produit neuf, importé directement de Chine.\nGarantie 6 mois.',
      specs: [{ label: 'Garantie', value: '6 mois' }, { label: 'Origine', value: 'Chine' }],
      media: [{ id: `m-${id}`, type: 'image', url: url(path), storagePath: path }], ...meta,
    });
  }
  await setDoc(doc(db, 'products', 'p-deleted'), { id: 'p-deleted', name: 'Produit supprimé', price: 1, deleted: true, createdAt: 1, media: [], ...meta });
  await setDoc(doc(db, 'config', 'shop'), {
    shopName: 'SAWADOGO PRÉCOMMANDE', description: 'Vos articles importés de Chine, livrés au Burkina Faso. Téléphones, montres, mode et électronique.',
    whatsappNumber: '+226 54 23 18 37',
    whatsappMessage: 'Bonjour, je suis intéressé(e) par ce produit : [NOM DU PRODUIT].\nPrix affiché : [PRIX] FCFA.\nJe voudrais avoir plus d\'informations sur la disponibilité et les conditions de précommande.',
    deliveryInfo: 'Livraison à Ouagadougou et envoi dans tout le Burkina Faso.', airFreightDelay: '10 à 21 jours',
    seaFreightDelay: '45 à 75 jours', preorderTerms: 'Acompte de 50 % à la commande.', primaryColor: 0xff111111,
    accentColor: 0xffb8963e, backgroundColor: 0xfffaf8f4, logo: null, banner: null, deleted: false, ...meta,
  });
});

// Serveur statique : fichiers du site + app.js construit pour l'émulateur.
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.webmanifest': 'application/manifest+json' };
const server = createServer((req, res) => {
  const p = new URL(req.url, 'http://x').pathname;
  const name = p === '/' ? 'index.html' : p.slice(1);
  const file = name === 'app.js' ? join(outDir, 'app.js') : join(webDir, 'public', name);
  if (!existsSync(file)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'content-type': types[extname(file)] || 'application/octet-stream' });
  res.end(readFileSync(file));
}).listen(5055);

const { chromium } = createRequire(import.meta.url)('playwright');
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 });
const errors = [];
page.on('pageerror', (e) => errors.push(e.message));
page.on('dialog', (d) => { errors.push(`dialog: ${d.message()}`); d.dismiss(); });

try {
  await page.goto('http://127.0.0.1:5055/');
  await page.waitForSelector('.card');
  await page.waitForFunction(() => [...document.images].every((i) => i.complete));
  assert.equal(await page.locator('.card').count(), 4, '4 produits (le supprimé est masqué)');
  assert.ok(await page.getByText('<img src=x onerror=alert(1)>', { exact: false }).count() >= 1, 'texte affiché tel quel');
  assert.equal(await page.locator('.card img[src=x]').count(), 0, 'pas d\'injection HTML');
  assert.equal(await page.locator('.chip').count(), 5, 'Tout + 4 catégories non vides (Gaming masquée)');
  await page.screenshot({ path: join(shotsDir, 'web-accueil.png') });

  await page.fill('input[type=search]', 'montre');
  assert.equal(await page.locator('.card').count(), 1);
  await page.fill('input[type=search]', '');
  await page.getByRole('button', { name: 'Chaussures' }).click();
  assert.equal(await page.locator('.card').count(), 1);
  await page.getByRole('button', { name: 'Tout' }).click();

  await page.locator('.card', { hasText: 'iPhone' }).click();
  await page.waitForSelector('.detail h1');
  const href = await page.locator('.wa-btn').getAttribute('href');
  const expected = 'Bonjour, je suis intéressé(e) par ce produit : iPhone 15 Pro Max 256 Go.\n' +
    'Prix affiché : 650 000 FCFA.\nJe voudrais avoir plus d\'informations sur la disponibilité et les conditions de précommande.';
  assert.ok(href.startsWith('https://wa.me/22654231837?text='), href);
  assert.equal(decodeURIComponent(href.split('text=')[1]), expected);
  assert.equal(await page.locator('.wa-btn').innerText(), 'Précommander sur WhatsApp');
  await page.waitForFunction(() => [...document.images].every((i) => i.complete));
  await page.screenshot({ path: join(shotsDir, 'web-produit.png'), fullPage: true });

  await page.goto('http://127.0.0.1:5055/#/infos');
  await page.waitForSelector('.block');
  await page.screenshot({ path: join(shotsDir, 'web-infos.png'), fullPage: true });

  const desk = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  await desk.goto('http://127.0.0.1:5055/');
  await desk.waitForSelector('.card');
  await desk.waitForFunction(() => [...document.images].every((i) => i.complete));
  await desk.screenshot({ path: join(shotsDir, 'web-ordinateur.png') });

  assert.deepEqual(errors, [], 'aucune erreur JavaScript');
  console.log('✔ Catalogue web : tous les contrôles sont passés.');
} finally {
  await browser.close();
  server.close();
  await env.cleanup();
}
