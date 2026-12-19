// LENA : SMS reçus par le téléphone passerelle (SMS Gate). Le client envoie « LENA 12345 » ;
// si le numéro qui envoie est celui du compte, le numéro est vérifié.
// - POST ?k=<jeton> : appelé par SMS Gate (webhook « sms:received »). Le jeton est dérivé du mot de passe de la passerelle.
// - POST {action:"register"} avec un compte admin : branche le webhook sur la passerelle.
import { createClient } from 'npm:@supabase/supabase-js@2';

const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, 'Content-Type': 'application/json' } });

async function token(): Promise<string> {
  const pass = Deno.env.get('SMS_GATEWAY_PASSWORD') ?? '';
  const h = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(pass + ':lena-sms-in'));
  return Array.from(new Uint8Array(h)).map((b) => b.toString(16).padStart(2, '0')).join('').slice(0, 40);
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    const url = Deno.env.get('SUPABASE_URL')!;
    const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
    const k = new URL(req.url).searchParams.get('k');
    const body = await req.json().catch(() => ({}));

    if (!k && body?.action === 'register') {
      const jwt = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
      const { data: who } = await admin.auth.getUser(jwt);
      const { data: prof } = await admin.from('profiles').select('role, is_active').eq('id', who?.user?.id ?? '').maybeSingle();
      if (!prof?.is_active || !['admin_main', 'admin_ops'].includes(String(prof.role))) return json({ error: 'Réservé à l\'administration.' }, 403);
      const u = Deno.env.get('SMS_GATEWAY_USER'), p = Deno.env.get('SMS_GATEWAY_PASSWORD');
      if (!u || !p) return json({ error: 'Passerelle SMS non configurée.' }, 503);
      const hook = `${url}/functions/v1/mk-sms-in?k=${await token()}`;
      const r = await fetch('https://api.sms-gate.app/3rdparty/v1/webhooks', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: 'Basic ' + btoa(u + ':' + p) },
        body: JSON.stringify({ id: 'lena-sms-in', url: hook, event: 'sms:received' }),
        signal: AbortSignal.timeout(10000),
      });
      if (!r.ok) return json({ error: `Passerelle : ${r.status} ${(await r.text()).slice(0, 120)}` }, 502);
      return json({ ok: true });
    }

    if (!k || k !== (await token())) return json({ error: 'forbidden' }, 403);
    const pl = body?.payload ?? body ?? {};
    const from = String(pl.phoneNumber ?? pl.sender ?? pl.from ?? '');
    const text = String(pl.message ?? pl.text ?? pl.body ?? '');
    if (!from || !text) return json({ ok: true, ignored: true });
    const { data, error } = await admin.rpc('mk_phone_claim_receive', { p_from: from, p_text: text });
    if (error) throw error;
    return json({ ok: true, verified: data === true });
  } catch (e) {
    console.error('mk-sms-in', String((e as Error)?.message ?? e).slice(0, 200));
    return json({ error: 'server' }, 500);
  }
});
