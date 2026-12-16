// Fonction Supabase « push » : envoie une notification Firebase (FCM) au téléphone de l'utilisateur.
// Appelée par la base de données à chaque nouvelle notification (voir 019_push.sql).
// Secrets à définir dans Supabase > Edge Functions > Secrets :
//   FCM_SERVICE_ACCOUNT : le contenu complet du fichier JSON « clé privée » du compte de service Firebase
//   PUSH_SECRET         : le même mot secret que dans la table push_config
// SUPABASE_URL et SUPABASE_SERVICE_ROLE_KEY sont fournis automatiquement par Supabase.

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

type Lang = "fr" | "ar" | "en";
const TEXTS: Record<string, [string, string]> = {
  message: ["Nouveau message", "رسالة جديدة"],
  request_received: ["Nouvelle demande reçue", "طلب جديد"],
  offer_received: ["Vous avez reçu un devis", "وصلك عرض سعر"],
  offer_accepted: ["Votre devis a été accepté", "تم قبول عرضك"],
  offer_declined: ["Votre devis n'a pas été retenu", "لم يتم اختيار عرضك"],
  request_cancelled: ["Une demande a été annulée", "تم إلغاء طلب"],
  booking_created: ["Nouvelle réservation", "حجز جديد"],
  booking_status: ["Votre réservation a changé", "تغيّرت حالة حجزك"],
  booking_reminder: ["Rappel : votre rendez-vous approche", "تذكير: موعدك قريب"],
  booking_reschedule_requested: ["Une demande de changement de rendez-vous", "طلب تغيير موعد الحجز"],
  booking_reschedule_updated: ["La demande de changement a été mise à jour", "تم تحديث طلب تغيير الموعد"],
  commerce_support_new: ["Nouvelle demande d'assistance", "طلب مساعدة جديد"],
  commerce_support_updated: ["Mise à jour de votre demande d'assistance", "تم تحديث طلب المساعدة"],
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
  promo_approved: ["Votre promo est en ligne 🎉", "تم نشر عرضك 🎉"],
  promo_rejected: ["Votre promo n'a pas été acceptée", "لم يتم قبول عرضك"],
  commerce_order_new: ["Nouvelle commande dans votre boutique 🛒", "طلبية جديدة في محلك 🛒"],
  commerce_order_status: ["Votre commande a été mise à jour 🛍️", "تم تحديث طلبيتك 🛍️"],
  commerce_order_cancelled: ["Une commande a été annulée", "تم إلغاء طلبية"],
  commerce_review_received: ["Vous avez reçu un nouvel avis ⭐", "وصلك تقييم جديد ⭐"],
  delivery_eta_updated: ["L'heure de livraison a changé 🛵", "تبدل وقت التوصيل 🛵"],
  loyalty_referral: ["Vous avez gagné des points 🎁", "ربحت نقاط 🎁"],
  commerce_order_paid: ["Paiement reçu pour votre commande ✅", "تم استلام خلاص طلبيتك ✅"],
  commerce_order_paid_online: ["Une commande a été payée en ligne 💳", "طلبية تخلصت أونلاين 💳"],
  offer_nearby: ["🔥 Nouvelle offre dans votre 7ouma", "🔥 عرض جديد في حومتك"],
  daily_digest: ["🔥 Nouveautés dans votre 7ouma aujourd'hui", "🔥 جديد حومتك اليوم"],
  care_reminder: ["⏰ Rappel : une échéance approche", "⏰ تذكير: موعد قريب"],
  flash_offer: ["⚡ Offre flash chez un de vos favoris", "⚡ عرض فلاش عند محل من المفضلة متاعك"],
  cbooking_reminder: ["⏰ Rappel de votre réservation", "⏰ تذكير بالحجز متاعك"],
  commerce_message: ["💬 Nouveau message de la boutique", "💬 ميساج جديد من الحانوت"],
  live_post: ["📣 Nouvelle publication d'un de vos favoris", "📣 منشور جديد من محل في المفضلة متاعك"],
  live_comment: ["💬 Nouveau commentaire sur votre publication", "💬 تعليق جديد على المنشور متاعك"],
  back_in_stock: ["📦 Un produit est de retour en stock", "📦 منتج رجع متوفر"],
  sos_request: ["🆘 Demande URGENTE près de chez vous", "🆘 طلب مستعجل قريب منك"],
  delivery_new: ["🛵 Nouvelle demande de course", "🛵 طلب كورسة جديد"],
  recurring_order_placed: ["🔁 Votre commande régulière a été passée", "🔁 الطلب المنتظم متاعك تعدّى"],
  recurring_order_failed: ["⚠️ Votre commande régulière n'a pas pu être passée", "⚠️ الطلب المنتظم ما تعدّاش"],
  group_order_joined: ["👥 Quelqu'un a rejoint votre commande de groupe", "👥 واحد دخل للطلب الجماعي متاعك"],
  group_order_placed: ["✅ Commande de groupe passée : voyez votre part", "✅ الطلب الجماعي تعدّى: شوف نصيبك"],
  group_order_cancelled: ["La commande de groupe a été annulée", "الطلب الجماعي تلغى"],
  price_drop: ["📉 Un produit que vous surveillez a baissé", "📉 منتوج تتبع فيه هبط سومو"],
  credit_entry: ["📒 Votre carnet de crédit a été mis à jour", "📒 دفتر الكريدي متاعك تحدّث"],
  shop_event: ["🗓️ Nouvel événement chez un de vos favoris", "🗓️ فعالية جديدة عند حانوت من المفضلة"],
  bundle_proposed: ["🤝 Un commerce voisin vous propose un pack", "🤝 حانوت جار يقترح عليك عرض"],
  bundle_answered: ["🤝 Réponse à votre proposition de pack", "🤝 جواب على اقتراح العرض"],
  maintenance_requested: ["🛠️ Nouvelle demande de contrat d'entretien", "🛠️ طلب عقد صيانة جديد"],
  maintenance_accepted: ["✅ Votre contrat d'entretien est accepté", "✅ عقد الصيانة متاعك تقبل"],
  maintenance_declined: ["Votre contrat d'entretien a été refusé", "عقد الصيانة ترفض"],
  maintenance_cancelled: ["Un contrat d'entretien a été arrêté", "عقد صيانة توقف"],
  maintenance_due: ["⏰ Entretien prévu dans quelques jours", "⏰ صيانة بعد أيام"],
  errand_receipt: ["🧾 Le livreur a envoyé le ticket de vos achats", "🧾 الليفرور بعث تيكي الشراء"],
  delivery_accepted: ["🛵 Un livreur a accepté votre course", "🛵 ليفرور قبل الكورسة متاعك"],
  delivery_declined: ["Le livreur a refusé votre course", "الليفرور رفض الكورسة"],
  delivery_status: ["🛵 Votre course avance", "🛵 الكورسة متاعك تتقدم"],
  delivery_cancelled: ["Course annulée", "الكورسة تبطلت"],
  delivery_expired: ["Aucun livreur n'a pris votre course : redemandez-la", "حتى ليفرور ما خذا الكورسة: عاود اطلبها"],
  delivery_offer: ["🛵 Un livreur te propose un prix", "🛵 ليفرور اقترحلك سوم"],
  delivery_offer_accepted: ["✅ Le client a accepté ton prix : la course est à toi", "✅ الحريف قبل سومك: الكورسة ليك"],
  delivery_no_driver: ["⚠️ Aucun livreur Lena n'a encore accepté la commande", "⚠️ حتى ليفرور لنا ما قبل الكوموند"],
  delivery_no_driver_client: ["⏳ On cherche encore un livreur pour ta commande", "⏳ مازلنا نلوّجو على ليفرور للكوموند متاعك"],
  delivery_stale: ["⏰ Une course est ouverte depuis plus de 3 h", "⏰ كورسة محلولة من أكثر من 3 سوايع"],
  delivery_near: ["🛵 Votre livreur arrive dans 2 minutes", "🛵 الليفرور واصل بعد دقيقتين"],
  delivery_arrived: ["📍 Votre livreur est arrivé", "📍 الليفرور وصل"],
  driver_cash_settled: ["✅ Une boutique a confirmé avoir reçu votre argent", "✅ حانوت أكّد إنو وصلتو الفلوس"],
  driver_cash_due: ["💰 Pensez à remettre l'argent encaissé à la boutique", "💰 ما تنساش ترجّع الفلوس للحانوت"],
  driver_statement: ["🧾 Votre relevé de commission de la semaine est prêt", "🧾 كشف العمولة متاع الجمعة جاهز"],
  driver_statement_paid: ["✅ Commission bien reçue, merci", "✅ العمولة وصلت، يعيشك"],
  commerce_support_escalated: ["⚖️ Un client a demandé l'arbitrage de Lena", "⚖️ حريف طلب تحكيم Lena"],
  commerce_support_decided: ["⚖️ Lena a tranché la réclamation", "⚖️ Lena قرّرت في الشكوى"],
  admin_dispute: ["⚖️ Nouveau litige à trancher", "⚖️ نزاع جديد لازم يتقرّر"],
  staff_added: ["👥 Vous faites partie de l'équipe d'une boutique", "👥 ولّيت في فريق حانوت"],
  role_changed: ["Votre type de compte a changé", "نوع الحساب متاعك تبدّل"],
  delivery_reminder: ["⏰ Course planifiée dans 30 minutes", "⏰ كورسة مبرمجة بعد 30 دقيقة"],
  delivery_message: ["💬 Nouveau message sur votre course", "💬 ميساج جديد على الكورسة"],
  delivery_issue_resolved: ["Votre signalement de course a reçu une réponse", "البلاغ متاعك على الكورسة جاه رد"],
  driver_license_expiring: ["Votre permis expire bientôt : mettez-le à jour", "البرمي متاعك باش يوفى قريب: حدّثو"],
  driver_review: ["⭐ Nouvel avis sur vos livraisons", "⭐ رأي جديد على توصيلاتك"],
  driver_approved: ["Votre compte livreur est validé 🎉", "حسابك كليفرور تصادق 🎉"],
  driver_rejected: ["Votre dossier livreur est refusé", "ملفك كليفرور مرفوض"],
  driver_suspended: ["Votre compte livreur est suspendu", "حسابك كليفرور موقوف"],
  campaign: ["📢 Lena", "📢 لنا"],
  reward_redeemed: ["🎁 Un client a demandé un code récompense", "🎁 حريف طلب كود هدية"],
  reward_used: ["✅ Votre récompense a été utilisée", "✅ الهدية متاعك تستعملت"],
  points_expiring: ["⌛ Vos points vont bientôt expirer", "⌛ نقاطك باش يوفاو قريب"],
  product_ask: ["🔎 Un client cherche un produit près de chez vous", "🔎 حريف يلوّج على منتج قريب منك"],
  product_ask_reply: ["✅ Un commerce a votre produit", "✅ حانوت عندو المنتج اللي تلوّج عليه"],
  document_expiring: ["📄 Un document de votre dossier expire bientôt", "📄 وثيقة في ملفك باش توفى قريب"],
  winback: ["🎁 Une boutique pense à vous", "🎁 حانوت يفكّر فيك"],
  shop_daily_report: ["📊 Votre bilan du jour est prêt", "📊 حصيلة النهار جاهزة"],
  low_stock: ["📦 Un produit arrive en rupture de stock", "📦 منتوج قرب يوفى من الستوك"],
  call_incoming: ["📞 Appel gratuit Lena : touchez pour répondre", "📞 مكالمة لنا بلاش: اضغط باش تجاوب"],
  call_missed: ["📵 Appel manqué : touchez pour rappeler", "📵 مكالمة فايتة: اضغط باش تعاود تكلّم"],
  social_new: ["🛍️ Nouvelle demande « achat depuis un post »", "🛍️ طلب جديد « شراء من منشور »"],
  social_offer_accepted: ["✅ Un client a accepté l'offre : lancez l'achat", "✅ حريف قبل العرض: ابدا الشراء"],
  social_courier_lost: ["⚠️ Achat depuis un post : le livreur s'est désisté", "⚠️ شراء من منشور: الليفرور تراجع"],
  social_offer_ready: ["💰 Votre prix final est prêt : acceptez ou refusez", "💰 السوم النهائي جاهز: اقبل ولا ارفض"],
  social_offer_expiring: ["⏳ Votre offre expire dans 2 heures", "⏳ العرض متاعك يوفى بعد ساعتين"],
  social_expired: ["Votre offre a expiré : demandez un nouveau prix", "العرض وفى: اطلب سوم جديد"],
  social_unavailable: ["Désolé, ce produit n'est pas disponible", "سامحنا، المنتوج هذا موش متوفّر"],
  social_shipped: ["🛵 Votre achat est en route", "🛵 الشراء متاعك في الثنية"],
  social_delivered: ["✅ Votre achat est livré", "✅ الشراء متاعك توصل"],
};

