// Vignettes des 24 modèles de site (/b/thumbs/<id>.jpg), prises sur la boutique d'exemple avec les vraies polices.
// Usage : node site_thumbs.mjs <url du build servi> <dossier de sortie>
import { chromium } from 'playwright';
import { mkdirSync } from 'node:fs';
const [, , base, out] = process.argv;
mkdirSync(out, { recursive: true });
const ids = ['classique', 'minimal', 'luxe', 'mode', 'tech', 'beaute', 'promo', 'produit', 'magazine', 'catalogue', 'bijoux', 'enfants', 'maison', 'epicerie', 'aurora', 'noir', 'souk', 'sport', 'parfum', 'electro', 'florale', 'elegance', 'mega', 'urban', 'resto', 'cafe', 'unique', 'lancement'];
const b = await chromium.launch();
const p = await b.newPage({ viewport: { width: 390, height: 780 }, deviceScaleFactor: 1 });
for (const id of ids) {
  for (const lang of ['fr', 'ar']) {
    try {
      await p.goto(`${base}/b/index.html?demo&fonts&nobadge&lang=${lang}&t=${id}`, { waitUntil: 'networkidle', timeout: 30000 });
      await p.waitForTimeout(600);
      await p.screenshot({ path: `${out}/${id}${lang === 'ar' ? '-ar' : ''}.jpg`, type: 'jpeg', quality: 72 });
      console.log('ok', id, lang);
    } catch (e) { console.log('fail', id, lang, e.message); }
  }
}
await b.close();
