// Fonction Supabase « storage-cleanup » : efface du Storage les photos que plus rien n'utilise.
// Appelée chaque nuit par la base (houmti_cleanup, migration 063) avec la liste calculée par storage_orphans(),
// et l'en-tête x-push-secret = PUSH_SECRET (même secret que les notifications).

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
const ALLOWED = new Set(["pro-portfolio", "pro-documents", "request-files", "chat-files", "category-images", "orphans-backup-20261201"]);

Deno.serve(async (req) => {
  if (!SECRET || req.headers.get("x-push-secret") !== SECRET) return new Response("forbidden", { status: 403 });
  try {
    const body = await req.json();
    const items: { bucket: string; name: string }[] = Array.isArray(body?.items) ? body.items : [];
    const byBucket = new Map<string, string[]>();
    for (const it of items) {
      if (!ALLOWED.has(it?.bucket) || typeof it?.name !== "string" || !it.name) continue;
      byBucket.set(it.bucket, [...(byBucket.get(it.bucket) ?? []), it.name]);
    }
    let deleted = 0;
    const failed: string[] = [];
    for (const [bucket, names] of byBucket) {
      for (let i = 0; i < names.length; i += 100) {
        const part = names.slice(i, i + 100);
        const r = await fetch(`${SB_URL}/storage/v1/object/${bucket}`, {
          method: "DELETE",
          headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}`, "Content-Type": "application/json" },
          body: JSON.stringify({ prefixes: part }),
        });
        if (r.ok) deleted += part.length;
        else failed.push(`${bucket}: ${r.status} ${(await r.text()).slice(0, 120)}`);
      }
    }
    return new Response(JSON.stringify({ deleted, failed }), { headers: { "Content-Type": "application/json" } });
  } catch (e) {
    return new Response(JSON.stringify({ error: String(e).slice(0, 200) }), { status: 500 });
  }
});
