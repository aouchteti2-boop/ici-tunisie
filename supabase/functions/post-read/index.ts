// Supabase Edge Function: post-read. Opens a shared Instagram, Facebook or TikTok post
// and returns the shop name, account and text. Public pages only, no login, no scraping at scale.
// deno-lint-ignore-file no-explicit-any
import { createClient } from 'npm:@supabase/supabase-js@2';
const OK = /(^|\.)(instagram\.com|facebook\.com|fb\.watch|fb\.me|tiktok\.com)$/; // never open any other host
const UA = 'LenaLinkPreview/1.0';
const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
const send = (d: any, s = 200) => Response.json(d, { status: s, headers: { ...cors, 'Cache-Control': 'no-store' } });
const fail = (s: number, m: string): never => { throw Object.assign(new Error(m), { s }); };
const un = (s: string) => s.replace(/&#x([\da-f]+);/gi, (_, h) => String.fromCodePoint(parseInt(h, 16))).replace(/&#(\d+);/g, (_, d) => String.fromCodePoint(+d)).replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
const meta = (h: string, k: string): string => { for (const t of h.match(/<meta\b[^>]*>/gi) || []) if (new RegExp(`(property|name)=["']${k}["']`, 'i').test(t)) { const m = t.match(/content="([^"]*)"|content='([^']*)'/i); if (m) return un(m[1] ?? m[2]); } return ''; };
const open = async (u: URL): Promise<any> => { // follows redirects on the three networks only
  for (let i = 0; i < 6; i++) {
    if (u.protocol !== 'https:' || u.port || !OK.test(u.hostname)) fail(400, 'host');
    const r = await fetch(u, { redirect: 'manual', headers: { 'User-Agent': UA, 'Accept-Language': 'en' }, signal: AbortSignal.timeout(8000) }), l = r.headers.get('location');
    if (r.status > 299 && r.status < 400 && l) { const n = new URL(l, u); if (/\/(accounts\/)?login/.test(n.pathname)) return { u, s: r.status, h: '', wall: true }; n.protocol = 'https:'; u = n; continue; }
    let h = ''; const d = new TextDecoder(); for await (const c of (r.body || []) as any) { h += d.decode(c, { stream: true }); if (h.length > 1.5e6) break; }
    return { u, s: r.status, h };
  }
  fail(502, 'redirects');
};
const own = (u: URL): string => { // account name inside a full link
  const p = u.pathname.split('/').filter(Boolean), w = /^(p|reels?|stories|share|explore|tv|accounts|direct|watch|groups|photo|marketplace|story|permalink|events|login|videos|people|profile|media|hashtag|embed|unsupportedbrowser|index|l|t)(\.php)?$/;
  const x = /tiktok/.test(u.hostname) ? (p[0]?.[0] === '@' ? p[0].slice(1) : '') : p[0];
  return x && /^[\w.]{2,60}$/.test(x) && !w.test(x) && !/^\d+$/.test(x) ? x : '';
};
// Post picture: fetched here (never by the phone) from the networks' own image servers only, sent back as data
const IMG = /(^|\.)(cdninstagram\.com|fbcdn\.net|tiktokcdn(-[a-z]+)?\.com|tiktokcdn-[a-z]+\.com|ibyteimg\.com|ibytedtos\.com)$/;
const picture = async (raw: string): Promise<string> => {
  try {
    let u = new URL(un(raw));
    for (let i = 0; i < 4; i++) {
      if (u.protocol !== 'https:' || u.port || !IMG.test(u.hostname)) return '';
      const r = await fetch(u, { redirect: 'manual', headers: { 'User-Agent': UA }, signal: AbortSignal.timeout(6000) }), l = r.headers.get('location');
      if (r.status > 299 && r.status < 400 && l) { u = new URL(l, u); continue; }
      const ct = (r.headers.get('content-type') || '').split(';')[0].trim();
      if (!r.ok || !/^image\/(jpeg|png|webp)$/.test(ct)) return '';
      const b = new Uint8Array(await r.arrayBuffer()); if (b.length > 700_000 || b.length < 200) return '';
      let s = ''; for (let k = 0; k < b.length; k += 0x8000) s += String.fromCharCode(...b.subarray(k, k + 0x8000));
      return `data:${ct};base64,${btoa(s)}`;
    }
  } catch { /* no picture */ }
  return '';
};
const read = async (raw: string) => {
  let u: any; try { u = new URL(raw); } catch { fail(400, 'link'); }
  if (u.protocol === 'http:') u.protocol = 'https:';
  const a = await open(u), o: any = { shop: '', handle: own(a.u), text: '', link: a.u.origin + a.u.pathname }; let img = '';
  if (/tiktok/.test(a.u.hostname)) {
    const r = await fetch('https://www.tiktok.com/oembed?url=' + encodeURIComponent(o.link), { headers: { 'User-Agent': UA }, signal: AbortSignal.timeout(8000) }), d = r.ok ? await r.json().catch(() => ({})) : {};
    o.shop = d.author_name || ''; o.text = d.title || ''; img = d.thumbnail_url || ''; o.handle = (d.author_url || '').split('@')[1] || o.handle;
    const j = (k: string) => { const m = a.h.match(new RegExp('"' + k + '":("(?:[^"\\\\]|\\\\.)*")')); try { return m ? JSON.parse(m[1]) : ''; } catch { return ''; } }; // data TikTok puts in its public page
    o.shop ||= j('nickname'); img ||= meta(a.h, 'og:image'); o.text ||= j('desc') || meta(a.h, 'og:description') || meta(a.h, 'description');
  } else {
    img = meta(a.h, 'og:image'); const title = meta(a.h, 'og:title'), desc = meta(a.h, 'og:description') || meta(a.h, 'description'), c = meta(a.h, 'og:url');
    try { if (c) { const cu = new URL(c); if (OK.test(cu.hostname)) o.handle ||= own(cu); } } catch {}
    if (/instagram/.test(a.u.hostname)) {
      const m = title.match(/^(.{1,80}?) (?:on|sur) Instagram\b/), q = desc.match(/ - ([\w.]{2,30}) (?:on|le) /);
      o.shop = m?.[1] || ''; o.handle ||= q?.[1] || ''; o.text = (desc.match(/: ["“]([\s\S]*)["”]\.?\s*$/) || title.match(/Instagram: ["“]([\s\S]*)["”]/) || [])[1] || '';
      const code = a.u.pathname.match(/\/(p|reel|tv)\/([\w-]+)/) || u.pathname.match(/\/(p|reel|tv)\/([\w-]+)/);
      if ((!o.handle || !img) && code) { // the public embed page Instagram offers to other sites
        const e = await open(new URL(`https://www.instagram.com/${code[1]}/${code[2]}/embed/captioned/`));
        img ||= (e.h.match(/class="EmbeddedMediaImage"[^>]*src="([^"]+)"/) || [])[1] || '';
        o.handle ||= (e.h.match(/class="UsernameText"[^>]*>([\w.]{2,30})</) || e.h.match(/\\?"username\\?":\\?"([\w.]{2,30})\\?"/) || [])[1] || '';
        const k = e.h.match(/class="Caption"[^>]*>([\s\S]*?)<div class="CaptionComments/); if (k && !o.text) o.text = un(k[1].replace(/<a class="CaptionUsername[\s\S]*?<\/a>/, '').replace(/<br\s*\/?>/g, '\n').replace(/<[^>]+>/g, '')).trim();
      }
    } else if (!/^(facebook|log in|log into|error|content not found)/i.test(title)) {
      const p = title.split(' | ').map(s => s.trim()).filter(s => s && !/^facebook$/i.test(s)); // "text | Page"
      o.shop = (p.length > 1 ? p.at(-1) : p[0] || '').replace(/ - .*$/, '').slice(0, 80); o.text = desc;
    }
  }
  for (const k of ['shop', 'text']) o[k] = String(o[k]).slice(0, k === 'shop' ? 80 : 3000);
  o.found = !!(o.shop || o.handle); o.image = img ? await picture(img) : ''; return o;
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
