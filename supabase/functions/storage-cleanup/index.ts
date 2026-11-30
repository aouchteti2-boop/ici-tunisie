// Fonction Supabase « storage-cleanup » (temporaire, nettoyage du 2026-12-01).
// Déplace les photos orphelines (listées dans backup_20261201.storage_orphans) vers le bucket privé
// « orphans-backup-20261201 » : rien n'est effacé, on peut tout remettre.
// Appelée uniquement par la base (net.http_post) avec l'en-tête x-push-secret = PUSH_SECRET.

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
const SB_KEY = serverKey();
const SECRET = Deno.env.get("PUSH_SECRET") ?? "";
const BACKUP = "orphans-backup-20261201";
const ALLOWED = new Set(["pro-portfolio", "pro-documents", "request-files", "chat-files", "category-images"]);

Deno.serve(async (req) => {
  if (!SECRET || req.headers.get("x-push-secret") !== SECRET) return new Response("forbidden", { status: 403 });
  try {
    const body = await req.json();
    const items: { bucket: string; name: string }[] = Array.isArray(body?.items) ? body.items : [];
    const moved: string[] = [];
    const failed: { key: string; status: number; msg: string }[] = [];
    for (const it of items) {
      if (!ALLOWED.has(it.bucket) || typeof it.name !== "string" || !it.name) continue;
      const r = await fetch(`${SB_URL}/storage/v1/object/move`, {
        method: "POST",
        headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          bucketId: it.bucket,
          sourceKey: it.name,
          destinationBucket: BACKUP,
          destinationKey: `${it.bucket}/${it.name}`,
        }),
      });
      const key = `${it.bucket}/${it.name}`;
      if (r.ok) moved.push(key);
      else failed.push({ key, status: r.status, msg: (await r.text()).slice(0, 160) });
    }
    return new Response(JSON.stringify({ moved, failed }), { headers: { "Content-Type": "application/json" } });
  } catch (e) {
    return new Response(JSON.stringify({ error: String(e).slice(0, 200) }), { status: 500 });
  }
});
