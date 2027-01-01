// Captures d'écran automatiques (taille téléphone) pour vérifier le design. Usage : node shots.mjs <url> <dossier>
// Pages publiques, puis les espaces connectés avec les comptes de test (connexion prouvée par le jeton GitHub, sans mot de passe).
import { chromium } from 'playwright';
const [, , base, out] = process.argv;
const sb = process.env.SUPABASE_URL, key = process.env.SUPABASE_ANON_KEY;
const site = process.env.SITE_URL || 'https://houmti-d71f3--market-dwb4h8g2.web.app';
let pid = '', sid = '';
try {
  const r = await fetch(`${sb}/rest/v1/rpc/mk_share_index`, { method: 'POST', headers: { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' }, body: '{}' });
  const d = await r.json();
  pid = d.products?.[0]?.id ?? ''; sid = d.stores?.[0]?.id ?? '';
} catch (e) { console.log('index', e.message); }

// Session d'un compte de test
async function session(role) {
  try {
    const u = process.env.ACTIONS_ID_TOKEN_REQUEST_URL, t = process.env.ACTIONS_ID_TOKEN_REQUEST_TOKEN;
    if (!u || !t) return null;
    const o = await (await fetch(`${u}&audience=lena-market-test`, { headers: { Authorization: `Bearer ${t}` } })).json();
    const r = await fetch(`${sb}/functions/v1/mk-test-session`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', apikey: key, 'x-github-oidc': o.value }, body: JSON.stringify({ role }),
    });
    const j = await r.json();
    if (!j.session) { console.log('session', role, j.error); return null; }
    return j.session;
  } catch (e) { console.log('session', role, e.message); return null; }
}

const post = pid ? `${site}/p/${pid}/` : site;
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
  ['11-achat-post', `/?shared_url=${encodeURIComponent(post)}`, null, null, 12000],
  // Arabe (de droite à gauche)
  ['20-ar-accueil', '/?lang=ar'],
  ...(pid ? [['21-ar-produit', `/?lang=ar&p=${pid}`]] : []),
  ...(sid ? [['22-ar-boutique', `/?lang=ar&s=${sid}`]] : []),
  ['23-ar-profil', '/?lang=ar&tab=4'],
  ['24-ar-achat-post', `/?lang=ar&shared_url=${encodeURIComponent(post)}`, null, null, 12000],
  // Comptes de test
  ['30-client-accueil', '/', null, 'client'],
  ['31-client-commandes', '/?tab=3', null, 'client'],
  ['32-client-profil', '/?tab=4', null, 'client'],
  ['33-client-achat-post', `/?shared_url=${encodeURIComponent(post)}`, null, 'client', 12000],
  ['34-client-demandes', '/?screen=requests', null, 'client'],
  ['35-client-commande', '/?screen=last-order', null, 'client', 10000],
  ['36-client-notifications', '/?screen=notifications', null, 'client'],
  ['37-client-favoris', '/?screen=favorites', null, 'client'],
  ['38-client-suivis', '/?screen=follows', null, 'client'],
  ['39-client-adresses', '/?screen=addresses', null, 'client'],
  ['3a-client-parrainage', '/?screen=referral', null, 'client'],
  ['3b-client-securite', '/?screen=security', null, 'client'],
  ['3c-client-confidentialite', '/?screen=privacy', null, 'client'],
  ['3d-client-achats', '/?screen=purchases', null, 'client'],
  ['3e-client-support', '/?screen=support', null, 'client'],
  ['3f-client-fiabilite', '/?screen=reliability', null, 'client'],
  ['3g-client-telephone', '/?screen=phone', null, 'client'],
  ['3h-client-paiement', '/?screen=checkout', null, 'client'],
  ['3i-client-devenir-vendeur', '/?screen=upgrade', null, 'client'],
  ['12-boutiques', '/?screen=stores'],
  ['13-mentions-legales', '/?screen=legal'],
  ['14-cgu', '/?screen=cgu'],
  ['15-confidentialite', '/?screen=legal-privacy'],
  ['40-commercant', '/?screen=merchant', null, 'merchant', 9000, 4],
  ['41-commercant-produits', '/?screen=merchant&ptab=1', null, 'merchant'],
  ['42-commercant-commandes', '/?screen=merchant&ptab=2', null, 'merchant'],
  ['43-commercant-boutique', '/?screen=merchant&ptab=3', null, 'merchant'],
  ['44-commercant-plus', '/?screen=merchant&ptab=4', null, 'merchant'],
  ['45-commercant-nouveau-produit', '/?screen=product-new', null, 'merchant'],
  ['46-commercant-import-posts', '/?screen=import', null, 'merchant'],
  ['47-commercant-conditions', '/?screen=merchant-terms', null, 'merchant'],
  ['48-commercant-sms', '/?screen=sms', null, 'merchant'],
  ['49-commercant-site', '/?screen=site', null, 'merchant', 9000],
  ['4a-commercant-collections', '/?screen=collections', null, 'merchant', 8000],
  ['4b-commercant-journal', '/?screen=journal', null, 'merchant', 8000],
  ['4c-commercant-clients', '/?screen=customers', null, 'merchant', 8000],
  ['4d-commercant-stats-produits', '/?screen=product-stats', null, 'merchant', 8000],
  ['4e-commercant-studio', '/?screen=studio', null, 'merchant', 8000],
  ['4f-commercant-equipe', '/?screen=team', null, 'merchant', 8000],
  ['4g-commercant-automatisations', '/?screen=automations', null, 'merchant', 8000],
  ['4h-commercant-api', '/?screen=developer', null, 'merchant', 8000],
  ['4i-commercant-ia', '/?screen=ai', null, 'merchant', 8000],
  ['4j-inscription-commercant', '/?screen=merchant', null, 'client', 9000],
  ['50-societe', '/?screen=company', null, 'company'],
  ['51-societe-offres', '/?screen=company&ptab=1', null, 'company'],
  ['52-societe-commandes', '/?screen=company&ptab=2', null, 'company'],
  ['53-societe-livreurs', '/?screen=company&ptab=3', null, 'company'],
  ['54-societe-caisse', '/?screen=company&ptab=4', null, 'company'],
  ['55-societe-ordinateur', '/?screen=company', { width: 1366, height: 900 }, 'company'],
  ['60-livreur', '/?screen=driver', null, 'driver'],
  ['61-livreur-portefeuille', '/?screen=wallet', null, 'driver'],
];
const cache = {};
const browser = await chromium.launch();
for (const [name, path, vp, role, wait, scrolls] of shots) {
  const ctx = await browser.newContext({ viewport: vp ?? { width: 390, height: 844 }, deviceScaleFactor: vp ? 1 : 1.5, locale: 'fr-FR' });
  if (role) {
    cache[role] ??= await session(role);
    const s = cache[role];
    if (!s) { await ctx.close(); continue; }
    const k = `sb-${new URL(sb).hostname.split('.')[0]}-auth-token`;
    await ctx.addInitScript(([k, v]) => { localStorage.setItem(k, v); localStorage.setItem('flutter.' + k, JSON.stringify(v)); }, [k, JSON.stringify(s)]);
  }
  const page = await ctx.newPage();
  try {
    await page.goto(base + path, { waitUntil: 'networkidle', timeout: 60000 });
    await page.waitForTimeout(wait ?? 7000);
    await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 72 });
    // Captures en descendant dans la page (vidéos tutoriels)
    for (let i = 1; i <= (scrolls ?? 0); i++) {
      await page.mouse.move(195, 520);
      await page.mouse.wheel(0, 640);
      await page.waitForTimeout(900);
      await page.screenshot({ path: `${out}/${name}-s${i}.jpg`, type: 'jpeg', quality: 72 });
    }
    console.log('ok', name);
  } catch (e) { console.log('fail', name, e.message); }
  await ctx.close();
}
await browser.close();
