// Supabase Edge Function: mk-send-code — envoie le code de vérification du téléphone (nouvelle app LENA).
// Le code est créé et gardé (haché) par la base ; il part par SMS depuis le téléphone Android de Lena
// (application libre « SMS Gateway for Android », mode cloud). Secrets : SMS_GATEWAY_USER, SMS_GATEWAY_PASSWORD.
import { createClient } from 'npm:@supabase/supabase-js@2';

const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
const send = (d: unknown, s = 200) => Response.json(d, { status: s, headers: { ...cors, 'Cache-Control': 'no-store' } });

const intl = (raw: string): string | null => {
  const d = raw.replace(/\D/g, '');
  if (/^[2-9]\d{7}$/.test(d)) return '+216' + d;              // numéro tunisien à 8 chiffres
  if (/^216[2-9]\d{7}$/.test(d)) return '+' + d;
  if (/^00216[2-9]\d{7}$/.test(d)) return '+' + d.slice(2);
  return null;                                                // autres pays : pas encore ouverts
};

Deno.serve(async (q) => {
  if (q.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
  if (q.method !== 'POST') return send({ error: 'method' }, 405);
  try {
    const url = Deno.env.get('SUPABASE_URL')!;
    const auth = q.headers.get('Authorization') ?? '';
    const user = await createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, { global: { headers: { Authorization: auth } } }).auth.getUser();
    const uid = user.data.user?.id;
    if (!uid) return send({ error: 'auth' }, 401);
    const body = await q.json().catch(() => ({}));
    const phone = intl(String(body?.phone ?? ''));
    if (!phone) return send({ error: 'phone' }, 400);
    const gwUser = Deno.env.get('SMS_GATEWAY_USER'), gwPass = Deno.env.get('SMS_GATEWAY_PASSWORD');
    if (!gwUser || !gwPass) return send({ error: 'sms_not_configured' }, 503);
    // Le code est créé par la base (limites : 1 par minute, 5 par heure) avec la clé de service, jamais par l'application
    const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const { data: code, error } = await admin.rpc('mk_phone_code_issue', { p_user: uid, p_phone: phone });
    if (error) return send({ error: 'limit', message: error.message }, 429);
    const lang = String(body?.lang ?? 'fr');
    const text = lang === 'ar' ? `رمز لنا: ${code}. ما تعطيه لحتى حد.` : lang === 'en' ? `LENA code: ${code}. Never share it.` : `Code LENA : ${code}. Ne le partagez avec personne.`;
    const basic = btoa(gwUser + ':' + gwPass);
    const r = await fetch('https://api.sms-gate.app/3rdparty/v1/messages', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: 'Basic ' + basic },
      body: JSON.stringify({ textMessage: { text }, phoneNumbers: [phone] }),
      signal: AbortSignal.timeout(10000),
    });
    if (!r.ok) { console.error('sms gateway', r.status); return send({ error: 'sms_failed' }, 502); }
    return send({ ok: true, to: phone.slice(0, 4) + ' •• ••• ' + phone.slice(-3) });
  } catch (e) {
    console.error('mk-send-code', (e as Error).message);
    return send({ error: 'server' }, 500);
  }
});
