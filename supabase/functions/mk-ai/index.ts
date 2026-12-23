// LENA IA (gratuit) : propositions de textes pour les commerçants.
// Gemini, offre gratuite SANS facturation (secret GEMINI_API_KEY, aucune carte) ; si la clé manque,
// si la limite gratuite est atteinte ou en cas d'erreur, on utilise des modèles de texte intégrés.
// Seules des données de la boutique et des produits sont envoyées (jamais de données de clients).
// Rien n'est appliqué ici : la proposition attend l'accord du commerçant (mk_ai_decide).
const SB_URL = Deno.env.get('SUPABASE_URL') ?? '';
const ANON = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
const GEMINI_KEY = Deno.env.get('GEMINI_API_KEY') ?? '';
const MODELS = (Deno.env.get('GEMINI_MODEL') ?? 'gemini-flash-lite-latest,gemini-flash-latest').split(',').map((s) => s.trim()).filter(Boolean);
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, 'Content-Type': 'application/json; charset=utf-8' } });

// Appel RPC avec la connexion du commerçant : la base vérifie ses droits
async function rpc(auth: string, fn: string, body: unknown) {
  const r = await fetch(`${SB_URL}/rest/v1/rpc/${fn}`, {
    method: 'POST', headers: { apikey: ANON, Authorization: auth, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  });
  const t = await r.text();
  let j: any = null;
  try { j = t ? JSON.parse(t) : null; } catch { /* rien */ }
  if (!r.ok) throw Object.assign(new Error(j?.message ?? `rpc ${fn} ${r.status}`), { status: r.status });
  return j;
}

type Lang = 'fr' | 'ar';
const clip = (s: unknown, n: number) => String(s ?? '').replace(/\s+/g, ' ').trim().slice(0, n);

function specsText(specs: any[]): string[] {
  return (Array.isArray(specs) ? specs : []).map((s) => {
    if (s && typeof s === 'object') { const k = s.label ?? s.key ?? s.name ?? ''; const v = s.value ?? s.v ?? ''; return clip(k ? `${k} : ${v}` : v, 80); }
    return clip(s, 80);
  }).filter(Boolean).slice(0, 8);
}

// ---------------------------------------------------------------- Modèles intégrés (toujours gratuits)
function templateProduct(ctx: any, lang: Lang) {
  const p = ctx.product ?? {};
  const cat = p.category?.[lang] ?? p.category?.fr ?? '';
  const specs = specsText(p.specs);
  const variants = (Array.isArray(p.variants) ? p.variants : []).map((v: any) => clip(v?.name ?? v?.label ?? v, 30)).filter(Boolean).slice(0, 6);
  if (lang === 'ar') {
    return [
      `${clip(p.name, 120)}${cat ? ` من صنف ${cat}` : ''}، متوفّر عند ${clip(ctx.shop, 80)}.`,
      specs.length ? `المميّزات:\n${specs.map((s) => `• ${s}`).join('\n')}` : '',
      variants.length ? `الاختيارات: ${variants.join('، ')}.` : '',
      p.condition && p.condition !== 'new' ? 'منتوج مستعمل، الحالة مذكورة في الصفحة.' : '',
      'التوصيل لكل تونس والخلاص عند الاستلام. شراء محمي مع LENA.',
    ].filter(Boolean).join('\n\n');
  }
  return [
    `${clip(p.name, 120)}${cat ? ` (${cat})` : ''}, disponible chez ${clip(ctx.shop, 80)}.`,
    specs.length ? `Caractéristiques :\n${specs.map((s) => `• ${s}`).join('\n')}` : '',
    variants.length ? `Choix disponibles : ${variants.join(', ')}.` : '',
    p.condition && p.condition !== 'new' ? 'Produit d\'occasion : son état est précisé sur la fiche.' : '',
    'Livraison partout en Tunisie, paiement à la livraison. Achat protégé par LENA.',
  ].filter(Boolean).join('\n\n');
}
function templateSite(ctx: any, lang: Lang) {
  const cats = (ctx.categories ?? []).slice(0, 3).join(', ');
  const gov = ctx.governorate ? clip(ctx.governorate, 40) : '';
  if (lang === 'ar') {
    return {
      title: clip(ctx.shop, 80),
      subtitle: 'توصيل لكل تونس · الخلاص عند الاستلام',
      announce: 'شراء محمي مع LENA · ترجيع حسب الشروط',
      about: `مرحبا بيك في ${clip(ctx.shop, 80)}${gov ? ` من ${gov}` : ''}. ${cats ? `نقترحولك ${cats}، ` : ''}بأسوام واضحة وخدمة قريبة منك. تطلب في دقيقة وتخلّص كي يوصلك الكولي.`,
    };
  }
  return {
    title: clip(ctx.shop, 80),
    subtitle: 'Livraison partout en Tunisie · paiement à la livraison',
    announce: 'Achat protégé par LENA · retour selon les conditions',
    about: `Bienvenue chez ${clip(ctx.shop, 80)}${gov ? `, à ${gov}` : ''}. ${cats ? `Nous vous proposons ${cats}, ` : 'Nous vous proposons '}des prix clairs et un service proche de vous. Commandez en une minute et payez à la réception du colis.`,
  };
}

// ---------------------------------------------------------------- Gemini (offre gratuite)
async function gemini(prompt: string, schema: unknown): Promise<any | null> {
  if (!GEMINI_KEY) return null;
  for (const model of MODELS) {
    try {
      const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'x-goog-api-key': GEMINI_KEY },
        body: JSON.stringify({
          contents: [{ role: 'user', parts: [{ text: prompt }] }],
          generationConfig: { temperature: 0.7, maxOutputTokens: 900, responseMimeType: 'application/json', responseSchema: schema },
        }),
        signal: AbortSignal.timeout(20000),
      });
      if (r.status === 429) return null; // limite gratuite atteinte : modèles intégrés
      if (!r.ok) { console.error('gemini', model, r.status); continue; }
      const j = await r.json();
      const text = j?.candidates?.[0]?.content?.parts?.map((p: any) => p.text ?? '').join('') ?? '';
      return JSON.parse(text);
    } catch (e) {
      console.error('gemini', model, String((e as Error)?.message ?? e).slice(0, 120));
    }
  }
  return null;
}

