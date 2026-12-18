// Captures d'écran automatiques (taille téléphone) pour vérifier le design. Usage : node shots.mjs <url> <dossier>
import { chromium } from 'playwright';
const [, , base, out] = process.argv;
const sb = process.env.SUPABASE_URL, key = process.env.SUPABASE_ANON_KEY;
let pid = '', sid = '';
try {
  const r = await fetch(`${sb}/rest/v1/rpc/mk_share_index`, { method: 'POST', headers: { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' }, body: '{}' });
  const d = await r.json();
  pid = d.products?.[0]?.id ?? ''; sid = d.stores?.[0]?.id ?? '';
} catch (e) { console.log('index', e.message); }
const shots = [
  ['01-accueil', '/'],
  ['02-recherche', '/?tab=1'],
  ['03-panier', '/?tab=2'],
  ['04-commandes', '/?tab=3'],
  ['05-profil', '/?tab=4'],
  ['06-connexion', '/?screen=login'],
  ...(pid ? [['07-produit', `/?p=${pid}`]] : []),
  ...(sid ? [['08-boutique', `/?s=${sid}`]] : []),
  ['09-accueil-sombre', '/?dark=1'],
  ['10-connexion-ordinateur', '/?screen=login', { width: 1280, height: 800 }],
];
const browser = await chromium.launch();
for (const [name, path, vp] of shots) {
  const ctx = await browser.newContext({ viewport: vp ?? { width: 390, height: 844 }, deviceScaleFactor: vp ? 1 : 1.5, locale: 'fr-FR' });
  const page = await ctx.newPage();
  try {
    await page.goto(base + path, { waitUntil: 'networkidle', timeout: 60000 });
    await page.waitForTimeout(7000);
    await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 72 });
    console.log('ok', name);
  } catch (e) { console.log('fail', name, e.message); }
  await ctx.close();
}
await browser.close();
