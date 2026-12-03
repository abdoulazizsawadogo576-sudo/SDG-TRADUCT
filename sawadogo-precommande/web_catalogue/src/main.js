// Catalogue web public — Sawadogo Précommande 🇨🇳🇧🇫
// Lecture seule : les règles Firestore interdisent toute écriture publique.
import { initializeApp } from 'firebase/app';
import {
  getFirestore, connectFirestoreEmulator, collection, query, where,
  getDocs, doc, getDoc,
} from 'firebase/firestore/lite';

/* global __FIREBASE_CONFIG__, __USE_EMULATOR__ */
const CONFIG = __FIREBASE_CONFIG__;
const CACHE_KEY = 'sawadogo-catalogue-v1';

const DEFAULTS = {
  shopName: 'SAWADOGO PRÉCOMMANDE',
  description: 'Vos articles importés de Chine, livrés au Burkina Faso.',
  whatsappNumber: '+226 54 23 18 37',
  whatsappMessage:
    'Bonjour, je suis intéressé(e) par ce produit : [NOM DU PRODUIT].\n' +
    'Prix affiché : [PRIX] FCFA.\n' +
    "Je voudrais avoir plus d'informations sur la disponibilité et les conditions de précommande.",
  deliveryInfo: '', airFreightDelay: '', seaFreightDelay: '', preorderTerms: '',
  primaryColor: 0xff111111, accentColor: 0xffb8963e, backgroundColor: 0xfffaf8f4,
  logo: null, banner: null,
};

const AVAIL = {
  in_stock: { label: 'Disponible', cls: 'ok' },
  preorder: { label: 'Sur précommande', cls: 'pre' },
  unavailable: { label: 'Indisponible', cls: 'off' },
};

const state = { shop: { ...DEFAULTS }, categories: [], products: [], q: '', cat: null, loaded: false };

// ------------------------------------------------------------------ Utils

/** Crée un élément DOM ; le texte est toujours inséré via textContent. */
function h(tag, attrs = {}, ...children) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v == null || v === false) continue;
    if (k === 'class') el.className = v;
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else el.setAttribute(k, v === true ? '' : String(v));
  }
  for (const c of children.flat()) {
    if (c == null || c === false) continue;
    el.append(c instanceof Node ? c : document.createTextNode(String(c)));
  }
  return el;
}