// Anglais : textes simples (les textes détaillés restent en français / arabe)
const EN: Record<string, string> = {
  message: "New message", request_received: "New request received", offer_received: "You received a quote",
  offer_accepted: "Your quote was accepted", offer_declined: "Your quote wasn't chosen", request_cancelled: "A request was cancelled",
  booking_created: "New booking", booking_status: "Your booking changed", booking_reminder: "Reminder: your appointment is coming up",
  booking_reschedule_requested: "An appointment change request", booking_reschedule_updated: "The change request was updated",
  commerce_support_new: "New support request", commerce_support_updated: "Your support request was updated",
  subscription_activated: "Your subscription is active", subscription_expiring: "Your subscription expires soon",
  subscription_expired: "Your subscription has expired", review_received: "You received a new review",
  dispute_resolved: "A dispute was resolved", pro_approved: "Your file is approved 🎉", pro_correction_requested: "Your file needs corrections",
  pro_rejected: "Your file wasn't accepted", pro_suspended: "Your professional account is suspended",
  cbooking_new: "New booking at your shop 📅", cbooking_status: "Your booking was updated", promo_approved: "Your promo is live 🎉",
  promo_rejected: "Your promo wasn't accepted", commerce_order_new: "New order at your shop 🛒", commerce_order_status: "Your order was updated 🛍️",
  commerce_order_cancelled: "An order was cancelled", commerce_review_received: "You received a new review ⭐",
  delivery_eta_updated: "The delivery time changed 🛵", loyalty_referral: "You earned points 🎁", commerce_order_paid: "Payment received for your order ✅",
  commerce_order_paid_online: "An order was paid online 💳", offer_nearby: "🔥 New deal in your 7ouma", daily_digest: "🔥 What's new in your 7ouma today",
  care_reminder: "⏰ Reminder: a due date is coming", flash_offer: "⚡ Flash deal at one of your favourites", cbooking_reminder: "⏰ Booking reminder",
  commerce_message: "💬 New message from the shop", live_post: "📣 New post from one of your favourites", live_comment: "💬 New comment on your post",
  back_in_stock: "📦 A product is back in stock", sos_request: "🆘 URGENT request near you", delivery_new: "🛵 New delivery request", delivery_offer: "🛵 A driver offered you a price", delivery_offer_accepted: "✅ The client accepted your price", delivery_no_driver: "⚠️ No Lena driver accepted the order yet", delivery_no_driver_client: "⏳ Still looking for a driver for your order", recurring_order_placed: "🔁 Your regular order was placed", recurring_order_failed: "⚠️ Your regular order could not be placed", group_order_joined: "👥 Someone joined your group order", group_order_placed: "✅ Group order placed: see your share", group_order_cancelled: "The group order was cancelled", price_drop: "📉 A product you watch got cheaper", credit_entry: "📒 Your credit book was updated", shop_event: "🗓️ New event at one of your favourites", bundle_proposed: "🤝 A neighbour shop proposes a bundle", bundle_answered: "🤝 Answer to your bundle proposal", maintenance_requested: "🛠️ New maintenance plan request", maintenance_accepted: "✅ Your maintenance plan was accepted", maintenance_declined: "Your maintenance plan was declined", maintenance_cancelled: "A maintenance plan was stopped", maintenance_due: "⏰ Maintenance due in a few days", errand_receipt: "🧾 The driver sent your shopping receipt", delivery_accepted: "🛵 A driver accepted your delivery", delivery_declined: "The driver declined your delivery", delivery_status: "🛵 Your delivery is moving", delivery_cancelled: "Delivery cancelled", delivery_expired: "No driver took your delivery: ask again", delivery_reminder: "⏰ Scheduled delivery in 30 minutes", driver_statement: "🧾 Your weekly commission statement is ready", driver_statement_paid: "✅ Commission received, thank you", commerce_support_escalated: "⚖️ A client asked Lena to decide", commerce_support_decided: "⚖️ Lena decided on the complaint", admin_dispute: "⚖️ New dispute to decide", staff_added: "👥 You joined a shop team", role_changed: "Your account type changed", driver_cash_settled: "✅ A shop confirmed receiving your cash", driver_cash_due: "💰 Remember to hand the collected cash to the shop", delivery_stale: "⏰ A delivery has been open for over 3 h", delivery_near: "🛵 Your driver arrives in 2 minutes", delivery_arrived: "📍 Your driver has arrived", delivery_message: "💬 New message about your delivery", delivery_issue_resolved: "Your delivery report got an answer", driver_license_expiring: "Your licence expires soon: update it", driver_review: "⭐ New review on your deliveries", driver_approved: "Your driver account is approved 🎉", driver_rejected: "Your driver profile was rejected", driver_suspended: "Your driver account is suspended", campaign: "📢 Lena",
  reward_redeemed: "🎁 A client requested a reward code", reward_used: "✅ Your reward was used", points_expiring: "⌛ Your points expire soon",
  product_ask: "🔎 A client is looking for a product near you", product_ask_reply: "✅ A shop has your product",
  document_expiring: "📄 A document in your file expires soon",
  winback: "🎁 A shop is thinking of you", shop_daily_report: "📊 Your daily report is ready", low_stock: "📦 A product is running low",
  call_incoming: "📞 Free Lena call: tap to answer", call_missed: "📵 Missed call: tap to call back",
  social_new: "🛍️ New \"buy from a post\" request", social_offer_accepted: "✅ A client accepted the offer: start the purchase",
  social_courier_lost: "⚠️ Buy from a post: the driver dropped out", social_offer_ready: "💰 Your final price is ready: accept or refuse",
  social_offer_expiring: "⏳ Your offer expires in 2 hours", social_expired: "Your offer expired: ask for a new price",
  social_unavailable: "Sorry, this product isn't available", social_shipped: "🛵 Your purchase is on its way", social_delivered: "✅ Your purchase was delivered",
};

