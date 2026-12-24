// LENA — importer les produits de l'ancien site d'un commerçant (Shopify, WooCommerce, ou tout site avec fiches produits).
// action "scan"   : lit le site et renvoie la liste des produits trouvés (rien n'est enregistré).
// action "import" : copie les photos dans LENA et crée les produits choisis, HORS LIGNE, au nom du commerçant connecté
//                   (mêmes droits que l'app : mk_product_save). Le commerçant vérifie puis les affiche.
// Sécurité : seulement http(s) vers des adresses publiques, 3 redirections au plus, délais et tailles limités.
import { createClient } from 'npm:@supabase/supabase-js@2';

const CORS = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
const UA = 'Mozilla/5.0 (compatible; LENA-Import/1.0; +https://lena.tn)';
const MAX_ITEMS = 150, MAX_PAGES = 60, MAX_HTML = 3_000_000, MAX_IMG = 6_000_000;

type Item = { name: string; price: number | null; old_price: number | null; description: string; images: string[]; variants: { label: string; price: number | null }[]; source_url: string };

const json = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { ...CORS, 'Content-Type': 'application/json' } });

// ------------------------------------------------------------------ Adresses autorisées (pas de réseau interne)
function publicUrl(raw: string): URL | null {
  let u: URL;
  try { u = new URL(raw.trim().match(/^https?:\/\//i) ? raw.trim() : 'https://' + raw.trim()); } catch { return null; }
  if (!/^https?:$/.test(u.protocol) || u.username || u.password) return null;
  if (u.port && !['80', '443'].includes(u.port)) return null;
  const h = u.hostname.toLowerCase().replace(/^\[|\]$/g, '');
  if (!h.includes('.') || /(^|\.)(localhost|local|internal|lan|home|corp|intranet)$/.test(h)) return null;
  if (/^[\d.]+$/.test(h)) {
    const p = h.split('.').map(Number);
    if (p.length !== 4 || p.some((x) => isNaN(x) || x > 255)) return null;
    if (p[0] === 10 || p[0] === 127 || p[0] === 0 || (p[0] === 169 && p[1] === 254) || (p[0] === 172 && p[1] >= 16 && p[1] <= 31) ||
        (p[0] === 192 && p[1] === 168) || (p[0] === 100 && p[1] >= 64 && p[1] <= 127) || p[0] >= 224) return null;
  }
  if (h.includes(':')) return null; // adresses IPv6 littérales refusées
  return u;
}

async function hostIsPublic(u: URL): Promise<boolean> {
  if (/^[\d.]+$/.test(u.hostname)) return true; // déjà vérifiée par publicUrl
  try {
    const ips = await Deno.resolveDns(u.hostname, 'A');
    return ips.length > 0 && ips.every((ip) => publicUrl('http://' + ip + '/') !== null);
  } catch {
    return true; // résolution indisponible dans l'environnement : la vérification du nom suffit
  }
}

async function get(raw: string, accept = 'text/html,application/json;q=0.9,*/*;q=0.5', max = MAX_HTML): Promise<{ url: string; type: string; body: Uint8Array } | null> {
  let url = raw;
  for (let hop = 0; hop < 4; hop++) {
    const u = publicUrl(url);
    if (!u || !(await hostIsPublic(u))) return null;
    let r: Response;
    try {
      r = await fetch(u, { redirect: 'manual', headers: { 'User-Agent': UA, Accept: accept }, signal: AbortSignal.timeout(12000) });
    } catch { return null; }
    if (r.status >= 300 && r.status < 400) {
      const loc = r.headers.get('location'); await r.body?.cancel();
      if (!loc) return null;
      url = new URL(loc, u).toString(); continue;
    }
    if (!r.ok || !r.body) { await r.body?.cancel(); return null; }
    const len = Number(r.headers.get('content-length') || 0);
    if (len > max) { await r.body.cancel(); return null; }
    const reader = r.body.getReader(); const parts: Uint8Array[] = []; let n = 0;
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      n += value.length; if (n > max) { await reader.cancel(); return null; }
      parts.push(value);
    }
    const body = new Uint8Array(n); let o = 0; for (const p of parts) { body.set(p, o); o += p.length; }
    return { url: u.toString(), type: (r.headers.get('content-type') || '').toLowerCase(), body };
  }
  return null;
}
const text = (b: Uint8Array) => new TextDecoder().decode(b);
async function getJson(url: string): Promise<any> {
  const r = await get(url, 'application/json');
  if (!r) return null;
  try { return JSON.parse(text(r.body)); } catch { return null; }
}

// ------------------------------------------------------------------ Nettoyage
const strip = (h: string) => String(h ?? '').replace(/<(script|style)[\s\S]*?<\/\1>/gi, ' ').replace(/<br\s*\/?>|<\/p>|<\/li>/gi, '\n').replace(/<[^>]+>/g, ' ')
  .replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>')
  .replace(/[ \t]+/g, ' ').replace(/\n\s*\n+/g, '\n').trim();
function num(v: unknown): number | null {
  if (v == null || v === '') return null;
  const s = String(v).replace(/[^\d.,]/g, '');
  if (!s) return null;
  const n = Number(s.includes(',') && !s.includes('.') ? s.replace(',', '.') : s.replace(/,/g, ''));
  return isFinite(n) && n > 0 ? Math.round(n * 1000) / 1000 : null;
}
const absImg = (src: unknown, base: string) => { try { const u = new URL(String(src).replace(/^\/\//, 'https://'), base); return /^https?:$/.test(u.protocol) ? u.toString() : null; } catch { return null; } };
function clean(i: Partial<Item>, base: string): Item | null {
  const name = strip(i.name || '').slice(0, 140);
  if (name.length < 2) return null;
  const imgs = [...new Set((i.images || []).map((s) => absImg(s, base)).filter(Boolean) as string[])].slice(0, 8);
  let price = i.price ?? null, old = i.old_price ?? null;
  if (old != null && price != null && old <= price) old = null;
  return { name, price, old_price: old, description: strip(i.description || '').slice(0, 2000), images: imgs,
    variants: (i.variants || []).filter((v) => v.label && v.label.toLowerCase() !== 'default title').slice(0, 20).map((v) => ({ label: strip(v.label).slice(0, 60), price: v.price })),
    source_url: i.source_url || base };
}

// ------------------------------------------------------------------ Shopify, WooCommerce, pages produits (JSON-LD / Open Graph)
async function shopify(origin: string): Promise<Item[]> {
  const out: Item[] = [];
  for (let page = 1; page <= 3 && out.length < MAX_ITEMS; page++) {
    const j = await getJson(`${origin}/products.json?limit=250&page=${page}`);
    const ps = Array.isArray(j?.products) ? j.products : [];
    if (!ps.length) break;
    for (const p of ps) {
      const vs = Array.isArray(p.variants) ? p.variants : [];
      const it = clean({
        name: p.title, description: p.body_html, images: (p.images || []).map((x: any) => x.src),
        price: num(vs[0]?.price), old_price: num(vs[0]?.compare_at_price),
        variants: vs.length > 1 ? vs.map((v: any) => ({ label: v.title, price: num(v.price) })) : [],
        source_url: p.handle ? `${origin}/products/${p.handle}` : origin,
      }, origin);
      if (it) out.push(it);
    }
  }
  return out;
}

async function woo(origin: string): Promise<Item[]> {
  const out: Item[] = [];
  for (let page = 1; page <= 3 && out.length < MAX_ITEMS; page++) {
    const j = await getJson(`${origin}/wp-json/wc/store/v1/products?per_page=100&page=${page}`);
    if (!Array.isArray(j) || !j.length) break;
    for (const p of j) {
      const minor = Number(p.prices?.currency_minor_unit ?? 2);
      const cv = (v: unknown) => { const n = num(v); return n == null ? null : Math.round((n / Math.pow(10, minor)) * 1000) / 1000; };
      const it = clean({
        name: p.name, description: p.description || p.short_description, images: (p.images || []).map((x: any) => x.src),
        price: cv(p.prices?.sale_price ?? p.prices?.price), old_price: p.on_sale ? cv(p.prices?.regular_price) : null,
        variants: [], source_url: p.permalink || origin,
      }, origin);
      if (it) out.push(it);
    }
  }
  return out;
}

function ldProducts(html: string, base: string): Item[] {
  const out: Item[] = [];
  const blocks = [...html.matchAll(/<script[^>]+type=["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/gi)].map((m) => m[1]);
  const visit = (n: any) => {
    if (!n || typeof n !== 'object') return;
    if (Array.isArray(n)) return n.forEach(visit);
    const t = [].concat(n['@type'] || []).map(String);
    if (t.includes('Product')) {
      const offers = [].concat(n.offers || []).flatMap((o: any) => o?.['@type'] === 'AggregateOffer' ? [o, ...[].concat(o.offers || [])] : [o]);
      const o0: any = offers[0] || {};
      const it = clean({
        name: n.name, description: n.description, images: [].concat(n.image || []).map((x: any) => typeof x === 'string' ? x : x?.url),
        price: num(o0.price ?? o0.lowPrice), old_price: num(o0.priceSpecification?.price && o0.priceSpecification.price !== o0.price ? o0.priceSpecification.price : null),
        variants: offers.length > 1 ? offers.slice(0, 20).map((o: any) => ({ label: String(o.name || o.sku || ''), price: num(o.price) })).filter((v) => v.label) : [],
        source_url: n.url ? String(n.url) : base,
      }, base);
      if (it) out.push(it);
    }
    for (const k of ['@graph', 'itemListElement', 'item', 'mainEntity']) if (n[k]) visit(n[k]);
  };
  for (const b of blocks) { try { visit(JSON.parse(b.trim())); } catch { /* bloc illisible */ } }
  return out;
}
function ogProduct(html: string, base: string): Item | null {
  const meta = (p: string) => (html.match(new RegExp(`<meta[^>]+(?:property|name)=["']${p}["'][^>]*content=["']([^"']*)["']`, 'i')) ||
    html.match(new RegExp(`<meta[^>]+content=["']([^"']*)["'][^>]*(?:property|name)=["']${p}["']`, 'i')) || [])[1];
  const price = num(meta('product:price:amount') || meta('og:price:amount'));
  const type = meta('og:type') || '';
  if (price == null && !/product/i.test(type)) return null;
  return clean({ name: meta('og:title'), description: meta('og:description'), images: [meta('og:image')].filter(Boolean) as string[], price, old_price: null, variants: [], source_url: base }, base);
}
function productLinks(html: string, base: string): string[] {
  const out = new Set<string>(); const origin = new URL(base).origin;
  for (const m of html.matchAll(/<(?:loc|a[^>]+href=["'])\s*([^<"'\s]+)/gi)) {
    try {
      const u = new URL(m[1].replace(/&amp;/g, '&'), base);
      if (u.origin !== origin) continue;
      if (/\/(product|products|produit|produits|shop|boutique|p|item|article)\/[^/?#]+/i.test(u.pathname) && !/\.(jpe?g|png|webp|gif|css|js|xml)$/i.test(u.pathname)) {
        u.hash = ''; out.add(u.toString());
      }
    } catch { /* lien invalide */ }
  }
  return [...out];
}
async function generic(start: string): Promise<Item[]> {
  const first = await get(start);
  if (!first) return [];
  const html = text(first.body);
  const found: Item[] = ldProducts(html, first.url);
  let links = productLinks(html, first.url);
  // Plan du site : souvent la liste complète des fiches produits
  const origin = new URL(first.url).origin;
  for (const sm of [`${origin}/sitemap.xml`, `${origin}/product-sitemap.xml`, `${origin}/sitemap_products_1.xml`]) {
    if (links.length >= MAX_PAGES) break;
    const s = await get(sm, 'application/xml,text/xml,*/*');
    if (!s) continue;
    const x = text(s.body);
    links = [...new Set([...links, ...productLinks(x, origin)])];
    // index de plans du site : on suit les plans « product »
    for (const m of x.matchAll(/<loc>\s*([^<\s]+(?:product|produit)[^<\s]*\.xml)\s*<\/loc>/gi)) {
      const s2 = await get(m[1], 'application/xml,text/xml,*/*');
      if (s2) links = [...new Set([...links, ...productLinks(text(s2.body), origin)])];
      if (links.length >= MAX_PAGES) break;
    }
  }
  links = links.filter((l) => l !== first.url).slice(0, MAX_PAGES);
  for (let i = 0; i < links.length && found.length < MAX_ITEMS; i += 6) {
    const pages = await Promise.all(links.slice(i, i + 6).map((l) => get(l)));
    for (const p of pages) {
      if (!p) continue;
      const h = text(p.body);
      const ld = ldProducts(h, p.url);
      if (ld.length) found.push(...ld.map((x) => ({ ...x, source_url: x.source_url === p.url || !x.source_url ? p.url : x.source_url })));
      else { const og = ogProduct(h, p.url); if (og) found.push(og); }
    }
  }
  return found;
}

// ------------------------------------------------------------------ Design de l'ancien site → site LENA Pro dans le même style
type Design = { title: string; tagline: string; logo: string | null; cover: string | null; color: string | null; accent: string | null; dark: boolean;
  font: string; hfont: string; radius: number; template: string; whatsapp: string | null; fonts_seen: string[] };
const FONTS = ['Cairo', 'Tajawal', 'Almarai', 'Reem Kufi', 'El Messiri', 'Amiri', 'Baloo Bhaijaan 2', 'Poppins', 'Montserrat', 'Inter', 'Playfair Display', 'DM Serif Display', 'Marcellus', 'Lora'];
function hex6(c: string): string | null {
  c = c.trim().toLowerCase();
  let m = c.match(/^#([0-9a-f]{3})$/); if (m) return '#' + m[1].split('').map((x) => x + x).join('');
  m = c.match(/^#([0-9a-f]{6})([0-9a-f]{2})?$/); if (m) return '#' + m[1];
  m = c.match(/^rgba?\(\s*(\d+)[\s,]+(\d+)[\s,]+(\d+)/); if (m) return '#' + [m[1], m[2], m[3]].map((x) => Math.min(255, +x).toString(16).padStart(2, '0')).join('');
  m = c.match(/^(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})$/); if (m) return '#' + [m[1], m[2], m[3]].map((x) => Math.min(255, +x).toString(16).padStart(2, '0')).join('');
  return null;
}
function hsl(h: string) {
  const r = parseInt(h.slice(1, 3), 16) / 255, g = parseInt(h.slice(3, 5), 16) / 255, b = parseInt(h.slice(5, 7), 16) / 255;
  const mx = Math.max(r, g, b), mn = Math.min(r, g, b), l = (mx + mn) / 2, d = mx - mn;
  const s = d === 0 ? 0 : d / (1 - Math.abs(2 * l - 1));
  let hh = 0; if (d) hh = mx === r ? ((g - b) / d) % 6 : mx === g ? (b - r) / d + 2 : (r - g) / d + 4;
  return { h: (hh * 60 + 360) % 360, s, l };
}
const vivid = (h: string) => { const x = hsl(h); return x.s > 0.28 && x.l > 0.12 && x.l < 0.82; };
function mapFont(names: string[], heading: boolean): string {
  for (const n of names) { const f = FONTS.find((x) => x.toLowerCase() === n.toLowerCase()); if (f) return f; }
  const all = names.join(' ').toLowerCase();
  if (/playfair|bodoni|didot|cormorant|garamond|baskerville|libre caslon|prata|cinzel|abril/.test(all)) return heading ? 'Playfair Display' : 'Lora';
  if (/serif|merriweather|lora|crimson|georgia|times|noto serif|eb garamond/.test(all) && !/sans/.test(all)) return heading ? 'DM Serif Display' : 'Lora';
  if (/montserrat|raleway|oswald|bebas|anton|archivo|league/.test(all)) return 'Montserrat';
  if (/poppins|nunito|quicksand|rubik|outfit|urbanist|baloo|comfortaa|dm sans|jost|lexend/.test(all)) return 'Poppins';
  if (/cairo|tajawal|almarai|kufi|arabic|amiri|messiri|harmattan/.test(all)) return 'Cairo';
  return 'Inter';
}
async function design(page: { url: string; body: Uint8Array }, count: number): Promise<Design> {
  const html = text(page.body), base = page.url;
  const meta = (p: string) => (html.match(new RegExp(`<meta[^>]+(?:property|name)=["']${p}["'][^>]*content=["']([^"']*)["']`, 'i')) ||
    html.match(new RegExp(`<meta[^>]+content=["']([^"']*)["'][^>]*(?:property|name)=["']${p}["']`, 'i')) || [])[1] || '';
  // Feuilles de style du site (3 au plus) + styles dans la page
  let css = [...html.matchAll(/<style[^>]*>([\s\S]*?)<\/style>/gi)].map((m) => m[1]).join('\n') + '\n' +
    [...html.matchAll(/style=["']([^"']+)["']/gi)].map((m) => m[1]).join(';');
  const sheets = [...html.matchAll(/<link[^>]+rel=["'][^"']*stylesheet[^"']*["'][^>]*>/gi)].map((m) => (m[0].match(/href=["']([^"']+)["']/i) || [])[1]).filter(Boolean) as string[];
  const fontLinks = sheets.filter((h) => /fonts\.googleapis\.com/.test(h)).concat([...html.matchAll(/fonts\.googleapis\.com\/css2?\?[^"'\s)]+/gi)].map((m) => m[0]));
  for (const h of sheets.filter((h) => !/fonts\.googleapis/.test(h)).slice(0, 3)) {
    const r = await get(new URL(h.replace(/&amp;/g, '&'), base).toString(), 'text/css,*/*', 800_000);
    if (r) css += '\n' + text(r.body);
  }
  // Polices
  const gf = fontLinks.flatMap((h) => [...decodeURIComponent(h).matchAll(/family=([^&:;]+)/g)].map((m) => m[1].replace(/\+/g, ' ').trim()));
  const ff = [...css.matchAll(/font-family\s*:\s*([^;}]+)/gi)].map((m) => m[1].split(',')[0].replace(/["']/g, '').trim()).filter((x) => x && !/^(var\(|inherit|initial|sans-serif|serif|system-ui|-apple|monospace|icons?|font ?awesome)/i.test(x));
  const hf = [...css.matchAll(/h[1-3][^{]{0,60}\{[^}]*font-family\s*:\s*([^;}]+)/gi)].map((m) => m[1].split(',')[0].replace(/["']/g, '').trim());
  const seen = [...new Set([...gf, ...ff])].slice(0, 8);
  const font = mapFont([...gf, ...ff], false), hfont = mapFont([...hf, ...gf, ...ff], true);
  // Couleurs : couleur du thème, variables « primary/accent/brand/button », puis couleurs vives les plus utilisées
  const named: string[] = [];
  const tc = hex6(meta('theme-color')); if (tc && vivid(tc)) named.push(tc);
  for (const m of css.matchAll(/--[\w-]*(primary|brand|accent|main|button|btn|theme|secondary|highlight)[\w-]*\s*:\s*([^;}]+)/gi)) {
    const c = hex6(m[2]); if (c && vivid(c)) named.push(c);
  }
  const freq: Record<string, number> = {};
  for (const m of css.matchAll(/#[0-9a-fA-F]{3,8}\b|rgba?\([^)]+\)/g)) { const c = hex6(m[0]); if (c && vivid(c)) freq[c] = (freq[c] || 0) + 1; }
  const ranked = [...new Set([...named, ...Object.entries(freq).sort((a, b) => b[1] - a[1]).map((x) => x[0])])];
  const color = ranked[0] || null;
  const accent = ranked.find((c) => color && Math.min(Math.abs(hsl(c).h - hsl(color).h), 360 - Math.abs(hsl(c).h - hsl(color).h)) > 35) || null;
  // Fond sombre ?
  const bodyBg = (css.match(/(?:^|[}\s])(?:body|html)\s*\{[^}]*background(?:-color)?\s*:\s*([^;}]+)/i) || [])[1];
  const bg = bodyBg ? hex6(bodyBg.trim().split(/\s+/)[0]) : null;
  const dark = !!bg && hsl(bg).l < 0.2;
  // Arrondis des boutons
  const rads = [...css.matchAll(/(?:btn|button)[^{]{0,80}\{[^}]*border-radius\s*:\s*(\d+)px/gi)].map((m) => +m[1]).filter((n) => n <= 60).sort((a, b) => a - b);
  const radius = rads.length ? Math.min(40, rads[Math.floor(rads.length / 2)]) : 12;
  // Logo, grande image, nom, slogan
  const imgs = [...html.matchAll(/<img\b[^>]*>/gi)].map((m) => m[0]);
  const logoTag = imgs.find((t) => /logo/i.test(t)) || '';
  const srcOf = (t: string) => (t.match(/\b(?:data-src|src)=["']([^"']+)["']/i) || [])[1];
  const icon = [...html.matchAll(/<link[^>]+rel=["'](?:apple-touch-icon|icon)[^"']*["'][^>]*>/gi)].map((m) => (m[0].match(/href=["']([^"']+)["']/i) || [])[1]).filter(Boolean).pop();
  const logo = absImg(srcOf(logoTag) || icon || '', base);
  const heroTag = imgs.find((t) => /hero|banner|slide|slider|cover/i.test(t) && !/logo/i.test(t)) || '';
  const bgHero = (css.match(/(?:hero|banner|slide)[^{]{0,80}\{[^}]*background(?:-image)?\s*:[^;}]*url\(["']?([^"')]+)/i) || [])[1];
  const cover = absImg(meta('og:image') || srcOf(heroTag) || bgHero || '', base);
  const rawTitle = meta('og:site_name') || (html.match(/<title[^>]*>([^<]+)/i) || [])[1] || new URL(base).hostname.replace(/^www\./, '');
  const title = strip(rawTitle).split(/\s[|–—-]\s/)[0].slice(0, 60);
  const tagline = strip(meta('description') || meta('og:description')).slice(0, 140);
  const wa = (html.match(/(?:wa\.me\/|api\.whatsapp\.com\/send\?phone=)(\+?\d{8,15})/i) || [])[1] || null;
  // Modèle LENA Pro le plus proche, en plus beau
  const serif = /Playfair|DM Serif|Lora|Marcellus/.test(hfont);
  const template = dark ? (serif ? 'noir' : 'urban') : serif ? 'elegance' : count >= 40 ? 'mega' : count <= 2 ? 'unique' : 'florale';
  return { title, tagline, logo, cover, color, accent, dark, font, hfont, radius, template, whatsapp: wa ? wa.replace(/\D/g, '') : null, fonts_seen: seen };
}

async function scan(raw: string): Promise<{ items: Item[]; source: string; design: Design | null }> {
  const u = publicUrl(raw);
  if (!u) throw new Error('Adresse invalide. Exemple : www.ma-boutique.tn');
  const origin = u.origin;
  let items = await shopify(origin), source = 'shopify';
  if (!items.length) { items = await woo(origin); source = 'woocommerce'; }
  if (!items.length) { items = await generic(u.toString()); source = 'pages'; }
  // doublons (même nom)
  const seen = new Set<string>();
  items = items.filter((i) => { const k = i.name.toLowerCase(); if (seen.has(k)) return false; seen.add(k); return true; }).slice(0, MAX_ITEMS);
  let d: Design | null = null;
  try { const home = await get(u.toString()); if (home) d = await design(home, items.length); } catch (e) { console.error('design', String(e).slice(0, 120)); }
  return { items, source, design: d };
}

// ------------------------------------------------------------------ Import (photos copiées dans LENA, produits hors ligne)
const EXT: Record<string, string> = { 'image/jpeg': 'jpg', 'image/jpg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'image/gif': 'gif', 'image/avif': 'avif' };
async function copyImage(db: any, uid: string, src: string, n: number): Promise<string | null> {
  const r = await get(src, 'image/avif,image/webp,image/*,*/*;q=0.5', MAX_IMG);
  if (!r) return null;
  const type = r.type.split(';')[0].trim();
  const ext = EXT[type];
  if (!ext) return null;
  const path = `${uid}/import-${Date.now()}-${n}-${Math.random().toString(36).slice(2, 7)}.${ext}`;
  const { error } = await db.storage.from('mk-public').upload(path, r.body, { contentType: type, upsert: false });
  return error ? null : path;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const auth = req.headers.get('Authorization') ?? '';
    const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
    const { data: u } = await db.auth.getUser();
    if (!u?.user) return json({ error: 'Connectez-vous à LENA.' }, 401);
    // Réservé aux commerçants (propriétaire ou équipe « stock ») : mk_merchant_products refuse les autres
    const { error: notMerchant } = await db.rpc('mk_merchant_products');
    if (notMerchant) return json({ error: notMerchant.message }, 403);

    const body = await req.json().catch(() => ({}));
    if (body.action === 'scan') {
      const r = await scan(String(body.url || ''));
      return json(r);
    }
    if (body.action === 'apply_design') {
      const d = body.design || {};
      const { data: cur, error: e1 } = await db.rpc('mk_merchant_site');
      if (e1) return json({ error: e1.message }, 403);
      const brand: Record<string, string> = {};
      const lg = typeof d.logo === 'string' ? await copyImage(db, u.user.id, d.logo, 0) : null;
      const cv = typeof d.cover === 'string' ? await copyImage(db, u.user.id, d.cover, 1) : null;
      if (lg) brand.p_logo = lg;
      if (cv) brand.p_cover = cv;
      if (lg || cv) await db.rpc('mk_merchant_branding', brand);
      const okHex = (v: unknown) => typeof v === 'string' && /^#[0-9a-f]{6}$/i.test(v) ? v : undefined;
      const site = {
        ...(cur?.site || {}),
        template: String(d.template || 'florale'),
        color: okHex(d.color), accent: okHex(d.accent),
        font: FONTS.includes(d.font) ? d.font : 'Inter',
        title: typeof d.title === 'string' && d.title.trim() ? d.title.trim().slice(0, 60) : cur?.site?.title,
        subtitle: typeof d.tagline === 'string' && d.tagline.trim() ? d.tagline.trim().slice(0, 140) : cur?.site?.subtitle,
        whatsapp: typeof d.whatsapp === 'string' && /^\d{8,15}$/.test(d.whatsapp) ? d.whatsapp : cur?.site?.whatsapp,
        theme: { ...(cur?.site?.theme || {}), mode: d.dark ? 'dark' : 'light', hfont: FONTS.includes(d.hfont) ? d.hfont : undefined,
          radius: Number.isFinite(+d.radius) ? Math.max(0, Math.min(40, Math.round(+d.radius))) : undefined, anim: true },
        sections: undefined, // les sections du modèle Pro choisi
      };
      const { error: e2 } = await db.rpc('mk_merchant_site_draft', { p_slug: cur.slug, p_site: JSON.parse(JSON.stringify(site)) });
      if (e2) return json({ error: e2.message }, 400);
      return json({ ok: true, logo: !!lg, cover: !!cv, template: site.template });
    }
    if (body.action === 'import') {
      const items: Item[] = (Array.isArray(body.items) ? body.items : []).slice(0, 10);
      const done: { name: string; id?: string; error?: string }[] = [];
      for (const raw of items) {
        const it = clean(raw, String(raw?.source_url || 'https://lena.tn'));
        if (!it) continue;
        const price = Number(raw?.price) > 0 ? Number(raw.price) : it.price ?? it.variants.find((v) => v.price)?.price ?? null;
        if (!price) { done.push({ name: it.name, error: 'Prix introuvable' }); continue; }
        const imgs: string[] = [];
        for (let k = 0; k < it.images.length && imgs.length < 6; k++) {
          const p = await copyImage(db, u.user.id, it.images[k], k);
          if (p) imgs.push(p);
        }
        const { data: id, error } = await db.rpc('mk_product_save', {
          p_id: null, p_name: it.name, p_description: it.description || null, p_category: null,
          p_price: price, p_old_price: it.old_price, p_stock: 1, p_images: imgs,
          p_specs: [], p_variants: it.variants.map((v) => ({ label: v.label, price: v.price, stock: 1 })), p_active: false,
        });
        done.push(error ? { name: it.name, error: error.message } : { name: it.name, id: String(id) });
      }
      return json({ done });
    }
    return json({ error: 'action inconnue' }, 400);
  } catch (e) {
    console.error('mk-import-site', String((e as Error)?.message ?? e).slice(0, 200));
    const msg = (e as Error)?.message || 'Erreur';
    return json({ error: msg }, /^Adresse invalide/.test(msg) ? 400 : 500);
  }
});
