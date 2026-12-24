// Vignettes des 26 modèles de site (/b/thumbs/<id>.jpg), prises sur la boutique d'exemple avec les vraies polices.
// Usage : node site_thumbs.mjs <url du build servi> <dossier de sortie>
import { chromium } from 'playwright';
import { mkdirSync } from 'node:fs';
const [, , base, out] = process.argv;
mkdirSync(out, { recursive: true });
const ids = ['classique', 'minimal', 'luxe', 'mode', 'tech', 'beaute', 'promo', 'produit', 'magazine', 'catalogue', 'bijoux', 'enfants', 'maison', 'epicerie', 'aurora', 'noir', 'souk', 'sport', 'parfum', 'electro', 'florale', 'elegance', 'mega', 'urban', 'unique', 'lancement'];
const b = await chromium.launch();
// Téléphone (net, écran Retina) : <id>.jpg ; ordinateur : <id>-pc.jpg (page d'accueil et Studio)
const shots = [
  { w: 390, h: 780, dsf: 2, suffix: '', q: 78 },
  { w: 1280, h: 800, dsf: 1, suffix: '-pc', q: 78 },
];
for (const s of shots) {
  const p = await b.newPage({ viewport: { width: s.w, height: s.h }, deviceScaleFactor: s.dsf });
  for (const id of ids) {
    for (const lang of ['fr', 'ar']) {
      try {
        await p.goto(`${base}/b/index.html?demo&fonts&nobadge&lang=${lang}&t=${id}`, { waitUntil: 'networkidle', timeout: 30000 });
        await p.waitForTimeout(900);
        await p.screenshot({ path: `${out}/${id}${s.suffix}${lang === 'ar' ? '-ar' : ''}.jpg`, type: 'jpeg', quality: s.q });
        console.log('ok', id, s.suffix || 'tel', lang);
      } catch (e) { console.log('fail', id, lang, e.message); }
    }
  }
  await p.close();
}
await b.close();