// Texte précis (heure du rendez-vous, nom de la boutique, début du message…)
function hhmm(iso: unknown): string {
  try {
    return new Intl.DateTimeFormat("fr-FR", { hour: "2-digit", minute: "2-digit", timeZone: "Africa/Tunis" })
      .format(new Date(String(iso)));
  } catch {
    return "";
  }
}
function richText(kind: string, d: Record<string, unknown>, lang: Lang): string | null {
  const ar = lang === "ar";
  const at = hhmm(d.starts_at);
  const when = d.step === "30m" ? (ar ? "بعد 30 دقيقة" : "dans 30 min")
    : d.step === "2h" ? (ar ? "بعد ساعتين" : "dans 2 h")
    : (ar ? "غدوة" : "demain");
  if (kind === "cbooking_reminder") {
    const where = [d.service, d.business].filter(Boolean).join(ar ? " عند " : " chez ");
    if (d.role === "commerce") {
      return ar ? `⏰ عندك حريف ${when} على ${at}` : `⏰ Un client arrive ${when} (${at})`;
    }
    return ar ? `⏰ موعدك ${where ? where + " " : ""}${when} على ${at}` : `⏰ Rendez-vous ${where ? where + " " : ""}${when} à ${at}`;
  }
  if (kind === "booking_reminder" && at) {
    return ar ? `⏰ موعدك ${when} على ${at}` : `⏰ Votre rendez-vous ${when} à ${at}`;
  }
  if (kind === "commerce_message") {
    const who = d.from_shop ? String(d.business ?? (ar ? "الحانوت" : "La boutique")) : (ar ? "حريف" : "Client");
    return `💬 ${who} : ${String(d.preview ?? "")}`;
  }
  if (kind === "live_post" && d.title) {
    return `📣 ${d.business ?? ""} : ${d.title}`;
  }
  if (kind === "back_in_stock" && d.title) {
    return ar ? `📦 ${d.title} رجع متوفر عند ${d.business ?? ""}` : `📦 ${d.title} est de retour chez ${d.business ?? ""}`;
  }
  if (kind === "sos_request") {
    return ar ? `🆘 طلب مستعجل${d.category ? " : " + d.category : ""} — جاوب بسرعة` : `🆘 Demande URGENTE${d.category ? " : " + d.category : ""} — répondez vite`;
  }
  if (kind === "delivery_status") {
    if (d.status === "delivered") return ar ? "✅ الكورسة متاعك توصلت" : "✅ Votre course est livrée";
    if (d.status === "picked_up") return ar ? "🛵 الليفرور خذا الكوليس" : "🛵 Le livreur a récupéré le colis";
  }
  if (kind === "delivery_arrived" && d.code) {
    return ar ? `📍 الليفرور وصل · كود التسليم: ${d.code}` : `📍 Votre livreur est arrivé · code de remise : ${d.code}`;
  }
  if (kind === "delivery_near") {
    return ar ? `🛵 الليفرور واصل بعد ≈ ${d.minutes ?? 2} دقيقة` : `🛵 Votre livreur arrive dans ≈ ${d.minutes ?? 2} min`;
  }
  if (kind === "driver_cash_settled" && d.amount != null) {
    return ar ? `✅ ${d.business ?? "الحانوت"} أكّد إنو وصلو ${d.amount} د.ت` : `✅ ${d.business ?? "La boutique"} a confirmé avoir reçu ${d.amount} DT`;
  }
  if (kind === "driver_cash_due" && d.amount != null) {
    return ar ? `💰 ما تنساش ترجّع ${d.amount} د.ت لـ ${d.business ?? "الحانوت"}` : `💰 Pensez à remettre ${d.amount} DT à ${d.business ?? "la boutique"}`;
  }
  if (kind === "driver_statement" && d.amount != null) {
    return ar ? `🧾 كشف العمولة: ${d.amount} د.ت` : `🧾 Relevé de commission : ${d.amount} DT`;
  }
  if (kind === "winback" && d.message) {
    const code = d.coupon_code ? (ar ? ` · الكود: ${d.coupon_code}` : ` · Code : ${d.coupon_code}`) : "";
    return `🎁 ${d.business ?? ""} : ${d.message}${code}`;
  }
  if (kind === "shop_daily_report") {
    const rev = Number(d.revenue ?? 0).toFixed(3);
    return ar ? `📊 حصيلة النهار: ${rev} د.ت · ${d.orders ?? 0} طلبية` : `📊 Bilan du jour : ${rev} DT · ${d.orders ?? 0} commande(s)`;
  }
  if (kind === "low_stock" && d.title) {
    return ar ? `📦 الستوك قليل: ${d.title} (${d.stock ?? 0} باقي)` : `📦 Stock bas : ${d.title} (${d.stock ?? 0} restant)`;
  }
  if (kind === "staff_added" && d.business) {
    return ar ? `👥 ولّيت في فريق ${d.business}` : `👥 Vous faites partie de l'équipe de ${d.business}`;
  }
  if (d.as_shop && d.shop_name) {
    const base = richText(kind, { ...d, as_shop: undefined }, lang) ?? textFor(kind, lang);
    return `[${d.shop_name}] ${base}`;
  }
  if (kind === "delivery_message" && d.preview) {
    return `💬 ${String(d.preview)}`;
  }
  if (kind === "delivery_cancelled" && d.reason) {
    return ar ? `الكورسة تبطلت: ${d.reason}` : `Course annulée : ${d.reason}`;
  }
  if (kind === "price_drop" && d.title) {
    return ar ? `📉 ${d.title} ولّى بـ ${d.price} د.ت` : `📉 ${d.title} est à ${d.price} DT chez ${d.shop ?? ""}`;
  }
  if (kind === "shop_event" && d.title) {
    return `🗓️ ${d.business ?? ""} : ${d.title}`;
  }
  if (kind === "campaign" && d.title) {
    return `📢 ${d.title} : ${String(d.body ?? "")}`;
  }
  if (kind === "live_comment") {
    return ar ? `💬 تعليق جديد: ${String(d.preview ?? "")}` : `💬 Nouveau commentaire : ${String(d.preview ?? "")}`;
  }
  if (kind === "call_incoming" && d.from) {
    return ar ? `📞 ${d.from} يكلّم فيك على لنا (بلاش) — اضغط باش تجاوب` : `📞 ${d.from} vous appelle sur Lena (gratuit) — touchez pour répondre`;
  }
  if (kind === "call_missed" && d.from) {
    return ar ? `📵 مكالمة فايتة من ${d.from}` : `📵 Appel manqué de ${d.from}`;
  }
  if ((kind === "offer_nearby" || kind === "flash_offer") && d.title) {
    return `${d.offer_kind === "flash" || kind === "flash_offer" ? "⚡" : "🔥"} ${d.business ?? ""} : ${d.title}`;
  }
  return null;
}

