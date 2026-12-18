// Connexion Instagram et TikTok pour la nouvelle app LENA (Supabase n'a pas ces fournisseurs).
// 1) GET ?provider=tiktok|instagram&redirect=<page de l'app>  → page de connexion du réseau
// 2) GET ?code=…&state=…  (retour du réseau) → compte LENA trouvé ou créé → lien de connexion Supabase → retour dans l'app
import { createClient } from 'npm:@supabase/supabase-js@2';

const URL_ = Deno.env.get('SUPABASE_URL')!;
const SERVICE = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const SELF = `${URL_}/functions/v1/mk-oauth`;
const ALLOWED = [/^https:\/\/houmti-d71f3--[a-z0-9-]+\.web\.app(\/|$)/, /^https:\/\/([a-z0-9-]+\.)?lena\.tn(\/|$)/, /^tn\.lena\.lena_market:\/\/login-callback/, /^http:\/\/localhost(:\d+)?(\/|$)/];

const cfg = {
  tiktok: {
    id: () => Deno.env.get('TIKTOK_CLIENT_KEY') ?? '',
    secret: () => Deno.env.get('TIKTOK_CLIENT_SECRET') ?? '',
    authorize: (id: string, state: string) =>
      `https://www.tiktok.com/v2/auth/authorize/?client_key=${id}&scope=user.info.basic&response_type=code&redirect_uri=${encodeURIComponent(SELF)}&state=${state}`,
  },
  instagram: {
    id: () => Deno.env.get('INSTAGRAM_APP_ID') ?? '',
    secret: () => Deno.env.get('INSTAGRAM_APP_SECRET') ?? '',
    authorize: (id: string, state: string) =>
      `https://www.instagram.com/oauth/authorize?client_id=${id}&redirect_uri=${encodeURIComponent(SELF)}&response_type=code&scope=instagram_business_basic&state=${state}`,
  },
} as const;
type P = keyof typeof cfg;

const enc = new TextEncoder();
const b64u = (b: ArrayBuffer | Uint8Array) => btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const key = crypto.subtle.importKey('raw', enc.encode(SERVICE), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
const sign = async (s: string) => b64u(await crypto.subtle.sign('HMAC', await key, enc.encode(s)));

// Les fonctions Supabase n'affichent pas de HTML : on renvoie l'erreur à l'app, qui l'affiche
const page = (msg: string, back?: string) =>
  back && ALLOWED.some((r) => r.test(back))
    ? Response.redirect(`${back}${back.includes('?') ? '&' : '?'}login_error=${encodeURIComponent(msg)}`, 302)
    : new Response(`LENA : ${msg}`, { status: 400, headers: { 'content-type': 'text/plain; charset=utf-8' } });

async function profile(p: P, code: string): Promise<{ id: string; name: string; avatar: string; username?: string }> {
  const c = cfg[p];
  if (p === 'tiktok') {
    const t = await fetch('https://open.tiktokapis.com/v2/oauth/token/', {
      method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ client_key: c.id(), client_secret: c.secret(), code, grant_type: 'authorization_code', redirect_uri: SELF }),
    }).then((r) => r.json());
    if (!t.access_token) throw new Error('token');
    const u = await fetch('https://open.tiktokapis.com/v2/user/info/?fields=open_id,display_name,avatar_url', {
      headers: { Authorization: `Bearer ${t.access_token}` },
    }).then((r) => r.json());
    const d = u?.data?.user ?? {};
    return { id: String(d.open_id ?? t.open_id), name: d.display_name ?? '', avatar: d.avatar_url ?? '' };
  }
  const t = await fetch('https://api.instagram.com/oauth/access_token', {
    method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: c.id(), client_secret: c.secret(), grant_type: 'authorization_code', redirect_uri: SELF, code }),
  }).then((r) => r.json());
  if (!t.access_token) throw new Error('token');
  const u = await fetch(`https://graph.instagram.com/v21.0/me?fields=user_id,username,name,profile_picture_url&access_token=${t.access_token}`).then((r) => r.json());
  return { id: String(u.user_id ?? t.user_id), name: u.name || u.username || '', avatar: u.profile_picture_url ?? '', username: u.username };
}

Deno.serve(async (req) => {
  const q = new URL(req.url).searchParams;
  let lastBack = '';
  try {
    // 1) Départ vers le réseau social
    if (q.get('provider')) {
      const p = q.get('provider') as P;
      const back = q.get('redirect') ?? '';
      if (!(p in cfg)) return page('Réseau inconnu.');
      if (!ALLOWED.some((r) => r.test(back))) return page('Adresse de retour non autorisée.');
      if (!cfg[p].id() || !cfg[p].secret()) return page(`La connexion ${p === 'tiktok' ? 'TikTok' : 'Instagram'} n'est pas encore activée par LENA.`, back);
      const body = b64u(enc.encode(JSON.stringify({ p, r: back, t: Date.now(), n: crypto.randomUUID() })));
      return Response.redirect(cfg[p].authorize(cfg[p].id(), `${body}.${await sign(body)}`), 302);
    }
    // 2) Retour du réseau social
    const [body, mac] = (q.get('state') ?? '').split('.');
    if (!body || mac !== (await sign(body))) return page('Lien expiré. Recommencez la connexion.');
    const st = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(body.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0))));
    lastBack = st.r;
    if (Date.now() - st.t > 10 * 60 * 1000) return page('Lien expiré. Recommencez la connexion.', st.r);
    if (q.get('error') || !q.get('code')) return page('Connexion annulée.', st.r);
    const me = await profile(st.p, q.get('code')!);
    if (!me.id || me.id === 'undefined') throw new Error('profile');

    const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
    const email = `${st.p}_${me.id}`.toLowerCase().replace(/[^a-z0-9_.-]/g, '') + '@social.lena.tn';
    const meta = { first_name: me.name, full_name: me.name, avatar_url: me.avatar, provider_social: st.p, social_id: me.id, username: me.username ?? null };
    const created = await admin.auth.admin.createUser({ email, email_confirm: true, user_metadata: meta });
    if (created.error && !/already|registered|exists/i.test(created.error.message)) throw created.error;
    const link = await admin.auth.admin.generateLink({ type: 'magiclink', email, options: { redirectTo: st.r } });
    if (link.error || !link.data?.properties?.action_link) throw link.error ?? new Error('link');
    return Response.redirect(link.data.properties.action_link, 302);
  } catch (e) {
    console.error('mk-oauth', (e as Error)?.message);
    return page('La connexion n\'a pas abouti. Réessayez ou utilisez votre e-mail.', lastBack);
  }
});