const nf = new Intl.NumberFormat('fr-FR');
const fcfa = (n) => `${nf.format(n).replace(/ /g, ' ')} FCFA`;
const norm = (s) => (s || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
const hex = (argb) => `#${((argb ?? 0) & 0xffffff).toString(16).padStart(6, '0')}`;
const safeUrl = (u) => (typeof u === 'string' && (/^https:\/\//.test(u) || (__USE_EMULATOR__ && /^http:\/\/127\.0\.0\.1:/.test(u))) ? u : null);

function waLink(text) {
  const digits = String(state.shop.whatsappNumber || '').replace(/\D/g, '');
  return `https://wa.me/${digits}?text=${encodeURIComponent(text)}`;
}

function productMessage(p) {
  return String(state.shop.whatsappMessage || DEFAULTS.whatsappMessage)
    .replaceAll('[NOM DU PRODUIT]', p.name)
    .replaceAll('[PRIX]', nf.format(p.price).replace(/ /g, ' '));
}

function images(p) {
  const imgs = (p.media || []).filter((m) => m.type === 'image' && safeUrl(m.url));
  const main = imgs.find((m) => m.id === p.mainMediaId) || imgs[0];
  return main ? [main, ...imgs.filter((m) => m !== main)] : [];
}
const video = (p) => (p.media || []).find((m) => m.type === 'video' && safeUrl(m.url));
const categoryName = (id) => state.categories.find((c) => c.id === id)?.name;

// ------------------------------------------------------------------ Données

async function fetchAll() {
  const app = initializeApp(CONFIG);
  const db = getFirestore(app);
  if (__USE_EMULATOR__) connectFirestoreEmulator(db, '127.0.0.1', 8080);
  const live = (name) => getDocs(query(collection(db, name), where('deleted', '==', false)));
  const [cats, prods, shop] = await Promise.all([
    live('categories'), live('products'), getDoc(doc(db, 'config', 'shop')),
  ]);
  return {
    categories: cats.docs.map((d) => d.data()).sort((a, b) => a.position - b.position),
    products: prods.docs.map((d) => d.data()).sort((a, b) => b.createdAt - a.createdAt),
    shop: shop.exists() ? { ...DEFAULTS, ...shop.data() } : { ...DEFAULTS },
  };
}

function applyData(d) {
  state.categories = d.categories;
  state.products = d.products;
  state.shop = d.shop;
  state.loaded = true;
}

// ------------------------------------------------------------------ Rendu

const root = document.getElementById('app');

function applyTheme() {
  const s = state.shop;
  const r = document.documentElement.style;
  r.setProperty('--primary', hex(s.primaryColor));
  r.setProperty('--accent', hex(s.accentColor));
  r.setProperty('--bg', hex(s.backgroundColor));
  document.title = `${s.shopName} 🇨🇳🇧🇫`;
}

function logo() {
  const s = state.shop;
  if (s.logo && safeUrl(s.logo.url)) {
    return h('img', { class: 'logo-img', src: s.logo.url, alt: s.shopName });
  }
  const words = s.shopName.trim().toUpperCase().split(/\s+/);
  return h('div', { class: 'logo', 'aria-label': s.shopName },
    h('div', { class: 'logo-top' }, words[0] || ''),
    h('div', { class: 'logo-bottom' },
      h('span', { class: 'rule' }), h('span', {}, words.slice(1).join(' ')),
      h('span', { class: 'flags' }, '🇨🇳🇧🇫'), h('span', { class: 'rule' })));
}

function header(back) {
  return h('header', { class: 'top' },
    back ? h('a', { class: 'icon-btn', href: '#/', 'aria-label': 'Retour' }, '←')
      : h('a', { class: 'icon-btn', href: '#/infos', 'aria-label': 'Informations' }, 'ⓘ'),
    h('a', { href: '#/', class: 'brand' }, logo()),
    h('a', { class: 'icon-btn wa', href: waLink(`Bonjour ${state.shop.shopName}, je souhaite des informations.`), target: '_blank', rel: 'noopener', 'aria-label': 'WhatsApp' }, '✆'));
}

function badge(a) {
  const v = AVAIL[a] || AVAIL.preorder;
  return h('span', { class: `badge ${v.cls}` }, v.label);
}

function card(p) {
  const img = images(p)[0];
  const cat = categoryName(p.categoryId);
  return h('a', { class: 'card', href: `#/produit/${encodeURIComponent(p.id)}` },
    h('div', { class: 'thumb' },
      img ? h('img', { src: img.url, alt: p.name, loading: 'lazy' }) : h('div', { class: 'noimg' }, '◻'),
      badge(p.availability),
      video(p) ? h('span', { class: 'play' }, '▶') : null),
    h('div', { class: 'card-body' },
      cat ? h('div', { class: 'cat' }, cat) : null,
      h('div', { class: 'name' }, p.name),
      h('div', { class: 'price' }, fcfa(p.price))));
}

function renderHome() {
  const s = state.shop;
  const used = new Set(state.products.map((p) => p.categoryId));
  const cats = state.categories.filter((c) => used.has(c.id));
  if (state.cat && !cats.some((c) => c.id === state.cat)) state.cat = null;
  const q = norm(state.q).split(/\s+/).filter(Boolean);
  const list = state.products.filter((p) => {
    if (state.cat && p.categoryId !== state.cat) return false;
    const hay = norm(`${p.name} ${p.description} ${categoryName(p.categoryId) || ''} ${(p.specs || []).map((x) => `${x.label} ${x.value}`).join(' ')}`);
    return q.every((w) => hay.includes(w));
  });

  const banner = s.banner && safeUrl(s.banner.url)
    ? h('div', { class: 'banner-img' }, h('img', { src: s.banner.url, alt: '' }))
    : h('section', { class: 'banner' },
      h('div', { class: 'kicker' }, 'IMPORTÉ DE CHINE 🇨🇳 · LIVRÉ AU BURKINA 🇧🇫'),
      h('p', {}, s.description), h('span', { class: 'rule wide' }));

  const search = h('input', {
    type: 'search', placeholder: 'Rechercher un produit…', value: state.q, 'aria-label': 'Rechercher',
  });
  search.addEventListener('input', (e) => {
    state.q = e.target.value;
    const pos = e.target.selectionStart;
    render();
    const again = root.querySelector('input[type=search]');
    again.focus();
    again.setSelectionRange(pos, pos);
  });

  const chips = cats.length ? h('nav', { class: 'chips' },
    h('button', { class: state.cat ? 'chip' : 'chip on', onclick: () => { state.cat = null; render(); } }, 'Tout'),
    cats.map((c) => h('button', {
      class: state.cat === c.id ? 'chip on' : 'chip',
      onclick: () => { state.cat = state.cat === c.id ? null : c.id; render(); },
    }, c.name))) : null;

  const grid = list.length
    ? h('div', { class: 'grid' }, list.map(card))
    : h('div', { class: 'empty' }, state.products.length ? 'Aucun produit trouvé.' : 'Le catalogue arrive bientôt.');

  root.replaceChildren(header(false), h('main', {}, banner, h('div', { class: 'search' }, search), chips, grid),
    footer());
}

function footer() {
  return h('footer', {}, `${state.shop.shopName} 🇨🇳🇧🇫 · `,
    h('a', { href: '#/infos' }, 'Livraison et conditions'));
}

function renderProduct(id) {
  const p = state.products.find((x) => x.id === id);
  if (!p) {
    root.replaceChildren(header(true), h('main', {}, h('div', { class: 'empty' }, 'Produit introuvable.')));
    return;
  }
  const imgs = images(p);
  let current = 0;
  const mainImg = imgs.length ? h('img', { src: imgs[0].url, alt: p.name }) : h('div', { class: 'noimg' }, '◻');
  const thumbs = imgs.length > 1 ? h('div', { class: 'thumbs' }, imgs.map((m, i) => h('button', {
    class: i === 0 ? 'on' : '',
    'aria-label': `Photo ${i + 1}`,
    onclick: (e) => {
      current = i;
      mainImg.src = m.url;
      e.currentTarget.parentElement.querySelectorAll('button').forEach((b, j) => b.classList.toggle('on', j === current));
    },
  }, h('img', { src: m.url, alt: '', loading: 'lazy' })))) : null;
  const v = video(p);
  const s = state.shop;
  const cat = categoryName(p.categoryId);
  const pre = p.availability !== 'in_stock';

  root.replaceChildren(header(true), h('main', { class: 'detail' },
    h('div', { class: 'gallery' }, h('div', { class: 'main-img' }, mainImg), thumbs),
    h('div', { class: 'info' },
      cat ? h('div', { class: 'cat' }, cat) : null,
      h('h1', {}, p.name),
      h('div', { class: 'price-row' }, h('div', { class: 'price big' }, fcfa(p.price)), badge(p.availability)),
      pre ? h('div', { class: 'preorder' },
        s.airFreightDelay ? h('div', {}, '✈ Transport aérien : ', s.airFreightDelay) : null,
        s.seaFreightDelay ? h('div', {}, '⛴ Transport maritime : ', s.seaFreightDelay) : null,
        s.preorderTerms ? h('p', {}, s.preorderTerms) : null) : null,
      p.description ? [h('h2', {}, 'Description'), h('p', { class: 'desc' }, p.description)] : null,
      p.specs?.length ? [h('h2', {}, 'Caractéristiques'), h('table', { class: 'specs' },
        p.specs.map((x) => h('tr', {}, h('th', {}, x.label), h('td', {}, x.value))))] : null,
      v ? [h('h2', {}, 'Vidéo'), h('video', { src: v.url, controls: true, preload: 'metadata', playsinline: true })] : null,
      s.deliveryInfo ? [h('h2', {}, 'Livraison'), h('p', { class: 'desc' }, s.deliveryInfo)] : null,
      h('a', { class: 'wa-btn', href: waLink(productMessage(p)), target: '_blank', rel: 'noopener' },
        pre ? 'Précommander sur WhatsApp' : 'Commander sur WhatsApp'))),
  footer());
  window.scrollTo(0, 0);
}

function renderInfo() {
  const s = state.shop;
  const block = (title, body) => (body ? h('section', { class: 'block' }, h('h2', {}, title), h('p', {}, body)) : null);
  root.replaceChildren(header(true), h('main', { class: 'infos' },
    h('div', { class: 'center' }, logo()),
    h('p', { class: 'lead' }, s.description),
    block('Livraison', s.deliveryInfo),
    block('Transport aérien', s.airFreightDelay),
    block('Transport maritime', s.seaFreightDelay),
    block('Conditions de précommande', s.preorderTerms),
    block('WhatsApp', s.whatsappNumber),
    h('a', { class: 'wa-btn', href: waLink(`Bonjour ${s.shopName}, je souhaite des informations.`), target: '_blank', rel: 'noopener' }, 'Nous écrire sur WhatsApp')),
  footer());
  window.scrollTo(0, 0);
}

function render() {
  applyTheme();
  if (!state.loaded) {
    root.replaceChildren(h('div', { class: 'loading' }, logo(), h('div', { class: 'spinner' })));
    return;
  }
  const hash = decodeURIComponent(location.hash || '#/');
  if (hash.startsWith('#/produit/')) renderProduct(hash.slice('#/produit/'.length));
  else if (hash === '#/infos') renderInfo();
  else renderHome();
}

window.addEventListener('hashchange', render);

async function start() {
  if (!CONFIG.projectId) {
    root.replaceChildren(h('div', { class: 'empty' },
      'Catalogue non configuré : renseignez config/firebase.json puis reconstruisez le site.'));
    return;
  }
  // Affichage immédiat de la dernière version connue, puis actualisation.
  try {
    const cached = JSON.parse(localStorage.getItem(CACHE_KEY) || 'null');
    if (cached) applyData(cached);
  } catch { /* cache illisible */ }
  render();
  try {
    const data = await fetchAll();
    applyData(data);
    try { localStorage.setItem(CACHE_KEY, JSON.stringify(data)); } catch { /* quota */ }
    render();
  } catch (e) {
    console.error(e);
    if (!state.loaded) {
      root.replaceChildren(h('div', { class: 'empty' },
        'Connexion impossible. Vérifiez votre connexion Internet puis rechargez la page.'));
    }
  }
}

start();
