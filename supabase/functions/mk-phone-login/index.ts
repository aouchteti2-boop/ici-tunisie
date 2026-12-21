// Connexion LENA par numéro de téléphone vérifié + mot de passe.
// Le numéro est traduit côté serveur en e-mail du compte (jamais renvoyé au client) ; seule la session est rendue.
// Anti force brute : 5 échecs / 15 min par numéro (mk.login_attempts).
import { createClient } from 'npm:@supabase/supabase-js@2';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, 'Content-Type': 'application/json' } });
const BAD = 'Numéro ou mot de passe incorrect.';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'POST' }, 405);
  try {
    const { phone, password } = await req.json().catch(() => ({}));
    if (typeof phone !== 'string' || typeof password !== 'string' || password.length < 6 || password.length > 200) return json({ error: BAD }, 400);
    const url = Deno.env.get('SUPABASE_URL')!;
    const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
    const { data: email, error } = await admin.rpc('mk_login_lookup', { p_phone: phone });
    if (error) return json({ error: error.message }, 429);
    if (!email) {
      await admin.rpc('mk_login_attempt', { p_phone: phone, p_ok: false });
      return json({ error: BAD }, 401);
    }
    const anon = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, { auth: { persistSession: false } });
    const { data, error: e2 } = await anon.auth.signInWithPassword({ email, password });
    await admin.rpc('mk_login_attempt', { p_phone: phone, p_ok: !e2 && !!data.session });
    if (e2 || !data.session) return json({ error: BAD }, 401);
    return json({ refresh_token: data.session.refresh_token });
  } catch (_) {
    return json({ error: BAD }, 500);
  }
});