// Même endroit (conversation, commande, réservation, demande, question, boutique) = même notification sur le téléphone.
// Même règle que notificationSourceKey dans lib/features/chat/notifications_screen.dart.
function sourceKey(n: { id: string; data?: Record<string, unknown> | null }): string {
  const d = (n.data ?? {}) as Record<string, unknown>;
  const keys: [string, string][] = [["social_id", "so"], ["conversation_id", "c"], ["order_id", "o"], ["booking_id", "b"], ["request_id", "r"],
    ["ask_id", "a"], ["post_id", "p"], ["promotion_id", "pr"], ["owner_id", "u"], ["job_id", "j"]];
  for (const [k, p] of keys) {
    const v = d[k];
    if (v !== undefined && v !== null && String(v) !== "") return `${p}:${v}`;
  }
  return `n:${n.id}`;
}

// Adresse de l'application web (pour ouvrir Houmti quand on touche la notification sur ordinateur / PWA)
const SITE_URL = Deno.env.get("SITE_URL") ?? "https://lena.tn/app";

function textFor(kind: string, lang: Lang): string {
  if (lang === "en") return EN[kind] ?? (TEXTS[kind]?.[0] ?? "New notification");
  const t = TEXTS[kind];
  if (!t) return lang === "ar" ? "إشعار جديد" : "Nouvelle notification";
  return lang === "ar" ? t[1] : t[0];
}

