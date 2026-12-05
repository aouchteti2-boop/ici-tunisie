// Fonction Supabase « apk-upload » : appelée par GitHub Actions après chaque build APK.
// Vérifie le mot secret puis renvoie une adresse d'envoi signée (valable 2 h) vers downloads/<nom>.apk.
// GitHub envoie ensuite le fichier directement au stockage (pas de gros fichier qui passe par la fonction).
// Deux façons d'être autorisé :
//   1. le jeton d'identité GitHub Actions (OIDC) du dépôt aouchteti2-boop/ici-tunisie, branche main : aucun secret à gérer ;
//   2. ou le mot secret APK_UPLOAD_SECRET (Supabase > Edge Functions > Secrets, le même que dans GitHub).
// « Verify JWT » désactivé : la fonction vérifie elle-même l'appelant.
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5.9.6";

const SB_URL = Deno.env.get("SUPABASE_URL") ?? "";
function serverKey(): string {
  const legacy = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (legacy) return legacy;
  try {
    const all = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    const v = Object.values(all)[0];
    return typeof v === "string" ? v : "";
  } catch { return ""; }
}
const KEY = serverKey();
const SECRET = (Deno.env.get("APK_UPLOAD_SECRET") ?? "").trim();
const REPO = "aouchteti2-boop/ici-tunisie";
const GH_JWKS = createRemoteJWKSet(new URL("https://token.actions.githubusercontent.com/.well-known/jwks"));

async function githubOk(req: Request): Promise<boolean> {
  const auth = req.headers.get("authorization") ?? "";
  if (!auth.toLowerCase().startsWith("bearer ")) return false;
  try {
    const { payload } = await jwtVerify(auth.slice(7).trim(), GH_JWKS, {
      issuer: "https://token.actions.githubusercontent.com",
      audience: "lena-apk-upload",
    });
    return payload.repository === REPO && payload.ref === "refs/heads/main";
  } catch {
    return false;
  }
}

function same(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 });
  const bySecret = SECRET !== "" && same((req.headers.get("x-upload-secret") ?? "").trim(), SECRET);
  if (!bySecret && !(await githubOk(req))) return new Response("forbidden", { status: 403 });
  const body = await req.json().catch(() => ({}));
  const name = String(body?.name ?? "lena.apk");
  if (!/^[a-z0-9-]{1,40}\.apk$/.test(name)) return new Response("bad name", { status: 400 });
  const r = await fetch(`${SB_URL}/storage/v1/object/upload/sign/downloads/${name}`, {
    method: "POST",
    headers: { apikey: KEY, ...(KEY.startsWith("eyJ") ? { Authorization: `Bearer ${KEY}` } : {}), "x-upsert": "true", "Content-Type": "application/json" },
    body: JSON.stringify({ expiresIn: 7200 }),
  });
  const j = await r.json().catch(() => ({}));
  if (!r.ok || !j?.url) return new Response(`storage ${r.status}: ${JSON.stringify(j).slice(0, 200)}`, { status: 502 });
  return new Response(JSON.stringify({ upload_url: `${SB_URL}/storage/v1${j.url}`, public_url: `${SB_URL}/storage/v1/object/public/downloads/${name}` }), {
    headers: { "Content-Type": "application/json" },
  });
});
