// Notifications téléphone de la nouvelle app LENA (kinds mk_…). Appelée par la base (trigger mk_push_trg).
// Réutilise les secrets de Lena : FCM_SERVICE_ACCOUNT et PUSH_SECRET.
const SB_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SB_KEY = (() => {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  if (legacy) return legacy;
  try {
    const v = Object.values(JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') ?? '{}'))[0];
    return typeof v === 'string' ? v : '';
  } catch { return ''; }
})();
const SECRET = Deno.env.get('PUSH_SECRET') ?? '';
const SITE = Deno.env.get('MARKET_SITE_URL') ?? 'https://houmti-d71f3--market-dwb4h8g2.web.app';

type L = 'fr' | 'ar' | 'en';
const T: Record<string, [string, string, string]> = {
  order_new: ['🦉 Pipo : nouvelle commande {number} ! Acceptez-la vite 🎉', '🦉 Pipo: كوموند جديدة {number}! اقبلها بالخف 🎉', '🦉 Pipo: new order {number}! Accept it fast 🎉'],
  order_status: ['Commande {number} mise à jour', 'الطلب {number} تبدّل', 'Order {number} updated'],
  parcel_new: ['Nouveau colis {number} à affecter', 'كولي جديد {number}', 'New parcel {number}'],
  task_new: ['Nouveau colis pour vous : {number}', 'كولي جديد ليك: {number}', 'New parcel for you: {number}'],
  message: ['{preview}', '{preview}', '{preview}'],
  flash_new: ['⚡ {store} : {name} à {price} DT', '⚡ {store}: {name} بـ {price} د', '⚡ {store}: {name} for {price} TND'],
  back_in_stock: ['De retour en stock : {name}', 'رجع متوفّر: {name}', 'Back in stock: {name}'],
  new_product: ['Nouveau chez {store} : {name}', 'جديد عند {store}: {name}', 'New at {store}: {name}'],
  dispute_new: ['Litige ouvert ({number})', 'تحلّ نزاع ({number})', 'Dispute opened ({number})'],
  dispute_reply: ['Nouvelle réponse au litige', 'جواب جديد في النزاع', 'New dispute reply'],
  dispute_decided: ['Décision sur votre litige', 'قرار في النزاع', 'Dispute decided'],
  review_new: ['🦉 Pipo : un client vous a laissé {rating}★', '🦉 Pipo: حريف عطاك {rating}★', '🦉 Pipo: a client left you {rating}★'],
  pipo_streak: ['🦉 Pipo vous attend : {days} jours de suite, ne cassez pas la série 🔥', '🦉 Pipo يستنّى فيك: {days} أيام ورا بعضهم، ما تقصّش السلسلة 🔥', '🦉 Pipo is waiting: {days} days in a row, keep your streak 🔥'],
  merchant_review: ['Votre boutique a été étudiée', 'حانوتك تدرس', 'Your store was reviewed'],
  company_review: ['Votre société a été étudiée', 'شركتك تدرست', 'Your company was reviewed'],
  driver_added: ['Vous êtes livreur chez {company}', 'ولّيت ليفرور عند {company}', 'You are a driver at {company}'],
  settlement_new: ['Versement de {amount} DT enregistré', 'دفعة {amount} د تسجّلت', '{amount} TND payment recorded'],
  appeal_decided: ['Réponse à votre recours', 'جواب على الطعن', 'Appeal answered'],
  product_request: ['🛍️ Nouvelle commande depuis un post : {title}', '🛍️ طلب جديد من بوست: {title}', '🛍️ New order from a post: {title}'],
  request_found: ['Bonne nouvelle : « {title} » est sur LENA', 'خبر باهي: « {title} » موجود في لنا', 'Good news: "{title}" is on LENA'],
  request_confirmed: ['✅ « {title} » confirmé · {total} DT à la livraison', '✅ « {title} » تأكّد · {total} د عند التوصيل', '✅ "{title}" confirmed · {total} TND on delivery'],
  request_on_the_way: ['🛵 « {title} » est en route', '🛵 « {title} » في الطريق', '🛵 "{title}" is on the way'],
  request_new: ['🛍️ Un client veut acheter « {title} » vu sur votre page · répondez sous {hours} h', '🛍️ حريف يحب يشري « {title} » من صفحتك · جاوب في {hours} ساعة', '🛍️ A client wants "{title}" from your page · answer within {hours} h'],
  request_quote: ['💬 Nouveau prix pour « {title} » : {total} DT · à accepter', '💬 سوم جديد لـ « {title} »: {total} د · لازم تقبلو', '💬 New price for "{title}": {total} TND · to accept'],
  request_ordered: ['✅ « {title} » est devenu la commande {number}', '✅ « {title} » ولّى الطلبية {number}', '✅ "{title}" became order {number}'],
  request_expired: ['⌛ « {title} » : pas de réponse à temps, demande fermée', '⌛ « {title} »: ما فماش جواب في الوقت، الطلب تسكّر', '⌛ "{title}": no answer in time, request closed'],
  request_declined: ['« {title} » : le client n\'a pas accepté votre prix', '« {title} »: الحريف ما قبلش السوم', '"{title}": the client declined your price'],
  request_delivered: ['« {title} » livré. Merci !', '« {title} » توصل. يعيشك!', '"{title}" delivered. Thank you!'],
  request_closed: ['« {title} » : LENA n\'a pas pu confirmer', '« {title} »: لنا ما نجمتش تأكّد', '"{title}": LENA couldn\'t confirm'],
  request_cancelled: ['Une commande depuis un post a été annulée', 'طلب من بوست تلغى', 'An order from a post was cancelled'],
  daily_summary: ['Aujourd\'hui : {new} nouvelles commandes, {waiting} en attente, {returns} retours', 'اليوم: {new} طلبات جدد، {waiting} يستناو، {returns} رجوع', 'Today: {new} new orders, {waiting} waiting, {returns} returns'],
  cash_confirmed: ['🧾 Reçu N° {receipt_no} : votre société a reçu {amount} DT', '🧾 وصل {receipt_no}: الشركة قبضت منك {amount} د', '🧾 Receipt {receipt_no}: your company received {amount} TND'],
  announcement: ['📣 {title} : {body}', '📣 {title}: {body}', '📣 {title}: {body}'],
  product_hidden: ['Produit masqué par LENA : {name}', 'منتوج تخبّى من لنا: {name}', 'Product hidden by LENA: {name}'],
  product_restored: ['Produit réaffiché : {name}', 'المنتوج رجع: {name}', 'Product restored: {name}'],
  referral_reward: ['🎁 Votre bon de {value} DT est prêt', '🎁 البون متاعك {value} د حاضر', '🎁 Your {value} TND voucher is ready'],
  price_drop: ['📉 Baisse de prix : {name} à {price} DT', '📉 السوم نقص: {name} بـ {price} د', '📉 Price drop: {name} now {price} TND'],
  commission_paid: ['Paiement de commission reçu : {amount} DT', 'خلاص العمولة وصل: {amount} د', 'Commission payment received: {amount} TND'],
  auto_paused: ['⚠️ Boutique mise en pause : {name} ({pct}% de refus)', '⚠️ حانوت توقف: {name} ({pct}% رفض)', '⚠️ Shop paused: {name} ({pct}% refusals)'],
  support_new: ['💬 Nouveau message d\'aide : {preview}', '💬 ميساج مساعدة جديد: {preview}', '💬 New help message: {preview}'],
  support_reply: ['💬 LENA vous a répondu : {preview}', '💬 LENA جاوبتك: {preview}', '💬 LENA replied: {preview}'],
  staff_added: ['Vous faites maintenant partie de l\'équipe LENA', 'ولّيت في فريق LENA', 'You are now on the LENA team'],
  phone_verified: ['🦉 Pipo : votre numéro est vérifié ✅', '🦉 Pipo: النومرو متاعك تأكّد ✅', '🦉 Pipo: your number is verified ✅'],
  health_alert: ['⚠️ Alerte LENA : {text}', '⚠️ تنبيه LENA: {text}', '⚠️ LENA alert: {text}'],
  dispute_step: ['⚖️ Litige {number} : nouvelle étape. Ouvrez la commande pour voir.', '⚖️ النزاع {number}: مرحلة جديدة. حلّ الطلب باش تشوف.', '⚖️ Dispute {number}: new step. Open the order to see.'],
  rescue_offer: ['🔥 Le commerçant vous fait une offre : votre commande {number} à {new} DT au lieu de {old} DT. Répondez vite !', '🔥 التاجر عملك عرض: الطلب {number} بـ {new} د عوض {old} د. جاوب بالزربة!', '🔥 The merchant has an offer: order {number} for {new} DT instead of {old} DT. Answer quickly!'],
  rescue_offer_driver: ['⏳ Offre envoyée au client pour {number} ({new} DT). Attendez sa réponse avant de repartir.', '⏳ عرض تبعث للحريف على {number} ({new} د). استنّى جوابو قبل ما ترجع.', '⏳ Offer sent to the client for {number} ({new} DT). Wait for the answer before leaving.'],
  rescue_accepted: ['✅ Offre acceptée : livrez {number} et encaissez {new} DT.', '✅ العرض تقبل: وصّل {number} وخلّص {new} د.', '✅ Offer accepted: deliver {number} and collect {new} DT.'],
  rescue_declined: ['Le client a refusé l\'offre pour {number}.', 'الحريف رفض العرض على {number}.', 'The client declined the offer for {number}.'],
  invite_joined: ['🎉 {shop} a rejoint LENA pour « {title} » : la boutique va confirmer votre achat.', '🎉 {shop} دخل لـ LENA على « {title} »: الحانوت باش يأكّد الشراء متاعك.', '🎉 {shop} joined LENA for "{title}": the shop will confirm your purchase.'],
  upgrade_decided: ['Votre demande pour devenir commerçant a été étudiée par LENA.', 'LENA درست طلبك باش تولّي تاجر.', 'LENA reviewed your request to become a merchant.'],
  charge_new: ['Nouveau frais LENA : {amount} DT (litige {number})', 'مصروف جديد من LENA: {amount} د (نزاع {number})', 'New LENA fee: {amount} DT (dispute {number})'],
  merchant_blocked: ['⛔ Votre boutique est bloquée par LENA. Montant à payer : {due} DT', '⛔ الحانوت متاعك توقّف من LENA. لازم تخلّص: {due} د', '⛔ Your shop is blocked by LENA. Amount due: {due} DT'],
  merchant_unblocked: ['✅ Frais payés : votre boutique est de nouveau active', '✅ المصاريف تخلّصت: الحانوت رجع يخدم', '✅ Fees paid: your shop is active again'],
  refund_due: ['💸 Colis {number} revenu : remboursez {amount} DT avant le {due}', '💸 الكولي {number} رجع: رجّع {amount} د قبل {due}', '💸 Parcel {number} returned: refund {amount} DT before {due}'],
  refund_due_client: ['↩️ Retour {number} reçu : le commerçant doit vous rembourser {amount} DT avant le {due}', '↩️ الرجوع {number} وصل: التاجر لازم يرجّعلك {amount} د قبل {due}', '↩️ Return {number} received: the merchant must refund {amount} DT before {due}'],
  refund_done: ['✅ Remboursement de {amount} DT fait pour {number}', '✅ ترجّعولك {amount} د على {number}', '✅ Refund of {amount} DT done for {number}'],
  refund_late: ['⚠️ Remboursement en retard : {number} ({amount} DT)', '⚠️ ترجيع الفلوس متأخر: {number} ({amount} د)', '⚠️ Late refund: {number} ({amount} DT)'],
  parcel_released: ['📦 Colis {number} retiré : aucun livreur affecté depuis {hours} h', '📦 الكولي {number} تنحّى: حتى ليفرور ما تعيّن من {hours} ساعات', '📦 Parcel {number} withdrawn: no driver assigned for {hours} h'],
  parcel_released_merchant: ['🔁 {company} n\'a pas pris en charge {number} : colis reproposé aux autres sociétés', '🔁 {company} ما هزّتش {number}: الكولي تعرض على شركات أخرى', '🔁 {company} did not handle {number}: offered to other companies'],
  sheet_incomplete: ['📝 {count} produit(s) avec une fiche incomplète : complétez-les', '📝 {count} منتوج فيشتو ناقصة: كمّلهم', '📝 {count} product(s) with an incomplete sheet: complete them'],
  company_lena_warning: ['⏳ Part LENA à verser : {due} DT. Versez sous {days} jours pour continuer à recevoir des colis.', '⏳ حق LENA: {due} د. حوّلهم في {days} أيام باش تبقى تجيك الطرود.', '⏳ LENA share due: {due} DT. Pay within {days} days to keep receiving parcels.'],
  company_lena_blocked: ['⛔ Société suspendue : {due} DT de part LENA non versés', '⛔ الشركة توقفت: {due} د حق LENA ما تحوّلوش', '⛔ Company suspended: {due} DT LENA share unpaid'],
  company_lena_unblocked: ['✅ {name} reçoit de nouveau des colis', '✅ {name} رجعت تجيها الطرود', '✅ {name} receives parcels again'],
  team_added: ['👥 Vous rejoignez l\'équipe de {shop} ({role_label})', '👥 ولّيت في فريق {shop} ({role_label})', '👥 You joined the {shop} team ({role_label})'],
  team_removed: ['Vous ne faites plus partie de l\'équipe de {shop}', 'ما عادش في فريق {shop}', 'You are no longer on the {shop} team'],
  rule_alert: ['⚙️ {message}', '⚙️ {message}', '⚙️ {message}'],
  company_lena_declared: ['💰 {name} dit avoir versé {amount} DT de part LENA : à confirmer', '💰 {name} تقول حوّلت {amount} د حق LENA: أكّد', '💰 {name} says it paid {amount} DT LENA share: to confirm'],
  company_lena_confirmed: ['✅ Versement de {amount} DT confirmé par LENA', '✅ LENA أكّدت التحويل متاع {amount} د', '✅ LENA confirmed your {amount} DT payment'],
  company_lena_rejected: ['❌ Versement de {amount} DT non reçu par LENA', '❌ LENA ما لقاتش التحويل متاع {amount} د', '❌ LENA did not receive your {amount} DT payment'],
  charge_declared: ['💰 {name} dit avoir payé {amount} DT ({method}) : à confirmer', '💰 {name} يقول خلّص {amount} د ({method}): أكّد', '💰 {name} says they paid {amount} DT ({method}): to confirm'],
  debt_warning: ['⚠️ Frais LENA impayés ({due} DT) : la boutique sera bloquée dans {days} jours', '⚠️ مصاريف LENA ما تخلّصتش ({due} د): الحانوت يتوقّف بعد {days} أيام', '⚠️ Unpaid LENA fees ({due} DT): the shop will be blocked in {days} days'],
  parcel_offer: ['📦 Nouveau colis disponible : {merchant} → {city}, {governorate}. Le premier qui accepte le prend.', '📦 كولي جديد متوفّر: {merchant} ← {city}، {governorate}. اللي يقبل الأول ياخذو.', '📦 New parcel available: {merchant} → {city}, {governorate}. First to accept takes it.'],
  parcel_taken: ['🚚 {company} a pris le colis {number}', '🚚 {company} هزّت الكولي {number}', '🚚 {company} took parcel {number}'],
  offer_declined_all: ['⚠️ Commande {number} ({governorate}) : aucune société ne l\'a prise. Choisissez une société.', '⚠️ الطلب {number} ({governorate}): حتى شركة ما خذاتو. اختار شركة.', '⚠️ Order {number} ({governorate}): no company took it. Choose a company.'],
  refusal_warning: ['⚠️ Attention : encore un colis refusé et vos commandes seront suspendues.', '⚠️ رد بالك: كولي آخر مرفوض والطلبات متاعك تتوقف.', '⚠️ Careful: one more refused parcel and your ordering will be paused.'],
  refusal_blocked: ['⛔ Commandes suspendues après {n} colis refusés. Vous pouvez faire un recours dans Profil.', '⛔ الطلبات توقفت بعد {n} كوليات مرفوضة. تنجم تعمل طعن من الحساب.', '⛔ Ordering paused after {n} refused parcels. You can appeal from Profile.'],
  no_coverage: ['⚠️ Commande {number} à {governorate} : aucune société n\'y livre', '⚠️ الطلب {number} في {governorate}: حتى شركة ما توصّل غادي', '⚠️ Order {number} in {governorate}: no company delivers there'],
  shop_question: ['💬 Question de {name} : {preview}', '💬 سؤال من {name}: {preview}', '💬 Question from {name}: {preview}'],
  shop_handoff: ['💬 LENA IA vous passe une question : à vous de répondre', '💬 LENA IA تعدّيلك سؤال: جاوب إنت', '💬 LENA IA passed you a question'],
  shop_answer: ['💬 La boutique vous a répondu : {preview}', '💬 البوتيك جاوبتك: {preview}', '💬 The shop replied: {preview}'],
};
// Suivi de la commande : un texte clair par étape
const S: Record<string, [string, string, string]> = {
  accepted: ['🦉 Pipo : la boutique a accepté votre commande {number} ✅', '🦉 Pipo: البوتيك قبلت الطلب {number} ✅', '🦉 Pipo: the shop accepted order {number} ✅'],
  rejected: ['Commande {number} refusée par la boutique', 'الطلب {number} ترفض', 'Order {number} declined'],
  assigned_company: ['📦 Commande {number} confiée au livreur', '📦 الطلب {number} عند شركة التوصيل', '📦 Order {number} handed to the courier'],
  assigned_driver: ['📦 Un livreur va récupérer la commande {number}', '📦 موزّع باش يهز الطلب {number}', '📦 A driver will pick up order {number}'],
  picked_up: ['🚚 Commande {number} récupérée', '🚚 الطلب {number} تهز', '🚚 Order {number} picked up'],
  in_transit: ['🚚 Commande {number} en route', '🚚 الطلب {number} في الطريق', '🚚 Order {number} on the way'],
  out_for_delivery: ['🦉 Pipo : votre commande {number} arrive aujourd\'hui 🛵', '🦉 Pipo: الطلب {number} يوصلك اليوم 🛵', '🦉 Pipo: order {number} arrives today 🛵'],
  delivered: ['🦉 Pipo : commande {number} livrée 🎉 Donnez votre avis !', '🦉 Pipo: الطلب {number} توصل 🎉 عطينا رايك!', '🦉 Pipo: order {number} delivered 🎉 Leave a review!'],
  cancelled: ['Commande {number} annulée', 'الطلب {number} تلغى', 'Order {number} cancelled'],
  refused: ['Commande {number} refusée à la livraison', 'الطلب {number} ترفض عند التوصيل', 'Order {number} refused at delivery'],
  failed: ['Livraison {number} non réussie', 'التوصيل {number} ما نجحش', 'Delivery {number} failed'],
};
const fill = (s: string, d: Record<string, unknown>) => s.replace(/\{(\w+)\}/g, (_, k) => String(d[k] ?? ''));

async function rpc(fn: string, body: unknown) {
  const r = await fetch(`${SB_URL}/rest/v1/rpc/${fn}`, {
    method: 'POST',
    headers: { apikey: SB_KEY, ...(SB_KEY.startsWith('eyJ') ? { Authorization: `Bearer ${SB_KEY}` } : {}), 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  if (!r.ok) throw new Error(`rpc ${fn} ${r.status}`);
  const t = await r.text();
  return t ? JSON.parse(t) : null;
}

const b64u = (d: ArrayBuffer | Uint8Array | string) => {
  const b = typeof d === 'string' ? new TextEncoder().encode(d) : new Uint8Array(d);
  let s = '';
  for (const x of b) s += String.fromCharCode(x);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
};
type SA = { client_email: string; private_key: string; project_id: string };
function readSA(raw: string): SA | null {
  const s = raw.trim().replace(/^\uFEFF/, '');
  for (const x of [s, s.replace(/\r?\n/g, '\\n')]) {
    try {
      let v = JSON.parse(x);
      if (typeof v === 'string') v = JSON.parse(v);
      if (v?.client_email) return v;
    } catch { /* suivant */ }
  }
  try {
    const v = JSON.parse(atob(s.replace(/\s+/g, '')));
    if (v?.client_email) return v;
  } catch { /* rien */ }
  const pick = (k: string) => (s.match(new RegExp(`${k}["']?\\s*:?\\s*["']?([^"',\\s}]+)`)) ?? [])[1];
  const km = s.match(/-----BEGIN PRIVATE KEY-----[\s\S]*?-----END PRIVATE KEY-----/);
  return pick('client_email') && pick('project_id') && km ? { client_email: pick('client_email')!, project_id: pick('project_id')!, private_key: km[0] } : null;
}
let cached: { t: string; until: number } | null = null;
async function token(sa: SA) {
  if (cached && cached.until > Date.now() + 60_000) return cached.t;
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${b64u(JSON.stringify({ alg: 'RS256', typ: 'JWT' }))}.${b64u(JSON.stringify({
    iss: sa.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging', aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
  }))}`;
  const pem = sa.private_key.replace(/\\+n/g, '\n').replace(/-----[^-]+-----/g, '').replace(/[^A-Za-z0-9+/=]/g, '');
  const key = await crypto.subtle.importKey('pkcs8', Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)), { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const jwt = `${unsigned}.${b64u(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(unsigned)))}`;
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: jwt }),
  });
  const j = await r.json();
  if (!j.access_token) throw new Error('oauth');
  cached = { t: j.access_token, until: Date.now() + (j.expires_in ?? 3600) * 1000 };
  return j.access_token as string;
}

Deno.serve(async (req) => {
  try {
    if (!SECRET || req.headers.get('x-push-secret') !== SECRET) return new Response('forbidden', { status: 403 });
    const sa = readSA(Deno.env.get('FCM_SERVICE_ACCOUNT') ?? '');
    if (!sa) return new Response('FCM_SERVICE_ACCOUNT illisible', { status: 500 });
    const { notification_id } = await req.json();
    const n = await rpc('mk_push_payload', { p_id: notification_id });
    if (!n?.tokens?.length) return new Response(JSON.stringify({ sent: 0 }));
    const kind = String(n.kind).replace(/^mk_/, '');
    const lang: L = n.lang === 'ar' || n.lang === 'en' ? n.lang : 'fr';
    const d = n.data ?? {};
    if (kind === 'team_added') {
      const R: Record<string, [string, string, string]> = { manager: ['gérant', 'مسيّر', 'manager'], orders: ['commandes', 'الطلبيات', 'orders'], stock: ['stock', 'الستوك', 'stock'] };
      d.role_label = (R[String(d.role)] ?? ['', '', ''])[lang === 'ar' ? 1 : lang === 'en' ? 2 : 0];
    }
    const tpl = (kind === 'order_status' && d.reason !== 'reminder' ? S[String(d.status)] : undefined) ?? T[kind];
    const body = tpl ? fill(tpl[lang === 'ar' ? 1 : lang === 'en' ? 2 : 0], d) : (lang === 'ar' ? 'إشعار جديد' : lang === 'en' ? 'New notification' : 'Nouvelle notification');
    const link = d.order_id ? `${SITE}/?o=${d.order_id}` : d.product_id ? `${SITE}/?p=${d.product_id}` : SITE;
    const urgent = ['order_new', 'parcel_new', 'parcel_offer', 'task_new', 'rescue_offer', 'rescue_offer_driver', 'rescue_accepted', 'request_new', 'request_quote'].includes(kind);
    const at = await token(sa);
    let sent = 0;
    for (const { token: tk } of n.tokens) {
      const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${at}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          message: {
            token: tk,
            notification: { title: 'LENA', body },
            data: { kind: String(n.kind), order_id: String(d.order_id ?? ''), product_id: String(d.product_id ?? '') },
            android: { priority: 'HIGH', notification: { color: '#F2551D', sound: 'default', tag: kind, notification_count: Number(n.unread) || 1 } },
            webpush: { headers: urgent ? { Urgency: 'high' } : undefined, fcm_options: { link },
              notification: { icon: `${SITE}/icons/Icon-192.png`, tag: `${kind}-${d.order_id ?? ''}`, renotify: true, ...(urgent ? { requireInteraction: true } : {}) } },
          },
        }),
      });
      if (r.ok) sent++;
      else if (r.status === 404 || /UNREGISTERED|INVALID_ARGUMENT/.test(await r.text())) await rpc('mk_push_forget', { p_token: tk }).catch(() => null);
    }
    return new Response(JSON.stringify({ sent }), { headers: { 'Content-Type': 'application/json' } });
  } catch (e) {
    console.error('mk-push', String((e as Error)?.message ?? e).slice(0, 200));
    return new Response('error', { status: 500 });
  }
});
