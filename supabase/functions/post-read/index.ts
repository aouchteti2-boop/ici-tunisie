// Supabase Edge Function: post-read. Opens a shared post (Instagram, Facebook, TikTok) or a product page
// of any public shop website, and returns: shop, product, price, sizes, colours, photo.
// Public pages only, no login, one page at a time (30 an hour per person). Never opens private addresses.
// deno-lint-ignore-file no-explicit-any
import { createClient } from 'npm:@supabase/supabase-js@2';
import jpeg from 'npm:jpeg-js@0.4.4';

const SOCIAL = /(^|\.)(instagram\.com|facebook\.com|fb\.watch|fb\.me|tiktok\.com)$/;
const IMG = /(^|\.)(cdninstagram\.com|fbcdn\.net|tiktokcdn(-[a-z]+)?\.com|tiktokcdn-[a-z]+\.com|ibyteimg\.com|ibytedtos\.com)$/;
const UA = 'Mozilla/5.0 (compatible; LenaLinkPreview/1.1; +https://lena.tn)';
const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
const send = (d: any, s = 200) => Response.json(d, { status: s, headers: { ...cors, 'Cache-Control': 'no-store' } });
const fail = (s: number, m: string): never => { throw Object.assign(new Error(m), { s }); };
const un = (s: string) => s.replace(/&#x([\da-f]+);/gi, (_, h) => String.fromCodePoint(parseInt(h, 16))).replace(/&#(\d+);/g, (_, d) => String.fromCodePoint(+d)).replace(/&quot;/g, '"').replace(/&#039;|&apos;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&');
const meta = (h: string, k: string): string => { for (const t of h.match(/<meta\b[^>]*>/gi) || []) if (new RegExp(`(property|name|itemprop)=["']${k}["']`, 'i').test(t)) { const m = t.match(/content="([^"]*)"|content='([^']*)'/i); if (m) return un(m[1] ?? m[2]).trim(); } return ''; };
const clip = (s: unknown, n: number) => String(s ?? '').replace(/\s+/g, ' ').trim().slice(0, n);

// ---------- Safety: only public internet addresses ----------
const v4private = (ip: string) => { const p = ip.split('.').map(Number); if (p.length !== 4 || p.some((x) => isNaN(x))) return true;
  const [a, b] = p; return a === 0 || a === 10 || a === 127 || (a === 100 && b >= 64 && b <= 127) || (a === 169 && b === 254) || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168) || (a === 192 && b === 0) || (a === 198 && (b === 18 || b === 19)) || a >= 224; };
const v6private = (ip: string) => { const s = ip.toLowerCase(); return s === '::' || s === '::1' || /^(fc|fd|fe8|fe9|fea|feb|ff)/.test(s) || s.startsWith('::ffff:') || s.startsWith('64:ff9b') || s.startsWith('2001:db8'); };
const dnsOk = new Map<string, boolean>();
const doh = async (host: string, type: 'A' | 'AAAA'): Promise<string[]> => {
  const r = await fetch(`https://cloudflare-dns.com/dns-query?name=${encodeURIComponent(host)}&type=${type}`, { headers: { accept: 'application/dns-json' }, signal: AbortSignal.timeout(4000) });
  const j: any = await r.json().catch(() => ({}));
  return (j.Answer || []).filter((x: any) => x.type === (type === 'A' ? 1 : 28)).map((x: any) => String(x.data));
};
const publicHost = async (u: URL): Promise<boolean> => {
  const h = u.hostname.toLowerCase();
  if (u.protocol !== 'https:' || u.port || u.username || u.password) return false;
  if (SOCIAL.test(h) || IMG.test(h)) return true;
  if (!/^[a-z0-9.-]+\.[a-z]{2,}$/.test(h) || /\.(local|internal|lan|home|arpa|localhost|corp|intranet)$/.test(h)) return false; // no IP written as an address
  if (dnsOk.has(h)) return dnsOk.get(h)!;
  let ok = false;
  try { const [a, b] = await Promise.all([doh(h, 'A'), doh(h, 'AAAA')]); ok = a.length + b.length > 0 && !a.some(v4private) && !b.some(v6private); } catch { ok = false; }
  dnsOk.set(h, ok); return ok;
};

const open = async (u: URL, max = 1.5e6): Promise<any> => { // follows redirects, checking every address
  for (let i = 0; i < 6; i++) {
    if (!(await publicHost(u))) fail(400, 'host');
    const r = await fetch(u, { redirect: 'manual', headers: { 'User-Agent': UA, 'Accept-Language': 'fr,en;q=0.8,ar;q=0.6', Accept: 'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.5' }, signal: AbortSignal.timeout(8000) }), l = r.headers.get('location');
    if (r.status > 299 && r.status < 400 && l) { const n = new URL(l, u); if (SOCIAL.test(n.hostname) && /\/(accounts\/)?login|\/checkpoint/.test(n.pathname)) { let nx: URL | null = null; try { const v = n.searchParams.get('next'); if (v) { const x = new URL(v, n); if (SOCIAL.test(x.hostname)) nx = x; } } catch { /* none */ } return { u: nx || u, s: r.status, h: '', wall: true }; } u = n; continue; }
    let h = ''; const d = new TextDecoder(); for await (const c of (r.body || []) as any) { h += d.decode(c, { stream: true }); if (h.length > max) break; }
    return { u, s: r.status, h };
  }
  fail(502, 'redirects');
};

// ---------- Photo: fetched here, sent back as data; main colour read from the photo ----------
const picture = async (raw: string, base: URL): Promise<{ data: string; bytes?: Uint8Array; ct?: string }> => {
  try {
    let u = new URL(un(raw), base);
    for (let i = 0; i < 4; i++) {
      if (!(await publicHost(u))) return { data: '' };
      const r = await fetch(u, { redirect: 'manual', headers: { 'User-Agent': UA }, signal: AbortSignal.timeout(6000) }), l = r.headers.get('location');
      if (r.status > 299 && r.status < 400 && l) { u = new URL(l, u); continue; }
      const ct = (r.headers.get('content-type') || '').split(';')[0].trim();
      if (!r.ok || !/^image\/(jpeg|png|webp)$/.test(ct)) return { data: '' };
      const b = new Uint8Array(await r.arrayBuffer()); if (b.length > 900_000 || b.length < 200) return { data: '' };
      let s = ''; for (let k = 0; k < b.length; k += 0x8000) s += String.fromCharCode(...b.subarray(k, k + 0x8000));
      return { data: `data:${ct};base64,${btoa(s)}`, bytes: b, ct };
    }
  } catch { /* no picture */ }
  return { data: '' };
};

// ---------- Colours ----------
// key, words (fr / en / ar / derja / common shop words), RGB for the photo
const W = (latin: string, arabic: string) => new RegExp(`(?<![\\p{L}\\p{N}])(?:${latin})(?![\\p{L}\\p{N}])|${arabic}`, 'iu');
const COLORS: [string, RegExp, number[]][] = [
  ['black', W('noire?s?|black|negro|nero', 'كحل|أسود|اسود|سوداء'), [20, 20, 22]],
  ['white', W('blanc(he)?s?|white|ivoire|ivory|écru|ecru|off[- ]?white', 'أبيض|ابيض|بيضاء|بيض'), [245, 245, 242]],
  ['grey', W('gris(e|es)?|gr[ae]y|anthracite|charcoal', 'رمادي|رمادية|رصاصي'), [150, 152, 158]],
  ['beige', W('beiges?|cr[eè]me|cream|sable|sand|nude|taupe|camel', 'بيج|كريمي'), [222, 205, 170]],
  ['brown', W('marrons?|brown|chocolat|chocolate|cognac|caramel|tabac|havane', 'بني|قهوي|شكلاطي'), [120, 75, 45]],
  ['red', W('rouges?|red|bordeaux|burgundy|grenat|cerise|wine', 'أحمر|احمر|حمراء|حمر|بوردو'), [200, 35, 40]],
  ['pink', W('roses?|pink|fuchsia|framboise|saumon|salmon|poudr[ée]e?', 'وردي|روز|زهري'), [240, 140, 175]],
  ['blue', W('bleus?|blue|azur|turquoise|ciel|sky|denim', 'أزرق|ازرق|زرقاء|زرق|سماوي'), [40, 95, 210]],
  ['navy', W('marine|navy', 'كحلي|نيلي'), [30, 40, 85]],
  ['green', W('verts?|vertes?|green|kaki|khaki|olive|menthe|mint|émeraude|emerald|sapin', 'أخضر|اخضر|خضراء|خضر|زيتي'), [40, 140, 70]],
  ['yellow', W('jaunes?|yellow|moutarde|mustard|citron', 'أصفر|اصفر|صفراء|صفر'), [240, 205, 40]],
  ['orange', W('oranges?|corail|coral|brique|rouille|rust', 'برتقالي|ورنجي|اورنج'), [240, 120, 30]],
  ['purple', W('violets?|violettes?|mauves?|purple|lilas|lilac|lavande|lavender|prune|plum|aubergine', 'بنفسجي|موف|ليلكي'), [120, 60, 170]],
  ['gold', W('dor[ée]e?s?|gold(en)?|or rose|rose gold|champagne', 'ذهبي|دوري|دهبي'), [205, 170, 70]],
  ['silver', W('argent[ée]e?s?|silver|chrom[ée]|acier|steel', 'فضي|فضة'), [192, 192, 196]],
];
const colorKeys = (raw: string) => { // « bleu marine », « كحلي », « or rose » : une seule couleur
  const s = raw.replace(/bleus?\s+marine|navy\s+blue|كحلي/gi, ' marine ').replace(/\bor\s+rose\b|rose\s+gold/gi, ' gold ');
  return COLORS.filter(([, re]) => re.test(s)).map(([k]) => k);
};

// Main colour of the photo: the most frequent palette colour in the middle, minus the background seen on the edges
const photoColor = (b?: Uint8Array, ct?: string): string => {
  if (!b || ct !== 'image/jpeg') return '';
  try {
    const img = jpeg.decode(b, { useTArray: true, maxResolutionInMP: 4, maxMemoryUsageInMB: 96, formatAsRGBA: true });
    const { width: w, height: h, data } = img; if (!w || !h) return '';
    const near = (r: number, g: number, bl: number) => { let best = 0, bd = 1e9; for (let i = 0; i < COLORS.length; i++) { const [cr, cg, cb] = COLORS[i][2]; const d = 2 * (r - cr) ** 2 + 4 * (g - cg) ** 2 + 3 * (bl - cb) ** 2; if (d < bd) { bd = d; best = i; } } return best; };
    const count = (x0: number, x1: number, y0: number, y1: number) => { const c = new Array(COLORS.length).fill(0); const st = Math.max(2, Math.floor(Math.min(w, h) / 90));
      for (let y = y0; y < y1; y += st) for (let x = x0; x < x1; x += st) { const i = (y * w + x) * 4; c[near(data[i], data[i + 1], data[i + 2])]++; } return c; };
    const mid = count(Math.floor(w * .25), Math.floor(w * .75), Math.floor(h * .25), Math.floor(h * .75));
    const top = count(0, w, 0, Math.max(1, Math.floor(h * .06))), left = count(0, Math.max(1, Math.floor(w * .06)), 0, h);
    const edge = top.map((v, i) => v + left[i]);
    const bg = edge.indexOf(Math.max(...edge)), total = mid.reduce((a, v) => a + v, 0) || 1;
    const order = mid.map((v, i) => [v, i]).sort((a, z) => z[0] - a[0]);
    for (const [v, i] of order) { if (i === bg && order.length > 1 && v / total < .7) continue; return v / total >= .22 ? COLORS[i][0] : ''; }
  } catch { /* unreadable photo */ }
  return '';
};

// ---------- Sizes ----------
const CLOTH = ['XXS', 'XS', 'S', 'M', 'L', 'XL', 'XXL', '2XL', '3XL', '4XL'];
const normSize = (s: string) => { const x = clip(s, 12).toUpperCase().replace(/^(EU|FR|TAILLE|SIZE|POINTURE)\s*/, '').replace(/\s+/g, ''); return x === '2XL' ? 'XXL' : x; };
const sizesIn = (t: string): string[] => {
  const out = new Set<string>();
  const r = t.match(/(?<!\d)(3[0-9]|4[0-9])(?:[.,]5)?\s*(?:-|–|→|->|\/|à|au|a|jusqu'?à|to|حتى|لين|ل)\s*(3[0-9]|4[0-9])(?!\d)/i);
  if (r) { const a = +r[1], z = +r[2]; if (z > a && z - a <= 14) for (let n = a; n <= z; n++) out.add(String(n)); }
  const seq = t.match(/(?:\b(?:3[4-9]|4[0-8])\b[\s,/|-]+){2,}\b(?:3[4-9]|4[0-8])\b/);
  if (seq && /pointure|taille|size|dispo|disponible|مقاس|قياس|متوفر|موجود|pt\b|sabat|صباط/i.test(t)) for (const n of seq[0].match(/\d+/g)!) out.add(n);
  const cl = t.match(/(?:\b(?:XXS|XS|S|M|L|XL|XXL|2XL|3XL|4XL)\b[\s,/|-]+){1,}\b(?:XXS|XS|S|M|L|XL|XXL|2XL|3XL|4XL)\b/);
  if (cl) for (const n of cl[0].match(/XXS|XS|XXL|2XL|3XL|4XL|XL|S|M|L/g)!) out.add(normSize(n));
  const one = t.match(/(?:taille|size|قياس|مقاس)\s*:?\s*(XXS|XS|S|M|L|XL|XXL|2XL|3XL|4XL|3[4-9]|4[0-8])\b/i); if (one) out.add(normSize(one[1]));
  return [...out];
};
const sortSizes = (a: string[]) => [...new Set(a.map(normSize).filter((s) => s && s.length <= 6))].sort((x, y) => { const ix = CLOTH.indexOf(x), iy = CLOTH.indexOf(y);
  if (ix >= 0 && iy >= 0) return ix - iy; if (!isNaN(+x) && !isNaN(+y)) return +x - +y; return ix >= 0 ? -1 : iy >= 0 ? 1 : x.localeCompare(y); }).slice(0, 16);
const kindOf = (t: string, sizes: string[]): string => {
  if (/pointure|chaussure|basket|sneaker|escarpin|sandale|mocassin|botte|boots?|shoes?|claquette|mule\b|سباط|صباط|حذاء|صندل|شلاكة/i.test(t) || (sizes.length && sizes.every((s) => /^\d{2}$/.test(s) && +s >= 33 && +s <= 48))) return 'shoes';
  if (sizes.some((s) => CLOTH.includes(s)) || /\b(robe|pantalon|jean|chemise|t-?shirt|pull|veste|manteau|jupe|hoodie|sweat|blouse|pyjama|ensemble|abaya|jebba|kachabia|dress|shirt|jacket|coat|trousers|legging|short)s?\b|سروال|قميص|روبة|فستان|جاكيت|عباية|جبة|كبوط|سويتر/i.test(t)) return 'clothes';
  if (W('parfum|perfume|eau de|montre|watch|sac|bag|pochette|portefeuille|wallet|bijou|bijoux|collier|bracelet|bague|boucles?|lunettes|t[ée]l[ée]phone|phone|iphone|samsung|casque|écouteurs|airpods|chargeur|coque|maquillage|cr[eè]me|s[ée]rum|rouge [àa] l[eè]vres|savon|lampe|bougie|d[ée]co|vase|tapis|coussin|jouet', 'عطر|ساعة|شكارة|ساك|سلسلة|خاتم|نظارات|تليفون|سماعة|ماكياج|كريمة|لعبة').test(t)) return 'none';
  return '';
};

// ---------- Shop websites: structured product data ----------
const walk = (x: any, f: (o: any) => void, d = 0) => { if (!x || d > 6) return; if (Array.isArray(x)) { for (const y of x) walk(y, f, d + 1); return; } if (typeof x === 'object') { f(x); for (const k of ['@graph', 'mainEntity', 'itemListElement', 'hasVariant', 'isVariantOf']) if (x[k]) walk(x[k], f, d + 1); } };
const isType = (o: any, t: string) => [].concat(o['@type'] || []).some((y: any) => String(y).toLowerCase() === t);
const firstImg = (v: any): string => typeof v === 'string' ? v : Array.isArray(v) ? firstImg(v[0]) : v?.url || v?.contentUrl || '';
const webProduct = async (a: any, o: any) => {
  const h: string = a.h, colors = new Set<string>(), sizes = new Set<string>();
  for (const m of h.matchAll(/<script[^>]+type=["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/gi)) {
    let j: any; try { j = JSON.parse(m[1].trim()); } catch { continue; }
    walk(j, (p) => {
      if (!isType(p, 'product') && !isType(p, 'productgroup')) return;
      if (!o.title && p.name) o.title = clip(un(String(p.name)), 120);
      if (!o.img && p.image) o.img = firstImg(p.image);
      if (p.color) colors.add(clip(p.color, 30)); if (p.size) sizes.add(clip(typeof p.size === 'object' ? p.size.name : p.size, 12));
      if (p.brand?.name && !o.brand) o.brand = clip(p.brand.name, 60);
      for (const of of [].concat(p.offers || [])) { const pr = (of as any)?.price ?? (of as any)?.lowPrice; if (o.price == null && pr != null && !isNaN(+pr)) { o.price = +pr; o.currency = clip((of as any).priceCurrency, 4).toUpperCase(); } }
    });
  }
  // Shopify shops: the product's options (Taille, Couleur)
  const sh = a.u.pathname.match(/\/products\/([\w%-]+)/);
  if (sh && /cdn\.shopify\.com|Shopify\.(theme|shop)/.test(h)) {
    try { const r = await open(new URL(`/products/${sh[1]}.js`, a.u), 4e5); const p = JSON.parse(r.h);
      o.title ||= clip(p.title, 120); o.img ||= p.featured_image ? new URL(String(p.featured_image), a.u).href : '';
      if (o.price == null && p.price) o.price = p.price / 100;
      for (const op of p.options || []) { const n = String(op.name || ''); const vals = (op.values || []).map((v: any) => clip(v, 30));
        if (/size|taille|pointure|مقاس|قياس/i.test(n)) vals.forEach((v: string) => sizes.add(v)); else if (/colou?r|couleur|لون/i.test(n)) vals.forEach((v: string) => colors.add(v)); }
    } catch { /* fine */ }
  }
  // WooCommerce shops: the variations list
  const wv = h.match(/data-product_variations=["']([^"']+)["']/);
  if (wv) { try { for (const v of JSON.parse(un(wv[1]))) for (const [k, val] of Object.entries(v.attributes || {})) { const s = clip(decodeURIComponent(String(val)).replace(/-/g, ' '), 30); if (!s) continue;
    if (/size|taille|pointure|مقاس/i.test(k)) sizes.add(s); else if (/colou?r|couleur|لون/i.test(k)) colors.add(s); } } catch { /* fine */ } }
  if (o.price == null) { const p = meta(h, 'product:price:amount') || meta(h, 'og:price:amount') || meta(h, 'price'); if (p && !isNaN(+p.replace(',', '.'))) { o.price = +p.replace(',', '.'); o.currency = clip(meta(h, 'product:price:currency') || meta(h, 'og:price:currency') || meta(h, 'priceCurrency'), 4).toUpperCase(); } }
  o.shopColors = [...colors].filter(Boolean); o.shopSizes = [...sizes].filter(Boolean);
};

// Facebook: public "embedded post" page (the one websites use to show a public post)
const fbCanon = (u: URL): URL => {
  const x = new URL(u.href); x.hostname = 'www.facebook.com'; x.hash = '';
  if (x.pathname === '/story.php') x.pathname = '/permalink.php';
  const keep = ['story_fbid', 'id', 'v', 'fbid', 'set'];
  for (const k of [...x.searchParams.keys()]) if (!keep.includes(k)) x.searchParams.delete(k);
  return x;
};
const strip = (s: string) => un(s.replace(/<br\s*\/?>/gi, '\n').replace(/<\/p>/gi, '\n').replace(/<[^>]+>/g, '')).replace(/\n{3,}/g, '\n\n').trim();
const facebookEmbed = async (u: URL, o: any) => {
  const c = fbCanon(u);
  if (/^\/(share|login|checkpoint)\b/.test(c.pathname) && !c.search) return; // short link we could not open
  const video = /\/(watch|reel|reels|videos)\b/.test(c.pathname) || c.searchParams.has('v');
  const plug = new URL(`https://www.facebook.com/plugins/${video ? 'video' : 'post'}.php`);
  plug.searchParams.set('href', c.href); plug.searchParams.set('show_text', 'true'); plug.searchParams.set('width', '500');
  let h = '';
  try { const r = await open(plug); h = r.h || ''; } catch { return; }
  if (!h) return;
  // text of the post
  const msg = h.match(/data-testid="post_message"[^>]*>([\s\S]*?)<\/div>\s*<\/div>/) || h.match(/class="[^"]*userContent[^"]*"[^>]*>([\s\S]*?)<\/div>\s*<\/div>/);
  let text = msg ? strip(msg[1]) : '';
  if (!text) { const ps = [...h.matchAll(/<p>([\s\S]*?)<\/p>/g)].map((m) => strip(m[1])).filter(Boolean); text = ps.join('\n'); }
  if (text && !o.text) o.text = text;
  // page or person who posted
  const who = h.match(/class="[^"]*profileLink[^"]*"[^>]*>([^<]{2,80})</) || h.match(/<span class="_2_79 _50f7">([^<]{2,80})</) || h.match(/<a[^>]+href="https:\/\/www\.facebook\.com\/([\w.]{2,60})[^"]*"[^>]*><span[^>]*>([^<]{2,80})</);
  if (who && !o.shop) o.shop = un(who[who.length - 1]).trim();
  const hp = h.match(/href="https:\/\/www\.facebook\.com\/([\w.]{2,60})(?:\?|\/|")/); if (hp && !o.handle && !/^(plugins|sharer|login|watch|photo|groups|permalink|story|help|policies|privacy)/.test(hp[1])) o.handle = hp[1];
  // largest picture of the post (not the small profile pictures)
  if (!o.img) {
    let best = '', bw = 0;
    for (const m of h.matchAll(/<img\b[^>]*>/g)) {
      const tag = m[0], src = un((tag.match(/src="([^"]+)"/) || [])[1] || '');
      if (!/^https:\/\/[^/]*(fbcdn\.net)\//.test(src) || /[/_](p|s|c)\d{2,3}x\d{2,3}|\/cp0\/|emoji|rsrc\.php/.test(src)) continue;
      const w = +((tag.match(/width="(\d+)"/) || [])[1] || 0) || (/scaledImage|_46-i|img _/.test(tag) ? 400 : 120);
      if (w > bw) { bw = w; best = src; }
    }
    if (bw >= 150) o.img = best;
    if (!o.img && video) { const p = h.match(/"(?:preferred_thumbnail|thumbnailImage)"[^}]*?"uri":"([^"]+)"/) || h.match(/<img[^>]+class="[^"]*_1p6f[^"]*"[^>]+src="([^"]+)"/); if (p) o.img = un(p[1].replace(/\\\//g, '/')); }
  }
  console.log('fb-embed', video ? 'video' : 'post', { text: !!o.text, shop: !!o.shop, img: !!o.img, size: h.length });
};

const own = (u: URL): string => { // account name inside a full link
  const p = u.pathname.split('/').filter(Boolean), w = /^(p|reels?|stories|share|explore|tv|accounts|direct|watch|groups|photo|marketplace|story|permalink|events|login|videos|people|profile|media|hashtag|embed|unsupportedbrowser|index|l|t)(\.php)?$/;
  const x = /tiktok/.test(u.hostname) ? (p[0]?.[0] === '@' ? p[0].slice(1) : '') : p[0];
  return x && /^[\w.]{2,60}$/.test(x) && !w.test(x) && !/^\d+$/.test(x) ? x : '';
};

const read = async (raw: string) => {
  let u: any; try { u = new URL(raw); } catch { fail(400, 'link'); }
  if (u.protocol === 'http:') u.protocol = 'https:';
  const a = await open(u), host = a.u.hostname.toLowerCase();
  const network = /instagram/.test(host) ? 'instagram' : /tiktok/.test(host) ? 'tiktok' : SOCIAL.test(host) ? 'facebook' : 'web';
  const o: any = { network, shop: '', handle: network === 'web' ? '' : own(a.u), text: '', title: '', alt: '', link: a.u.origin + a.u.pathname + (network === 'web' ? a.u.search : ''), img: '', price: null, currency: '' };
  if (network === 'tiktok') {
    const r = await fetch('https://www.tiktok.com/oembed?url=' + encodeURIComponent(o.link), { headers: { 'User-Agent': UA }, signal: AbortSignal.timeout(8000) }), d = r.ok ? await r.json().catch(() => ({})) : {};
    o.shop = d.author_name || ''; o.text = d.title || ''; o.handle = (d.author_url || '').split('@')[1] || o.handle; o.img = d.thumbnail_url || '';
    const j = (k: string) => { const m = a.h.match(new RegExp('"' + k + '":("(?:[^"\\\\]|\\\\.)*")')); try { return m ? JSON.parse(m[1]) : ''; } catch { return ''; } }; // data TikTok puts in its public page
    o.shop ||= j('nickname'); o.text ||= j('desc') || meta(a.h, 'og:description') || meta(a.h, 'description'); o.img ||= meta(a.h, 'og:image');
  } else if (network === 'web') {
    o.shop = clip(meta(a.h, 'og:site_name') || meta(a.h, 'application-name'), 80) || host.replace(/^www\./, '');
    o.title = clip(meta(a.h, 'og:title') || un((a.h.match(/<title[^>]*>([\s\S]*?)<\/title>/i) || [])[1] || ''), 160);
    o.text = meta(a.h, 'og:description') || meta(a.h, 'description'); o.img = meta(a.h, 'og:image') || meta(a.h, 'og:image:url') || meta(a.h, 'twitter:image');
    const ld = { ...o, title: '', img: '' }; await webProduct(a, ld);
    if (ld.title) o.title = ld.title; o.img = ld.img || o.img; o.price = ld.price ?? null; o.currency = ld.currency || ''; o.brand = ld.brand || '';
    o.shopColors = ld.shopColors; o.shopSizes = ld.shopSizes;
    if (o.title && o.shop && o.title.endsWith(o.shop)) o.title = o.title.slice(0, -o.shop.length).replace(/[\s|–—:-]+$/, '');
    const wa = a.h.match(/wa\.me\/(?:\+?216)?(\d{8})\b/) || a.h.match(/(?:tel:|whatsapp[^0-9]{0,20})(?:\+?216)?\s?([2-9]\d(?:\s?\d){6})/i);
    if (wa) o.phone = wa[1].replace(/\s/g, '');
  } else {
    o.img = meta(a.h, 'og:image');
    const title = meta(a.h, 'og:title'), desc = meta(a.h, 'og:description') || meta(a.h, 'description'), c = meta(a.h, 'og:url');
    try { if (c) { const cu = new URL(c); if (SOCIAL.test(cu.hostname)) o.handle ||= own(cu); } } catch {}
    if (network === 'instagram') {
      const m = title.match(/^(.{1,80}?) (?:on|sur) Instagram\b/), q = desc.match(/ - ([\w.]{2,30}) (?:on|le) /);
      o.shop = m?.[1] || ''; o.handle ||= q?.[1] || ''; o.text = (desc.match(/: ["“]([\s\S]*)["”]\.?\s*$/) || title.match(/Instagram: ["“]([\s\S]*)["”]/) || [])[1] || '';
      const code = a.u.pathname.match(/\/(p|reel|tv)\/([\w-]+)/) || u.pathname.match(/\/(p|reel|tv)\/([\w-]+)/);
      if (code && (!o.handle || !o.img || !o.text)) { // the public embed page Instagram offers to other sites
        const e = await open(new URL(`https://www.instagram.com/${code[1]}/${code[2]}/embed/captioned/`));
        const im = e.h.match(/<img[^>]*class="EmbeddedMediaImage"[^>]*>/); if (im) { o.img ||= un((im[0].match(/src="([^"]+)"/) || [])[1] || ''); o.alt = clip(un((im[0].match(/alt="([^"]*)"/) || [])[1] || ''), 300); }
        o.handle ||= (e.h.match(/class="UsernameText"[^>]*>([\w.]{2,30})</) || e.h.match(/\\?"username\\?":\\?"([\w.]{2,30})\\?"/) || [])[1] || '';
        const k = e.h.match(/class="Caption"[^>]*>([\s\S]*?)<div class="CaptionComments/); if (k && !o.text) o.text = un(k[1].replace(/<a class="CaptionUsername[\s\S]*?<\/a>/, '').replace(/<br\s*\/?>/g, '\n').replace(/<[^>]+>/g, '')).trim();
      }
    } else {
      if (!a.wall && !/^(facebook|log in|log into|se connecter|connexion|error|content not found)/i.test(title)) {
        const p = title.split(' | ').map((s) => s.trim()).filter((s) => s && !/^facebook$/i.test(s)); // "text | Page"
        o.shop = (p.length > 1 ? p.at(-1) : p[0] || '').replace(/ - .*$/, '').slice(0, 80); o.text = desc;
      } else o.img = '';
      // Facebook cache souvent ses posts aux visiteurs : on lit la page « post intégré » qu'il offre aux autres sites
      if (!o.text || !o.img || !o.shop) await facebookEmbed(a.u, o);
      o.handle ||= own(a.u);
    }
  }
  o.shop = clip(o.shop, 80); o.text = String(o.text).slice(0, 3000); o.title = clip(o.title, 160);

  // What the post says: sizes, colours, kind of product
  const all = [o.title, o.text, o.alt].join('\n');
  const shopSizes: string[] = o.shopSizes || [], shopColors: string[] = o.shopColors || [];
  const sizes = sortSizes(shopSizes.length ? shopSizes : sizesIn(all));
  const fromShop = colorKeys(shopColors.join(' | '));
  const fromText = colorKeys(all);
  const pic = o.img ? await picture(o.img, a.u) : { data: '' };
  let colors = fromShop.length ? fromShop : fromText, colorSource = fromShop.length ? 'shop' : fromText.length ? 'text' : '';
  if (!colors.length) { const pc = photoColor(pic.bytes, pic.ct); if (pc) { colors = [pc]; colorSource = 'photo'; } }
  const otherColors = shopColors.filter((c) => !colorKeys(c).length).slice(0, 8); // names the palette doesn't know (ex. "Bordeaux mat")
  return {
    network, site: network === 'web' ? host.replace(/^www\./, '') : '', shop: o.shop, handle: clip(o.handle, 60), text: o.text, title: o.title,
    brand: clip(o.brand, 60), link: o.link, image: pic.data, price: o.price != null && o.price > 0 && o.price < 1e6 ? Math.round(o.price * 1000) / 1000 : null,
    currency: o.currency || '', phone: o.phone || '', sizes, size_source: shopSizes.length ? 'shop' : sizes.length ? 'text' : '', kind: kindOf(all, sizes),
    colors, color_source: colorSource, other_colors: otherColors, found: !!(o.shop || o.handle || o.title),
  };
};

Deno.serve(async (q) => {
  if (q.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
  try {
    if (q.method !== 'POST') fail(405, 'method');
    const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, { global: { headers: { Authorization: q.headers.get('Authorization') ?? '' } } });
    const { data: allowed, error } = await db.rpc('post_read_allow'); // member or guest session, 30 posts an hour
    if (error) fail(401, 'auth'); if (!allowed) fail(429, 'many');
    const b: any = await q.json().catch(() => ({}));
    return send(await read(String(b?.url ?? '').trim().slice(0, 1000)));
  } catch (e: any) { if (!e.s) console.error(e.name, e.message); return send({ error: e.s ? e.message : 'server' }, e.s || 502); }
});
