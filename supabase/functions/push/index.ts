// Fonction Supabase « push » : envoie une notification Firebase (FCM) au téléphone de l'utilisateur.
// Appelée par la base de données à chaque nouvelle notification (voir 019_push.sql).
// Secrets à définir dans Supabase > Edge Functions > Secrets :
//   FCM_SERVICE_ACCOUNT : le contenu complet du fichier JSON « clé privée » du compte de service Firebase
//   PUSH_SECRET         : le même mot secret que dans la table push_config
// SUPABASE_URL et SUPABASE_SERVICE_ROLE_KEY sont fournis automatiquement par Supabase.

const SB_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SB_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const SECRET = Deno.env.get("PUSH_SECRET") ?? "";

type Lang = "fr" | "ar";
const TEXTS: Record<string, [string, string]> = {
  message: ["Nouveau message", "رسالة جديدة"],
  request_received: ["Nouvelle demande reçue", "طلب جديد"],
  offer_received: ["Vous avez reçu un devis", "وصلك عرض سعر"],
  offer_accepted: ["Votre devis a été accepté", "تم قبول عرضك"],
  offer_declined: ["Votre devis n'a pas été retenu", "لم يتم اختيار عرضك"],
  request_cancelled: ["Une demande a été annulée", "تم إلغاء طلب"],
  booking_created: ["Nouvelle réservation", "حجز جديد"],
  booking_status: ["Votre réservation a changé", "تغيّرت حالة حجزك"],
  subscription_activated: ["Votre abonnement est activé", "تم تفعيل اشتراكك"],
  subscription_expiring: ["Votre abonnement expire bientôt", "اشتراكك سينتهي قريبا"],
  subscription_expired: ["Votre abonnement a expiré", "انتهى اشتراكك"],
  review_received: ["Vous avez reçu un nouvel avis", "وصلك تقييم جديد"],
  dispute_resolved: ["Un litige a été résolu", "تم حل نزاع"],
  pro_approved: ["Votre dossier est approuvé 🎉", "تمت المصادقة على ملفك 🎉"],
  pro_correction_requested: ["Votre dossier doit être corrigé", "ملفك يحتاج إلى تصحيح"],
  pro_rejected: ["Votre dossier n'a pas été accepté", "لم يتم قبول ملفك"],
  pro_suspended: ["Votre compte professionnel est suspendu", "تم إيقاف حسابك المهني"],
  cbooking_new: ["Nouvelle réservation dans votre commerce 📅", "حجز جديد في محلك 📅"],
  cbooking_status: ["Votre réservation a été mise à jour", "تم تحديث حجزك"],
};

function textFor(kind: string, lang: Lang): string {
  const t = TEXTS[kind];
  if (!t) return lang === "ar" ? "إشعار جديد" : "Nouvelle notification";
  return lang === "ar" ? t[1] : t[0];
}

async function rest(path: string, init: RequestInit = {}): Promise<any> {
  const r = await fetch(`${SB_URL}/rest/v1/${path}`, {
    ...init,
    headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}`, "Content-Type": "application/json", ...(init.headers ?? {}) },
  });
  if (!r.ok) throw new Error(`REST ${r.status}: ${await r.text()}`);
  const txt = await r.text();
  return txt ? JSON.parse(txt) : null;
}

// ---- Jeton d'accès Google (OAuth2, compte de service) ----
function b64url(data: ArrayBuffer | Uint8Array | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export async function makeJwt(sa: { client_email: string; private_key: string }, now = Math.floor(Date.now() / 1000)): Promise<string> {
  const header = { alg: "RS256", typ: "JWT" };
  const claims = {
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };
  const unsigned = `${b64url(JSON.stringify(header))}.${b64url(JSON.stringify(claims))}`;
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  return `${unsigned}.${b64url(sig)}`;
}

let cached: { token: string; until: number } | null = null;
async function accessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  if (cached && cached.until > Date.now() + 60_000) return cached.token;
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: await makeJwt(sa) }),
  });
  const j = await r.json();
  if (!r.ok || !j.access_token) throw new Error(`OAuth: ${JSON.stringify(j)}`);
  cached = { token: j.access_token, until: Date.now() + (j.expires_in ?? 3600) * 1000 };
  return j.access_token;
}

Deno.serve(async (req) => {
  try {
    if (!SECRET || req.headers.get("x-push-secret") !== SECRET) return new Response("forbidden", { status: 403 });
    const sa = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT") ?? "{}");
    if (!sa.client_email || !sa.private_key || !sa.project_id) return new Response("FCM_SERVICE_ACCOUNT manquant", { status: 500 });

    const { notification_id } = await req.json();
    if (typeof notification_id !== "string" || !/^[0-9a-f-]{36}$/.test(notification_id)) return new Response("bad request", { status: 400 });

    const rows = await rest(`notifications?id=eq.${notification_id}&select=id,user_id,kind,data`);
    const n = rows?.[0];
    if (!n) return new Response("no notification", { status: 200 });
    const prof = (await rest(`profiles?id=eq.${n.user_id}&select=language`))?.[0];
    const lang: Lang = prof?.language === "ar" ? "ar" : "fr";
    const tokens: { token: string }[] = (await rest(`device_tokens?user_id=eq.${n.user_id}&select=token`)) ?? [];
    if (!tokens.length) return new Response("no device", { status: 200 });

    const at = await accessToken(sa);
    const body = textFor(n.kind, lang);
    let sent = 0;
    for (const { token } of tokens) {
      const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: "POST",
        headers: { Authorization: `Bearer ${at}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token,
            notification: { title: lang === "ar" ? "حومتي" : "Houmti", body },
            data: { id: String(n.id), kind: String(n.kind), data: JSON.stringify(n.data ?? {}) },
            android: {
              priority: "HIGH",
              notification: { sound: "default", default_vibrate_timings: true, color: "#E3141B", notification_priority: "PRIORITY_HIGH" },
            },
            apns: { payload: { aps: { sound: "default" } } },
          },
        }),
      });
      if (r.ok) {
        sent++;
      } else {
        const err = await r.text();
        // Téléphone désinstallé ou jeton expiré : on l'oublie
        if (r.status === 404 || /UNREGISTERED|INVALID_ARGUMENT/.test(err)) {
          await rest(`device_tokens?token=eq.${encodeURIComponent(token)}`, { method: "DELETE" }).catch(() => null);
        } else {
          console.error("FCM", r.status, err);
        }
      }
    }
    return new Response(JSON.stringify({ sent }), { headers: { "Content-Type": "application/json" } });
  } catch (e) {
    console.error(e);
    return new Response("error", { status: 500 });
  }
});
