// LENA — alerte le comité juridique (avocats) quand un litige passe au stade juridique.
// Appelée par la base (mk.legal_alert_send) avec le secret des notifications.
// E-mail : via Resend si RESEND_API_KEY et LEGAL_FROM_EMAIL sont configurés. SMS : passerelle SMS déjà utilisée par LENA.
import { createClient } from 'npm:@supabase/supabase-js@2';

const SECRET = Deno.env.get('PUSH_SECRET') ?? '';

const esc = (s: unknown) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));
const intl = (p: string) => {
  const d = p.replace(/\D/g, '');
  const n8 = d.slice(-8);
  return /^[2-9]\d{7}$/.test(n8) ? '+216' + n8 : null;
};

Deno.serve(async (req) => {
  try {
    if (!SECRET || req.headers.get('x-push-secret') !== SECRET) return new Response('forbidden', { status: 403 });
    const { dispute_id } = await req.json();
    const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
    const { data, error } = await db.rpc('mk_legal_alert_payload', { p_dispute: dispute_id });
    if (error || !data) return new Response('not found', { status: 404 });
    const d = data.dispute, members = data.members as { id: string; name: string; email?: string; phone?: string }[];
    const log = (member: string, channel: string, target: string, status: string, err?: string) =>
      db.rpc('mk_legal_alert_log', { p_dispute: dispute_id, p_member: member, p_channel: channel, p_target: target, p_status: status, p_error: err ?? null });

    const subject = `LENA – Comité juridique : litige ${d.number}`;
    const events = (d.events ?? []).map((e: any) => `<li>${esc(new Date(e.at).toLocaleString('fr-TN'))} · ${esc(e.stage)} · ${esc(e.role)} : ${esc(e.note)}</li>`).join('');
    const html = `<h2>Litige ${esc(d.number)} transmis au comité juridique</h2>
<p><b>Motif :</b> ${esc(d.reason)}<br><b>Détails :</b> ${esc(d.details)}<br><b>Réponse :</b> ${esc(d.response ?? '—')}</p>
<p><b>Montant :</b> ${esc(d.total)} DT · <b>Fautif :</b> ${esc(d.at_fault ?? 'à déterminer')} · <b>Demandé par :</b> ${esc(d.legal_by ?? 'LENA')}</p>
<p><b>Client :</b> ${esc(d.client)} (${esc(d.client_phone)})<br><b>Commerçant :</b> ${esc(d.merchant)} (${esc(d.merchant_phone)})${d.merchant_kind === 'individual' ? ' – particulier' : ''}</p>
<p><b>Note LENA :</b> ${esc(d.legal_note ?? '')}</p><h3>Historique</h3><ul>${events}</ul>
<p>Merci de prendre contact avec l'équipe LENA.</p>`;
    const sms = `LENA – Comité juridique : le litige ${d.number} (${d.reason}, ${d.total} DT) vous est transmis. Détails envoyés par e-mail / contactez LENA.`;

    const resendKey = Deno.env.get('RESEND_API_KEY'), from = Deno.env.get('LEGAL_FROM_EMAIL');
    const gwUser = Deno.env.get('SMS_GATEWAY_USER'), gwPass = Deno.env.get('SMS_GATEWAY_PASSWORD');
    let sent = 0;
    for (const m of members) {
      if (m.email) {
        if (!resendKey || !from) await log(m.id, 'email', m.email, 'not_configured');
        else {
          const r = await fetch('https://api.resend.com/emails', {
            method: 'POST',
            headers: { Authorization: `Bearer ${resendKey}`, 'Content-Type': 'application/json' },
            body: JSON.stringify({ from, to: [m.email], subject, html }),
            signal: AbortSignal.timeout(10000),
          }).catch((e) => ({ ok: false, status: 0, text: async () => String(e) } as any));
          if (r.ok) sent++;
          await log(m.id, 'email', m.email, r.ok ? 'sent' : 'failed', r.ok ? undefined : `${r.status} ${(await r.text()).slice(0, 200)}`);
        }
      }
      const ph = m.phone ? intl(m.phone) : null;
      if (ph) {
        if (!gwUser || !gwPass) await log(m.id, 'sms', ph, 'not_configured');
        else {
          const r = await fetch('https://api.sms-gate.app/3rdparty/v1/messages', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json', Authorization: 'Basic ' + btoa(gwUser + ':' + gwPass) },
            body: JSON.stringify({ textMessage: { text: sms }, phoneNumbers: [ph] }),
            signal: AbortSignal.timeout(10000),
          }).catch((e) => ({ ok: false, status: 0 } as any));
          if (r.ok) sent++;
          await log(m.id, 'sms', ph, r.ok ? 'sent' : 'failed', r.ok ? undefined : `gateway ${r.status}`);
        }
      }
    }
    return new Response(JSON.stringify({ sent }), { headers: { 'Content-Type': 'application/json' } });
  } catch (e) {
    console.error('mk-legal-alert', String((e as Error)?.message ?? e).slice(0, 200));
    return new Response('error', { status: 500 });
  }
});
