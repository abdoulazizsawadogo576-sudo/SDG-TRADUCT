// Construit public/app.js à partir de src/main.js.
// La configuration Firebase est lue dans ../config/firebase.json (la même
// que celle de l'application Android).
//   node build.mjs              -> production
//   node build.mjs --emulator   -> tests locaux avec l'émulateur Firebase
import { build } from 'esbuild';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const emulator = process.argv.includes('--emulator');
const outArg = process.argv.find((a) => a.startsWith('--out='));
const outfile = outArg ? outArg.slice(6) : join(here, 'public', 'app.js');

const raw = JSON.parse(readFileSync(join(here, '..', 'config', 'firebase.json'), 'utf8'));
const config = emulator
  ? { apiKey: 'demo', projectId: 'demo-sawadogo', storageBucket: 'demo-sawadogo.appspot.com', appId: 'demo' }
  : {
      apiKey: raw.FIREBASE_API_KEY,
      authDomain: raw.FIREBASE_AUTH_DOMAIN || (raw.FIREBASE_PROJECT_ID ? `${raw.FIREBASE_PROJECT_ID}.firebaseapp.com` : ''),
      projectId: raw.FIREBASE_PROJECT_ID,
      storageBucket: raw.FIREBASE_STORAGE_BUCKET,
      messagingSenderId: raw.FIREBASE_MESSAGING_SENDER_ID,
      appId: raw.FIREBASE_WEB_APP_ID,
    };

await build({
  entryPoints: [join(here, 'src', 'main.js')],
  bundle: true,
  minify: true,
  format: 'esm',
  target: ['es2020', 'chrome90', 'safari14'],
  outfile,
  define: {
    __FIREBASE_CONFIG__: JSON.stringify(config),
    __USE_EMULATOR__: JSON.stringify(emulator),
  },
  legalComments: 'none',
});
console.log(`Catalogue web construit : ${outfile}${emulator ? ' (émulateur)' : ''}`);
if (!emulator && !config.projectId) {
  console.warn('⚠ config/firebase.json est vide : le site affichera « catalogue non configuré ».');
}
