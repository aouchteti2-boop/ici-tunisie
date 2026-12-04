// Fonction Supabase « konnect » : paiement en ligne tunisien (carte bancaire, e-DINAR, wallet Konnect).
//
// POST  (connecté)   { kind: "order" | "subscription" | "commission", id }  -> { pay_url }
// GET   ?payment_ref=...   appelé par Konnect quand le paiement est fini (webhook) : on revérifie chez Konnect puis on marque payé.
//
// Secrets à mettre dans Supabase (Edge Functions -> Secrets) :
//   KONNECT_API_KEY      clé API (dashboard Konnect -> Intégration)
//   KONNECT_WALLET_ID    identifiant du wallet qui reçoit l'argent
//   KONNECT_ENV          "sandbox" pour tester, "prod" pour le vrai argent
//   SITE_URL             (facultatif) https://houmti-d71f3.web.app
// « Verify JWT » doit être DÉSACTIVÉ pour cette fonction (Konnect appelle sans connexion) : la fonction vérifie elle-même.

const SB_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SB_ANON = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
function serverKey(): string {
  const legacy = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (legacy) return legacy;
  try {
    const all = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    const v = Object.values(all)[0];
    return typeof v === "string" ? v : "";
  } catch { return ""; }
}
const SB_SERVICE = serverKey();
const API_KEY = (Deno.env.get("KONNECT_API_KEY") ?? "").trim();
const WALLET = (Deno.env.get("KONNECT_WALLET_ID") ?? "").trim();
const ENV = (Deno.env.get("KONNECT_ENV") ?? "sandbox").trim().toLowerCase();
const SITE_URL = (Deno.env.get("SITE_URL") ?? "https://houmti-d71f3.web.app").replace(/\/$/, "");
const KONNECT = ENV === "prod" || ENV === "production"
  ? "https://api.konnect.network/api/v2"
  : "https://api.preprod.konnect.network/api/v2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { ...cors, "Content-Type": "application/json" } });

async function rpc(name: string, args: unknown, auth: string | null, key = SB_ANON) {
  const r = await fetch(`${SB_URL}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: { apikey: key, ...(auth ? { Authorization: auth } : {}), "Content-Type": "application/json" },
    body: JSON.stringify(args),
  });
  const data = await r.json().catch(() => null);
  if (!r.ok) throw new Error((data as { message?: string })?.message ?? `Erreur ${r.status}`);
  return data;
}
const service = (name: string, args: unknown) =>
  rpc(name, args, SB_SERVICE.startsWith("eyJ") ? `Bearer ${SB_SERVICE}` : null, SB_SERVICE);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    if (!API_KEY || !WALLET) return json({ error: "Paiement en ligne pas encore configuré." }, 503);

    // ===== Retour de Konnect (webhook) =====
    if (req.method === "GET") {
      const ref = new URL(req.url).searchParams.get("payment_ref") ?? "";
      if (!ref) return json({ error: "payment_ref manquant" }, 400);
      // On ne croit jamais l'appel : on redemande l'état à Konnect
      const r = await fetch(`${KONNECT}/payments/${encodeURIComponent(ref)}`, { headers: { "x-api-key": API_KEY } });
      const d = await r.json().catch(() => ({}));
      if (!r.ok) return json({ error: "Paiement introuvable chez Konnect." }, 404);
      const p = d?.payment ?? d ?? {};
      const status = String(p.status ?? "pending");
      const amount = Number(p.reachedAmount ?? p.amount ?? 0);
      const result = await service("online_payment_confirm", {
        p_ref: ref,
        p_status: status,
        p_amount_millimes: Math.round(amount),
      });
      return json({ ok: true, result });
    }

    // ===== Démarrer un paiement =====
    if (req.method !== "POST") return json({ error: "Méthode non permise." }, 405);
    const auth = req.headers.get("Authorization") ?? "";
    if (!auth.startsWith("Bearer ")) return json({ error: "Connexion requise." }, 401);
    const body = await req.json().catch(() => ({}));
    const kind = body?.kind === "subscription" || body?.kind === "commission" ? String(body.kind) : "order";
    const id = String(body?.id ?? "");
    if (!id) return json({ error: "Paiement inconnu." }, 400);

    // Vérifié avec la connexion de l'utilisateur : c'est bien sa commande / son abonnement
    let prep: Record<string, unknown>;
    try {
      prep = await rpc("online_payment_prepare", { p_kind: kind, p_id: id }, auth);
    } catch (e) {
      return json({ error: (e as Error).message }, 400);
    }

    const back = `${SITE_URL}/?paiement=${kind}`;
    const init = await fetch(`${KONNECT}/payments/init-payment`, {
      method: "POST",
      headers: { "x-api-key": API_KEY, "Content-Type": "application/json" },
      body: JSON.stringify({
        receiverWalletId: WALLET,
        token: "TND",
        amount: Math.round(Number(prep.amount) * 1000), // millimes
        type: "immediate",
        description: String(prep.description ?? "Houmti").slice(0, 250),
        acceptedPaymentMethods: ["wallet", "bank_card", "e-DINAR"],
        lifespan: 30,
        checkoutForm: false,
        addPaymentFeesToAmount: false,
        firstName: prep.first_name || undefined,
        lastName: prep.last_name || undefined,
        phoneNumber: prep.phone || undefined,
        email: prep.email || undefined,
        orderId: String(prep.payment_id),
        webhook: `${SB_URL}/functions/v1/konnect`,
        successUrl: `${back}&ok=1`,
        failUrl: `${back}&ok=0`,
        theme: "dark",
      }),
    });
    const res = await init.json().catch(() => ({}));
    if (!init.ok || !res?.payUrl || !res?.paymentRef) {
      console.error("Konnect init", init.status, JSON.stringify(res));
      return json({ error: "Konnect ne répond pas. Réessayez dans un instant." }, 502);
    }
    await service("online_payment_attach", { p_payment: prep.payment_id, p_ref: res.paymentRef });
    return json({ pay_url: res.payUrl });
  } catch (e) {
    console.error(e);
    return json({ error: "Erreur du paiement en ligne." }, 500);
  }
});