async function rest(path: string, init: RequestInit = {}): Promise<any> {
  const r = await fetch(`${SB_URL}/rest/v1/${path}`, {
    ...init,
    headers: {
      apikey: SB_KEY,
      ...(SB_KEY.startsWith("eyJ") ? { Authorization: `Bearer ${SB_KEY}` } : {}),
      "Content-Type": "application/json",
      ...(init.headers ?? {}),
    },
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
  const pem = sa.private_key.replace(/\\+n/g, "\n").replace(/-----[^-]+-----/g, "").replace(/[^A-Za-z0-9+/=]/g, "");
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

// Lecture tolérante du secret FCM_SERVICE_ACCOUNT (guillemets « intelligents », base64, guillemets autour…)
type SA = { client_email?: string; private_key?: string; project_id?: string };
function readServiceAccount(raw: string): SA | string {
  let s = raw.trim().replace(/^\uFEFF/, "");
  if ((s.startsWith("'") && s.endsWith("'")) || (s.startsWith('"') && s.endsWith('"') && !s.startsWith('"{'))) s = s.slice(1, -1).trim();
  const unq = s.replace(/[\u201C\u201D\u201E\u00AB\u00BB]/g, '"').replace(/[\u2018\u2019]/g, "'").replace(/\\+"/g, '"');  // guillemets échappés \" -> "
  const tries: string[] = [s, unq, s.replace(/\r?\n/g, "\\n"), s.replace(/[\u201C\u201D\u201E\u00AB\u00BB]/g, '"').replace(/[\u2018\u2019]/g, "'")];
  try { tries.push(atob(s.replace(/\s+/g, ""))); } catch { /* pas du base64 */ }
  // Si les accolades du début / de la fin ont été perdues au collage, on les remet
  for (const base of [...tries]) {
    for (const pre of ["", "{", '{"']) for (const suf of ["", "}", '"}']) {
      if (pre || suf) tries.push(pre + base + suf);
    }
  }
  for (const x of tries) {
    try {
      let v = JSON.parse(x);
      if (typeof v === "string") v = JSON.parse(v);
      if (v && typeof v === "object") return v as SA;
    } catch { /* essai suivant */ }
  }
  // Dernier recours : on va chercher directement les 3 champs utiles dans le texte
  const pick = (k: string) => (unq.match(new RegExp(`${k}["']?\\s*:?\\s*["']?([^"',\\s}]+)`)) ?? [])[1];
  const email = pick("client_email"), project = pick("project_id");
  const km = unq.match(/-----BEGIN PRIVATE KEY-----[\s\S]*?-----END PRIVATE KEY-----/);
  if (email && project && km) {
    return { client_email: email, project_id: project, private_key: km[0] };
  }
  let pos = "?";
  try { JSON.parse(s); } catch (e) { pos = (String((e as Error).message).match(/position (\d+)/) ?? [])[1] ?? "?"; }
  const first = s.charAt(0), last = s.charAt(s.length - 1);
  const around = (k: string) => {
    const i = unq.indexOf(k);
    return i < 0 ? "absent" : JSON.stringify(unq.slice(i + k.length, i + k.length + 6));
  };
  const head = JSON.stringify(unq.slice(0, 28).replace(/[A-Za-z0-9]{12,}/g, "…"));
  return `v8 debut=${head} | client_email${around("client_email")} | project_id${around("project_id")} | `
    + `FCM_SERVICE_ACCOUNT illisible : longueur=${s.length}, debut=[${first}], fin=[${last}], position=${pos}, email=${!!email}, projet=${!!project}, cle=${!!km}`;
}

// Message d'erreur sans aucun secret (les longues suites de caractères sont masquées)
function safe(e: unknown): string {
  return String((e as Error)?.message ?? e).replace(/[A-Za-z0-9+/=_-]{32,}/g, "…").slice(0, 300);
}

Deno.serve(async (req) => {
  let step = "start";
  try {
    if (!SECRET || req.headers.get("x-push-secret") !== SECRET) return new Response("forbidden", { status: 403 });
    step = "FCM_SERVICE_ACCOUNT";
    const parsed = readServiceAccount(Deno.env.get("FCM_SERVICE_ACCOUNT") ?? "");
    if (typeof parsed === "string") return new Response(parsed, { status: 500 });
    const sa = parsed;
    if (!sa.client_email || !sa.private_key || !sa.project_id) return new Response("FCM_SERVICE_ACCOUNT incomplet", { status: 500 });
    if (!SB_URL || !SB_KEY) return new Response("clé serveur Supabase introuvable", { status: 500 });

    step = "lecture";
    const { notification_id } = await req.json();
    if (typeof notification_id !== "string" || !/^[0-9a-f-]{36}$/.test(notification_id)) return new Response("bad request", { status: 400 });

    const rows = await rest(`notifications?id=eq.${notification_id}&select=id,user_id,kind,data`);
    const n = rows?.[0];
    if (!n) return new Response("no notification", { status: 200 });
    const prof = (await rest(`profiles?id=eq.${n.user_id}&select=language`))?.[0];
    const lang: Lang = prof?.language === "ar" ? "ar" : prof?.language === "en" ? "en" : "fr";
    const tokens: { token: string; platform?: string | null }[] = (await rest(`device_tokens?user_id=eq.${n.user_id}&select=token,platform`)) ?? [];
    if (!tokens.length) return new Response("no device", { status: 200 });

    // Heures calmes choisies par l'utilisateur : pas de push (la notification reste dans l'app)
    try {
      const pref = (await rest(`notification_preferences?user_id=eq.${n.user_id}&select=quiet_hours_start,quiet_hours_end`))?.[0];
      const qs = pref?.quiet_hours_start, qe = pref?.quiet_hours_end;
      if (typeof qs === "number" && typeof qe === "number" && qs !== qe) {
        const h = Number(new Intl.DateTimeFormat("en-GB", { hour: "2-digit", hour12: false, timeZone: "Africa/Tunis" }).format(new Date()));
        const quiet = qs < qe ? h >= qs && h < qe : h >= qs || h < qe;
        if (quiet) return new Response("quiet hours", { status: 200 });
      }
    } catch { /* on envoie quand même */ }

    step = "google";
    const at = await accessToken(sa as { client_email: string; private_key: string });
    step = "envoi";
    const line = (x: { kind: string; data?: unknown }) =>
      (lang === "en" ? null : richText(x.kind, (x.data ?? {}) as Record<string, unknown>, lang)) ?? textFor(x.kind, lang);
    let body = line(n);
    // Une notification par endroit : la nouvelle remplace celle du même endroit (même « tag »),
    // et les précédentes non lues de cet endroit s'affichent dessous (la plus récente en haut).
    const key = sourceKey(n);
    const tag = `houmti-${key}`.slice(0, 60);
    let others = 0;
    try {
      const unread: { id: string; kind: string; data: Record<string, unknown> | null }[] =
        (await rest(`notifications?user_id=eq.${n.user_id}&is_read=eq.false&id=neq.${n.id}&select=id,kind,data&order=created_at.desc&limit=99`)) ?? [];
      others = unread.length;
      const same = unread.filter((x) => sourceKey(x) === key);
      if (same.length) {
        const prev = same.slice(0, 3).map((x) => `• ${line(x)}`);
        const more = same.length - prev.length;
        if (more > 0) prev.push(lang === "ar" ? `+${more} أخرى` : lang === "en" ? `+${more} more` : `+${more} autre${more > 1 ? "s" : ""}`);
        body += "\n" + prev.join("\n");
      }
    } catch { /* pas grave */ }
    // Nouvelle commande / réservation / demande / SOS / course : vibration longue et notification qui reste affichée
    const urgent = ["social_new", "social_offer_accepted", "commerce_order_new", "cbooking_new", "booking_created", "request_received", "sos_request", "delivery_new", "delivery_arrived", "call_incoming"].includes(String(n.kind));
    let sent = 0;
    let lastErr = "";
    for (const { token, platform } of tokens) {
      // Téléphones Android avec la nouvelle app : appel entrant en plein écran (même verrouillé).
      // Message « données seules » : c'est l'app qui affiche l'écran d'appel, pas une simple notification.
      const callKit = platform === "android_call" && (n.kind === "call_incoming" || n.kind === "call_missed");
      const msg = callKit
        ? {
          token,
          data: { id: String(n.id), kind: String(n.kind), data: JSON.stringify(n.data ?? {}), title: lang === "ar" ? "لنا" : "Lena", body },
          android: { priority: "HIGH", ttl: "45s" },
        }
        : null;
      const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: "POST",
        headers: { Authorization: `Bearer ${at}`, "Content-Type": "application/json" },
        body: JSON.stringify(msg ? { message: msg } : {
          message: {
            token,
            notification: { title: lang === "ar" ? "لنا" : "Lena", body },
            data: { id: String(n.id), kind: String(n.kind), data: JSON.stringify(n.data ?? {}) },
            android: {
              priority: "HIGH",
              notification: { channel_id: "houmti_alerts", sound: "default", color: "#1565D8", notification_priority: urgent ? "PRIORITY_MAX" : "PRIORITY_HIGH", visibility: "PUBLIC", tag, notification_count: others + 1,
                ...(urgent ? { default_vibrate_timings: false, vibrate_timings: ["0s", "0.6s", "0.3s", "0.6s", "0.3s", "0.6s", "0.3s", "0.6s"] } : { default_vibrate_timings: true }) },
            },
            apns: { headers: { "apns-collapse-id": tag }, payload: { aps: { sound: "default", "thread-id": tag, badge: others + 1 } } },
            webpush: { headers: urgent ? { Urgency: "high" } : undefined, fcm_options: { link: SITE_URL }, notification: { icon: `${SITE_URL}/icons/Icon-192.png`, tag, renotify: true,
              ...(urgent ? { requireInteraction: true, vibrate: [600, 300, 600, 300, 600, 300, 600] } : {}) } },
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
          console.error("FCM", r.status, safe(err));
          lastErr = `FCM ${r.status}: ${safe(err)}`;
        }
      }
    }
    return new Response(JSON.stringify({ sent, error: lastErr || undefined }), { headers: { "Content-Type": "application/json" } });
  } catch (e) {
    console.error(step, safe(e));
    return new Response(`error ${step}: ${safe(e)}`, { status: 500 });
  }
});