const RULES = (lang: Lang) => lang === 'ar'
  ? 'اكتب بالعربية الفصحى البسيطة المفهومة في تونس (تنجم تستعمل كلمات تونسية معروفة). '
  : 'Écris en français simple, adapté à des clients en Tunisie. ';
const SAFE = 'N\'invente aucune caractéristique, garantie, marque, prix ou délai qui ne figure pas dans les données. Pas de promesses médicales ni de superlatifs mensongers. Pas d\'emojis excessifs. ';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: CORS });
  if (req.method !== 'POST') return json(405, { error: 'method_not_allowed' });
  const auth = req.headers.get('authorization') ?? '';
  if (!auth.toLowerCase().startsWith('bearer ')) return json(401, { error: 'not_signed_in' });
  let body: any;
  try { body = await req.json(); } catch { return json(400, { error: 'invalid_json' }); }
  const task = String(body?.task ?? '');
  const ref = body?.ref ? String(body.ref) : null;
  const lang: Lang = body?.lang === 'ar' ? 'ar' : 'fr';
  if (!['product_description', 'site_texts'].includes(task)) return json(400, { error: 'unknown_task' });

  try {
    const ctx = await rpc(auth, 'mk_ai_context', { p_task: task, p_ref: ref });
    let payload: any = null, source = 'modele';
    if (task === 'product_description') {
      const p = ctx.product ?? {};
      const data = { boutique: ctx.shop, produit: p.name, categorie: p.category?.fr ?? null, prix_dt: p.price, ancien_prix_dt: p.old_price,
        caracteristiques: specsText(p.specs), variantes: p.variants, etat: p.condition, description_actuelle: p.description || null };
      const g = await gemini(
        RULES(lang) + SAFE + 'Rédige la description d\'un produit pour une boutique en ligne : 2 à 4 courts paragraphes ou une liste à puces claire, 60 à 160 mots, ' +
          'qui aide le client à décider. Termine par une phrase sur la livraison partout en Tunisie et le paiement à la livraison. Données : ' + JSON.stringify(data),
        { type: 'OBJECT', properties: { description: { type: 'STRING' } }, required: ['description'] },
      );
      if (g?.description && String(g.description).trim().length > 30) { payload = { description: clip(g.description, 2000).replace(/ • /g, '\n• ') }; source = 'gemini'; }
      else payload = { description: templateProduct(ctx, lang) };
    } else {
      const data = { boutique: ctx.shop, gouvernorat: ctx.governorate, categories: ctx.categories, produits: ctx.products, textes_actuels: ctx.site };
      const g = await gemini(
        RULES(lang) + SAFE + 'Propose les textes de la page d\'accueil d\'une boutique en ligne : title (nom ou accroche, 60 caractères max), ' +
          'subtitle (une phrase, 100 caractères max), announce (bandeau court, 80 caractères max), about (présentation chaleureuse, 50 à 90 mots). Données : ' + JSON.stringify(data),
        { type: 'OBJECT', properties: { title: { type: 'STRING' }, subtitle: { type: 'STRING' }, announce: { type: 'STRING' }, about: { type: 'STRING' } }, required: ['title', 'subtitle', 'about'] },
      );
      if (g?.title && g?.about) {
        payload = { title: clip(g.title, 80), subtitle: clip(g.subtitle, 160), announce: clip(g.announce, 120), about: clip(g.about, 800) }; source = 'gemini';
      } else payload = templateSite(ctx, lang);
    }
    const saved = await rpc(auth, 'mk_ai_suggest', { p_task: task, p_ref: ref, p_payload: payload, p_source: source });
    return json(200, { suggestion: saved, source, left: ctx.left });
  } catch (e) {
    const msg = String((e as Error)?.message ?? e).slice(0, 300);
    return json((e as any)?.status === 401 ? 401 : 400, { error: msg });
  }
});
