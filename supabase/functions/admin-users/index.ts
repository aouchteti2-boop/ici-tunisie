// Fonction Supabase « admin-users » : le super admin change le mot de passe ou l'e-mail d'un compte.
// Sécurité : l'appelant doit être connecté comme admin_main AVEC sa double vérification (aal2) ;
// on le vérifie en appelant admin_role() avec SA connexion. La clé de service ne sert qu'à modifier le compte Auth.
// Aucun mot de passe n'est jamais lu ni enregistré : on le transmet à Supabase Auth, qui le chiffre.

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
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { ...cors, "Content-Type": "application/json" } });

function svcHeaders(): Record<string, string> {
  return {
    apikey: SB_SERVICE,
    ...(SB_SERVICE.startsWith("eyJ") ? { Authorization: `Bearer ${SB_SERVICE}` } : {}),
    "Content-Type": "application/json",
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const auth = req.headers.get("Authorization") ?? "";
    if (!auth.startsWith("Bearer ")) return json({ error: "Connexion requise." }, 401);

    // 1) Qui appelle ? admin_role() renvoie le rôle seulement si le compte est admin, actif, et en double vérification
    const who = await fetch(`${SB_URL}/rest/v1/rpc/admin_role`, {
      method: "POST",
      headers: { apikey: SB_ANON, Authorization: auth, "Content-Type": "application/json" },
      body: "{}",
    });
    const role = who.ok ? await who.json() : null;
    if (role !== "admin_main") return json({ error: "Réservé au super admin (avec double vérification)." }, 403);
    const me = await fetch(`${SB_URL}/auth/v1/user`, { headers: { apikey: SB_ANON, Authorization: auth } });
    const adminId = me.ok ? (await me.json()).id : null;

    // 2) Que faire ?
    const { action, user_id, value } = await req.json();
    if (typeof user_id !== "string" || !/^[0-9a-f-]{36}$/.test(user_id)) return json({ error: "Compte invalide." }, 400);
    if (user_id === adminId) return json({ error: "Modifiez votre propre compte depuis votre profil." }, 400);
    let body: Record<string, unknown>;
    if (action === "set_password") {
      if (typeof value !== "string" || value.length < 8 || value.length > 72) {
        return json({ error: "Le mot de passe doit faire entre 8 et 72 caractères." }, 400);
      }
      body = { password: value };
    } else if (action === "set_email") {
      const email = String(value ?? "").trim().toLowerCase();
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 200) return json({ error: "E-mail invalide." }, 400);
      body = { email, email_confirm: true };
    } else {
      return json({ error: "Action inconnue." }, 400);
    }

    const r = await fetch(`${SB_URL}/auth/v1/admin/users/${user_id}`, { method: "PUT", headers: svcHeaders(), body: JSON.stringify(body) });
    if (!r.ok) {
      const t = await r.text();
      const msg = /already|exists|registered/i.test(t) ? "Cet e-mail est déjà utilisé par un autre compte." : "La modification a échoué.";
      return json({ error: msg }, 400);
    }

    // 3) Journal (sans jamais écrire le mot de passe)
    await fetch(`${SB_URL}/rest/v1/admin_audit_log`, {
      method: "POST",
      headers: { ...svcHeaders(), Prefer: "return=minimal" },
      body: JSON.stringify({
        admin_id: adminId, action: action === "set_password" ? "user_password" : "user_email",
        target_type: "user", target_id: user_id, details: action === "set_email" ? { email: body.email } : {},
      }),
    }).catch(() => null);
    return json({ ok: true });
  } catch (_e) {
    return json({ error: "Erreur serveur." }, 500);
  }
});
