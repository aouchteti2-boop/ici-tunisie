// Fonction Supabase « delete-account » : l'utilisateur supprime son compte depuis l'application.
// 1) ferme le compte (fonction SQL delete_my_account, avec SA connexion) : plus visible, plus de notifications,
//    mais l'historique (commandes, réservations, factures, avis, paiements) reste pour le tableau de bord admin.
// 2) bloque la connexion du compte Auth avec la clé de service (il n'est pas effacé).
// « Verify JWT » peut rester désactivé : la fonction vérifie elle-même la connexion (auth/v1/user).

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

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const auth = req.headers.get("Authorization") ?? "";
    if (!auth.startsWith("Bearer ")) return json({ error: "Connexion requise." }, 401);

    // Qui appelle ?
    const me = await fetch(`${SB_URL}/auth/v1/user`, { headers: { apikey: SB_ANON, Authorization: auth } });
    if (!me.ok) return json({ error: "Session expirée." }, 401);
    const user = await me.json();
    if (!user?.id) return json({ error: "Session expirée." }, 401);

    // 1) Données : avec la connexion de l'utilisateur (les règles de la base s'appliquent)
    const r = await fetch(`${SB_URL}/rest/v1/rpc/delete_my_account`, {
      method: "POST",
      headers: { apikey: SB_ANON, Authorization: auth, "Content-Type": "application/json" },
      body: "{}",
    });
    if (!r.ok) {
      const e = await r.json().catch(() => ({}));
      return json({ error: e?.message ?? "Suppression impossible." }, 400);
    }

    // 2) Compte Auth : connexion bloquée (environ 100 ans). Le compte et son historique restent.
    const d = await fetch(`${SB_URL}/auth/v1/admin/users/${user.id}`, {
      method: "PUT",
      headers: { apikey: SB_SERVICE, Authorization: `Bearer ${SB_SERVICE}`, "Content-Type": "application/json" },
      body: JSON.stringify({ ban_duration: "876000h" }),
    });
    if (!d.ok) {
      console.error("admin ban", d.status, await d.text());
      return json({ error: "Compte fermé, mais l'accès n'a pas pu être bloqué. Contactez le support." }, 500);
    }
    return json({ ok: true }, 200);
  } catch (e) {
    console.error(e);
    return json({ error: "Erreur serveur." }, 500);
  }
});

function json(body: unknown, status: number) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}
