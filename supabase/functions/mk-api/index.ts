// API LENA pour les commerçants : https://<projet>.supabase.co/functions/v1/mk-api/v1/...
// En-tête : Authorization: Bearer lena_xxx (clé créée dans l'app, Plus → API et webhooks).
// Toute la logique et les contrôles sont dans public.mk_api (base de données), appelée avec la clé de service.
const SB_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SB_KEY = (() => {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  if (legacy) return legacy;
  try {
    const v = Object.values(JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') ?? '{}'))[0];
    return typeof v === 'string' ? v : '';
  } catch { return ''; }
})();
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, content-type',
  'Access-Control-Allow-Methods': 'GET, PATCH, OPTIONS',
};
const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, 'Content-Type': 'application/json; charset=utf-8' } });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: CORS });
  if (!['GET', 'PATCH'].includes(req.method)) return json(405, { error: 'method_not_allowed' });
  const auth = req.headers.get('authorization') ?? '';
  const key = auth.toLowerCase().startsWith('bearer ') ? auth.slice(7).trim() : '';
  if (!/^lena_[0-9a-f]{48}$/.test(key)) return json(401, { error: 'invalid_key' });
  const url = new URL(req.url);
  const path = url.pathname.replace(/^.*?\/mk-api/, '') || '/';
  const query = Object.fromEntries(url.searchParams.entries());
  let body: unknown = null;
  if (req.method === 'PATCH') {
    try { body = await req.json(); } catch { return json(400, { error: 'invalid_json' }); }
    if (typeof body !== 'object' || body === null || Array.isArray(body)) return json(400, { error: 'invalid_json' });
  }
  try {
    const r = await fetch(`${SB_URL}/rest/v1/rpc/mk_api`, {
      method: 'POST',
      headers: { apikey: SB_KEY, ...(SB_KEY.startsWith('eyJ') ? { Authorization: `Bearer ${SB_KEY}` } : {}), 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_key: key, p_method: req.method, p_path: path, p_query: query, p_body: body }),
    });
    if (!r.ok) { console.error('mk-api rpc', r.status); return json(500, { error: 'server_error' }); }
    const res = await r.json();
    return json(Number(res?.status) || 500, res?.body ?? { error: 'server_error' });
  } catch (e) {
    console.error('mk-api', String((e as Error)?.message ?? e).slice(0, 200));
    return json(500, { error: 'server_error' });
  }
});
