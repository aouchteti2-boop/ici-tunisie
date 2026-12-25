// LENA Studio visuel : panneau latéral + aperçu en direct du site, glisser-déposer des sections.
// L'aperçu est la vraie page /b/<nom>?embed : elle reçoit la configuration par postMessage (même origine)
// et renvoie les clics, déplacements et dépôts. Enregistrement automatique en brouillon, puis « Publier ».
(function () {
  'use strict';
  var SB = window.LENA_SB || {}, TPL = window.LENA_TEMPLATES || [], FONTS = window.LENA_FONTS || [];
  var Q = new URLSearchParams(location.search);
  var DEMO = Q.get('demo') !== null;
  var root = document.getElementById('studio');
  var I = window.LENA_IC || function () { return ''; };
  var L = (function () { try { return localStorage.getItem('lena_studio_lang') || 'fr'; } catch (e) { return 'fr'; } })();

  var TX = {
    fr: {
      add: 'Ajouter', page: 'Page', style: 'Style', settings: 'Réglages', products: 'Produits', back: 'Retour',
      undo: 'Annuler', redo: 'Rétablir', publish: 'Publier', versions: 'Versions', view: 'Voir mon site', app: 'Retour à LENA',
      saved: 'Brouillon enregistré', saving: 'Enregistrement…', unsaved: 'Modifications…', online: 'À jour en ligne', error: 'Erreur d\u2019enregistrement',
      wgT: 'Panier LENA sur votre propre site', wgNote: 'Vous avez déjà un site (WordPress, Wix, Shopify…) ? Collez ce code une seule fois sur votre site : un panier LENA apparaît en bas, et toutes les commandes passent par LENA.', wgBtn: 'Bouton « Ajouter au panier » pour un produit :', wgCopy: 'Copier', wgCopied: 'Code copié', wgTry: 'Essayer',
      socT: 'Vos réseaux sociaux', socNote: 'Écrivez @votre_nom ou collez le lien de votre page. Les icônes apparaissent en bas de votre site.', socSave: 'Enregistrer mes réseaux', socSaved: 'Réseaux enregistrés', socWeb: 'Site web',
      brandT: 'Logo et photo de couverture', logo: 'Logo', cover: 'Photo de couverture', change: 'Changer', brandNote: 'Depuis votre téléphone ou votre ordinateur. Le logo et la couverture changent tout de suite sur votre site.', logoHint: 'Carré, fond clair de préférence', coverHint: 'Grande photo en largeur (bannière d\u2019accueil)', imgSaved: 'Image enregistrée', imgBig: 'Image trop lourde', imgBad: 'Ce fichier n\u2019est pas une image',
      addHint: 'Glissez une section dans l\u2019aperçu, ou touchez-la pour l\u2019ajouter.', fam_base: 'Les essentiels', fam_sell: 'Vendre plus', fam_trust: 'Rassurer le client', fam_media: 'Contenu et contact',
      simple: 'Simple', advanced: 'Avancé', advNote: 'Mode simple : seulement l\u2019essentiel. Passez en « Avancé » pour tous les réglages.', moreSettings: 'Afficher tous les réglages',  pageHint: 'Glissez pour changer l\u2019ordre. Touchez une section pour la modifier.',
      hidden: 'masquée', tplSee: 'Voir ce modèle en vrai', template: 'Modèle', colors: 'Couleurs', main: 'Couleur principale', accent: 'Couleur d\u2019accent', font: 'Police', reset: 'Par défaut',
      link: 'Lien du site', whatsapp: 'WhatsApp', blocks: 'Afficher', pixels: 'Publicité (Pixel)', title: 'Titre', subtitle: 'Sous-titre', announce: 'Bandeau d\u2019annonce',
      button: 'Texte du bouton', body: 'Texte', about: 'Présentation de la boutique', image: 'Image', upload: 'Choisir une image', remove: 'Retirer',
      product: 'Produit', label: 'Petit titre', ends: 'Date de fin', video: 'Lien YouTube', align: 'Alignement', left: 'À gauche', center: 'Centré',
      q: 'Question', a: 'Réponse', addQ: 'Ajouter une question', linkBtn: 'Lien du bouton (https://… ou /b/…)',
      show_search: 'Recherche', show_categories: 'Catégories', show_reviews: 'Note et avis', show_socials: 'Réseaux sociaux', show_whatsapp: 'Bouton WhatsApp',
      show_trust: 'Garanties LENA', show_collections: 'Collections',
      published: 'Publié ! Votre site est à jour.', restore: 'Remettre cette version', noVersions: 'Pas encore de version publiée.',
      login: 'Connectez-vous d\u2019abord à LENA dans ce navigateur, puis revenez sur cette page.', loginBtn: 'Se connecter à LENA',
      noShop: 'Réservé aux commerçants LENA.', needSlug: 'Choisissez le nom de votre site', slugHint: 'Lettres sans accents, chiffres et tirets. Exemple : boutique-amel',
      create: 'Créer mon site', heroNote: 'Ces textes s\u2019affichent en haut du site.', trustNote: 'Paiement à la livraison, vendeur vérifié, retour et achat protégé : ces garanties rassurent vos clients.',
      ai: 'Proposer mes textes avec LENA IA', aiWait: 'LENA IA écrit…', aiApply: 'Appliquer', aiReject: 'Refuser', aiNote: 'Proposition gratuite : relisez avant d\u2019appliquer.',
      g_colors: 'Couleurs', g_type: 'Polices et texte', g_layout: 'Produits', g_hero: 'Bannière d\u2019accueil', g_header: 'En-tête', g_btn: 'Boutons et coins', g_mood: 'Ambiance',
      bgc: 'Fond', surfc: 'Cartes', textc: 'Texte', auto: 'Auto', mode: 'Mode', light: 'Clair', dark: 'Sombre', hfont: 'Police des titres', bfont: 'Police du texte', size: 'Taille du texte',
      layout: 'Disposition', cols: 'Colonnes (ordinateur)', mcols: 'Colonnes (mobile)', ratio: 'Format des photos', card: 'Style des cartes', price: 'Prix', quick: 'Bouton « Commander » sur chaque produit',
      heroStyle: 'Style', heroH: 'Hauteur', heroAlign: 'Alignement', header: 'Style de l\u2019en-tête', marquee: 'Bandeau d\u2019annonce qui défile', btnShape: 'Forme des boutons', radius: 'Arrondi des coins',
      space: 'Espacement', shadow: 'Ombres', bgfx: 'Fond de page', titles: 'Titres de section', anim: 'Animations (apparition, zoom)', resetTheme: 'Revenir aux réglages du modèle', useSecs: 'Utiliser toutes les sections de ce modèle', slidesNote: 'Les grandes photos défilent toutes seules : vos produits (ou une collection) avec prix et bouton.', source: 'Produits affichés', allProducts: 'Mes derniers produits', featNote: 'Livraison partout, paiement à la livraison, retour possible, achat protégé.', catsNote: 'Vos collections en grandes tuiles (ou vos catégories si vous n\u2019avez pas de collections).', limit: 'Nombre de produits par onglet', autoPromo: 'Automatique (meilleure promo)', revNote: 'Les vrais avis laissés par vos clients sur LENA.', newsNote: 'Le bouton ouvre WhatsApp avec votre numéro (Réglages).', footer: 'Pied de page', sticky: 'Barre « Commander » collée en bas', hoursPh: 'Du lundi au samedi : 9 h – 19 h\nAvenue Habib Bourguiba, Sousse', firstProduct: 'Mon premier produit', benNote: 'Une ligne par avantage : emoji Titre — texte. Vide = avantages LENA.', specsNote: 'La description et les caractéristiques de la fiche du produit.',
      phone: 'Mobile', tablet: 'Tablette', desktop: 'Ordinateur', demo: 'Exemple : rien n\u2019est enregistré', del: 'Supprimer', dup: 'Dupliquer', hide: 'Masquer', showS: 'Afficher',
      edit: 'Modifier', preview: 'Aperçu', landingNote: 'Ce modèle « page unique » n\u2019utilise pas les sections : choisissez un autre modèle pour les voir.',
    },
    ar: {
      add: 'زيد', page: 'الصفحة', style: 'الشكل', settings: 'الإعدادات', products: 'المنتوجات', back: 'رجوع',
      undo: 'رجّع', redo: 'عاود', publish: 'انشر', versions: 'النسخ', view: 'شوف السيت', app: 'ارجع لـ LENA',
      saved: 'المسودّة تسجّلت', saving: 'قاعد يسجّل…', unsaved: 'تبديلات…', online: 'محدّث في الإنترنت', error: 'غلطة في التسجيل',
      wgT: 'سلة LENA في السيت متاعك', wgNote: 'عندك سيت (WordPress، Wix، Shopify…)؟ الصق الكود هذا مرة وحدة في السيت متاعك: تطلع سلة LENA لوطة، وكل الكوموندات يتعدّاو بـ LENA.', wgBtn: 'زر «زيد للسلة» لمنتوج:', wgCopy: 'انسخ', wgCopied: 'الكود تنسخ', wgTry: 'جرّب',
      socT: 'الريزو متاعك', socNote: 'اكتب @الاسم متاعك ولا الصق الرابط متاع الصفحة. الأيقونات يطلعو لوطة في السيت متاعك.', socSave: 'سجّل الريزو', socSaved: 'الريزو تسجّلو', socWeb: 'سيت واب',
      brandT: 'اللوغو وتصويرة الغلاف', logo: 'اللوغو', cover: 'تصويرة الغلاف', change: 'بدّل', brandNote: 'من التليفون ولا من الكمبيوتر. اللوغو والغلاف يتبدّلو طول في السيت متاعك.', logoHint: 'مربّعة، خلفية فاتحة خير', coverHint: 'تصويرة كبيرة بالعرض (البانيار الأولى)', imgSaved: 'التصويرة تسجّلت', imgBig: 'التصويرة ثقيلة برشا', imgBad: 'الفيشي هذا موش تصويرة',
      addHint: 'اسحب قسم للمعاينة، ولا انزل عليه باش تزيدو.', fam_base: 'الأساسيات', fam_sell: 'بيع أكثر', fam_trust: 'طمّن الحريف', fam_media: 'محتوى وتواصل',
      simple: 'بسيط', advanced: 'متقدّم', advNote: 'الوضع البسيط: كان الأساسي. اختار «متقدّم» باش تشوف الإعدادات الكل.', moreSettings: 'ورّيني الإعدادات الكل',  pageHint: 'اسحب باش تبدّل الترتيب. انزل على قسم باش تبدّلو.',
      hidden: 'مخبّي', tplSee: 'شوف الموديل هذا في الحقيقة', template: 'القالب', colors: 'الألوان', main: 'اللون الأساسي', accent: 'لون ثاني', font: 'الخطّ', reset: 'كيف ما كان',
      link: 'رابط السيت', whatsapp: 'واتساب', blocks: 'ورّي', pixels: 'إشهار (Pixel)', title: 'العنوان', subtitle: 'عنوان صغير', announce: 'شريط الإعلان',
      button: 'كتيبة الزرّ', body: 'النص', about: 'تقديم الحانوت', image: 'تصويرة', upload: 'اختار تصويرة', remove: 'نحّي',
      product: 'المنتوج', label: 'عنوان صغير', ends: 'تاريخ النهاية', video: 'رابط يوتيوب', align: 'المكان', left: 'على جنب', center: 'في الوسط',
      q: 'السؤال', a: 'الجواب', addQ: 'زيد سؤال', linkBtn: 'رابط الزرّ (https://… ولا /b/…)',
      show_search: 'البحث', show_categories: 'الأصناف', show_reviews: 'التقييم', show_socials: 'الريزو', show_whatsapp: 'زرّ واتساب',
      show_trust: 'ضمانات LENA', show_collections: 'المجموعات',
      published: 'تنشر! السيت متاعك تحدّث.', restore: 'رجّع النسخة هذي', noVersions: 'مازال ما فماش نسخة منشورة.',
      login: 'ادخل لـ LENA في المتصفّح هذا قبل، ومبعد ارجع للصفحة هذي.', loginBtn: 'ادخل لـ LENA',
      noShop: 'هذا للتجّار في LENA برك.', needSlug: 'اختار اسم السيت متاعك', slugHint: 'حروف لاتينية، أرقام وتيريه. مثلا: boutique-amel',
      create: 'اعمل السيت', heroNote: 'النصوص هذي تبان الفوق في السيت.', trustNote: 'الخلاص عند الاستلام، بايع متثبّت منو، ترجيع وشراء محمي: يطمّنو الحرفاء.',
      ai: 'اقترح النصوص مع LENA IA', aiWait: 'LENA IA تكتب…', aiApply: 'طبّق', aiReject: 'ارفض', aiNote: 'اقتراح بلاش: اقرا قبل ما تطبّق.',
      g_colors: 'الألوان', g_type: 'الخطوط والنص', g_layout: 'المنتوجات', g_hero: 'البانيار الأولى', g_header: 'الراس', g_btn: 'الأزرار والكوانات', g_mood: 'الجوّ',
      bgc: 'الخلفية', surfc: 'الكارطات', textc: 'النص', auto: 'أوتو', mode: 'الوضع', light: 'فاتح', dark: 'غامق', hfont: 'خطّ العناوين', bfont: 'خطّ النص', size: 'حجم النص',
      layout: 'الترتيب', cols: 'الأعمدة (كمبيوتر)', mcols: 'الأعمدة (تليفون)', ratio: 'شكل التصاور', card: 'شكل الكارطات', price: 'السوم', quick: 'زرّ «اطلب» على كل منتوج',
      heroStyle: 'الشكل', heroH: 'الطول', heroAlign: 'المكان', header: 'شكل الراس', marquee: 'شريط إعلان يتحرّك', btnShape: 'شكل الأزرار', radius: 'دوران الكوانات',
      space: 'المسافات', shadow: 'الظلّ', bgfx: 'خلفية الصفحة', titles: 'عناوين الأقسام', anim: 'حركات (ظهور، زوم)', resetTheme: 'ارجع لإعدادات القالب', useSecs: 'استعمل الأقسام الكل متاع القالب هذا', slidesNote: 'التصاور الكبار يتبدّلو وحدهم: منتوجاتك (ولا مجموعة) بالسوم والزرّ.', source: 'المنتوجات اللي تبان', allProducts: 'آخر المنتوجات متاعي', featNote: 'توصيل لكل بلاصة، خلاص عند الاستلام، ترجيع، شراء محمي.', catsNote: 'المجموعات متاعك في مربّعات كبار (ولا الأصناف إذا ما عندكش مجموعات).', limit: 'عدد المنتوجات في كل باب', autoPromo: 'أوتوماتيك (أحسن برومو)', revNote: 'الآراء الحقيقية اللي خلّاوها حرفاءك على LENA.', newsNote: 'الزرّ يحلّ واتساب بالنومرو متاعك (الإعدادات).', footer: 'تحت الصفحة', sticky: 'زرّ «اطلب» ديما لوطة', hoursPh: 'من الاثنين للسبت: 9 – 19\nشارع الحبيب بورقيبة، سوسة', firstProduct: 'أوّل منتوج عندي', benNote: 'سطر لكل ميزة: إيموجي عنوان — نص. فارغ = مزايا LENA.', specsNote: 'الوصف والمميّزات من فيشة المنتوج.',
      phone: 'تليفون', tablet: 'تابلات', desktop: 'كمبيوتر', demo: 'مثال: حتى شي ما يتسجّل', del: 'فسّخ', dup: 'اعمل نسخة', hide: 'خبّي', showS: 'ورّي',
      edit: 'بدّل', preview: 'معاينة', landingNote: 'القالب «صفحة وحدة» ما يستعملش الأقسام: اختار قالب آخر باش تشوفهم.',
    },
  };
  function t(k) { return (TX[L] || TX.fr)[k] || TX.fr[k] || k; }

  var TYPES = [
    ['hero', 'hero', 'Bannière d\u2019accueil', 'البانيار الأولى', 'Titre, image et bouton', 'العنوان والتصويرة والزرّ'],
    ['banner', 'banner', 'Bannière image', 'بانيار بتصويرة', 'Promo, livraison…', 'برومو، توصيل…'],
    ['products', 'bag', 'Produits', 'المنتوجات', 'Tous vos produits', 'المنتوجات الكل'],
    ['featured', 'star', 'Produit vedette', 'منتوج مميّز', 'Un produit en grand', 'منتوج واحد كبير'],
    ['collections', 'folder', 'Collections', 'المجموعات', 'Vos collections', 'المجموعات متاعك'],
    ['countdown', 'timer', 'Compte à rebours', 'عدّ تنازلي', 'Offre limitée', 'عرض محدود'],
    ['text', 'text', 'Texte', 'نص', 'Votre histoire', 'الحكاية متاعك'],
    ['faq', 'help', 'Questions', 'أسئلة', 'Réponses aux clients', 'أجوبة للحرفاء'],
    ['video', 'play', 'Vidéo', 'فيديو', 'YouTube', 'يوتيوب'],
    ['trust', 'shield', 'Garanties', 'الضمانات', 'Achat protégé LENA', 'شراء محمي'],
    ['about', 'store', 'À propos', 'علينا', 'Présentation et avis', 'التقديم والتقييم'],
    ['slides', 'slides', 'Diaporama Pro', 'سلايدر برو', 'Grandes photos de produits', 'تصاور منتوجات كبار'],
    ['features', 'truck', 'Atouts', 'المزايا', 'Livraison, paiement, retour', 'توصيل، خلاص، ترجيع'],
    ['cats', 'grid', 'Catégories en mosaïque', 'أصناف في مربّعات', 'Grandes tuiles de collections', 'مربّعات كبار للمجموعات'],
    ['tabs', 'tabs', 'Onglets produits', 'أبواب المنتوجات', 'Nouveautés, meilleures ventes, promos', 'الجديد، الأكثر بيعًا، البروموات'],
    ['deal', 'flame', 'Offre de la semaine', 'عرض الجمعة', 'Un produit + compte à rebours', 'منتوج + عدّ تنازلي'],
    ['reviews', 'chat', 'Avis clients', 'آراء الحرفاء', 'Les vrais avis de vos clients', 'الآراء الحقيقية متاع حرفاءك'],
    ['gallery', 'images', 'Galerie', 'غاليري', 'Mur de photos', 'حيط تصاور'],
    ['newsletter', 'megaphone', 'Bandeau WhatsApp', 'شريط واتساب', 'Rejoindre sur WhatsApp', 'ادخل على واتساب'],
    ['hours', 'clock', 'Horaires et adresse', 'الأوقات والعنوان', 'Ouverture, adresse, appeler', 'وقتاش تحلّ، العنوان، عيّط'],
    ['product_hero', 'target', 'Produit en vedette', 'منتوج في الواجهة', 'Grande page pour un seul produit', 'صفحة كبيرة لمنتوج واحد'],
    ['benefits', 'award', 'Avantages', 'المزايا', 'Pourquoi choisir ce produit', 'علاش يختارو المنتوج'],
    ['specs', 'list', 'Description et caractéristiques', 'الوصف والمميّزات', 'Texte complet et tableau', 'النص الكامل والجدول'],
  ];
  // Familles de sections dans « Ajouter » (plus simple à parcourir)
  var FAM = [
    ['base', ['hero', 'products', 'collections', 'featured', 'banner', 'text']],
    ['sell', ['slides', 'deal', 'countdown', 'tabs', 'cats', 'product_hero']],
    ['trust', ['trust', 'features', 'reviews', 'benefits', 'faq', 'about']],
    ['media', ['gallery', 'video', 'specs', 'newsletter', 'hours']],
  ];
  var ADV = (function () { try { return localStorage.getItem('lena_studio_adv') === '1'; } catch (e) { return false; } })();
  function ty(k) { return TYPES.filter(function (x) { return x[0] === k; })[0] || [k, 'plusBox', k, k, '', '']; }
  function tname(k) { var x = ty(k); return L === 'ar' ? x[3] : x[2]; }
  function tdesc(k) { var x = ty(k); return L === 'ar' ? x[5] : x[4]; }
  var DEFAULT = ['hero', 'trust', 'collections', 'products', 'about'];

  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function token() {
    try {
      for (var i = 0; i < localStorage.length; i++) {
        var k = localStorage.key(i);
        if (/^sb-.*-auth-token$/.test(k)) { var v = JSON.parse(localStorage.getItem(k)); if (v && v.access_token) return v.access_token; }
      }
    } catch (e) { /* rien */ }
    return null;
  }
  function uid() { try { return JSON.parse(atob(token().split('.')[1].replace(/-/g, '+').replace(/_/g, '/'))).sub; } catch (e) { return null; } }
  function rpc(fn, body) {
    return fetch(SB.url + '/rest/v1/rpc/' + fn, {
      method: 'POST', headers: { apikey: SB.key, 'Content-Type': 'application/json', Authorization: 'Bearer ' + (token() || SB.key) },
      body: JSON.stringify(body || {}),
    }).then(function (r) {
      return r.text().then(function (x) {
        var j = null; try { j = x ? JSON.parse(x) : null; } catch (e) { /* rien */ }
        if (!r.ok) throw new Error((j && (j.message || j.error)) || ('HTTP ' + r.status));
        return j;
      });
    });
  }
  function clone(o) { return JSON.parse(JSON.stringify(o)); }

  // ------------------------------------------------------------ État
  var S = { site: {}, slug: '', pub: null, hasDraft: false, products: [], collections: [] };
  var sel = -1, tab = 'add', device = innerWidth < 900 ? 'phone' : 'desktop', mobileView = 'edit';
  var past = [], future = [], status = 'online', saveTimer = null, frame = null, frameReady = false, typingSnap = null;

  function tplSecs(tp) { return ((tp || tplNow()).sections || DEFAULT).map(function (k) { return { type: k, on: true, data: {} }; }); }
  function secs() { if (!Array.isArray(S.site.sections) || !S.site.sections.length) S.site.sections = tplSecs(); return S.site.sections; }
  function snapshot() { past.push(JSON.stringify(S.site)); if (past.length > 60) past.shift(); future = []; }
  function changed(rerender) {
    sendSite(); setStatus('unsaved'); scheduleSave();
    if (rerender !== false) drawer();
    topbar();
  }
  function change(fn, rerender) { snapshot(); fn(); changed(rerender); }
  function undo() { if (!past.length) return; future.push(JSON.stringify(S.site)); S.site = JSON.parse(past.pop()); sel = Math.min(sel, secs().length - 1); changed(); }
  function redo() { if (!future.length) return; past.push(JSON.stringify(S.site)); S.site = JSON.parse(future.pop()); changed(); }

  function sendSite() { if (frame && frameReady) frame.contentWindow.postMessage({ type: 'lena-site', site: clone(S.site) }, location.origin); }
  function sendBrand() { if (frame && frameReady) frame.contentWindow.postMessage({ type: 'lena-brand', logo: S.logo || null, cover: S.cover || null }, location.origin); }
  function pubUrl(p) { return !p ? '' : /^(blob:|https?:|\/)/.test(p) ? p : SB.url + '/storage/v1/object/public/mk-public/' + p.split('/').map(encodeURIComponent).join('/'); }
  function sendSel() { if (frame && frameReady) frame.contentWindow.postMessage({ type: 'lena-sel', i: sel }, location.origin); }

  function setStatus(s) { status = s; var el = document.getElementById('st-status'); if (el) { el.textContent = t(s); el.className = 'status s-' + s; } }
  function scheduleSave() { if (DEMO) return; clearTimeout(saveTimer); saveTimer = setTimeout(saveDraft, 1200); }
  function saveDraft() {
    clearTimeout(saveTimer);
    if (DEMO) return Promise.resolve(true);
    setStatus('saving');
    return rpc('mk_merchant_site_draft', { p_slug: S.slug, p_site: S.site })
      .then(function () { S.hasDraft = true; setStatus('saved'); return true; })
      .catch(function (e) { setStatus('error'); toast(e.message, true); return false; });
  }
  function publish() {
    if (DEMO) { toast(t('demo')); return; }
    saveDraft().then(function (ok) {
      if (!ok) return;
      return rpc('mk_merchant_site_publish').then(function (r) { S.hasDraft = false; S.pub = r.slug; setStatus('online'); toast(t('published')); topbar(); });
    }).catch(function (e) { toast(e.message, true); });
  }
  window.addEventListener('beforeunload', function (e) { if (status === 'unsaved' || status === 'saving') { saveDraft(); e.preventDefault(); e.returnValue = ''; } });

  function toast(m, err) {
    var d = document.createElement('div'); d.className = 'toast' + (err ? ' err' : ''); d.textContent = m; document.body.appendChild(d);
    setTimeout(function () { d.classList.add('out'); }, 2600); setTimeout(function () { d.remove(); }, 3100);
  }

  // ------------------------------------------------------------ Actions sur les sections
  function addAt(kind, at) {
    change(function () {
      var l = secs(); at = at == null ? (sel >= 0 ? sel + 1 : l.length) : Math.max(0, Math.min(at, l.length));
      var d = {};
      if (kind === 'faq') d.items = [{ q: '', a: '' }];
      if (kind === 'countdown') d.ends_at = new Date(Date.now() + 3 * 864e5).toISOString().slice(0, 10);
      if (kind === 'featured' && S.products[0]) d.product = String(S.products[0].id);
      l.splice(at, 0, { type: kind, on: true, data: d }); sel = at;
    });
    tab = 'props'; drawer(); sendSel(); if (innerWidth < 900) setMobile('edit');
  }
  function act(a, i) {
    var l = secs(); if (!l[i]) return;
    change(function () {
      if (a === 'up' && i > 0) { l.splice(i - 1, 0, l.splice(i, 1)[0]); sel = i - 1; }
      if (a === 'down' && i < l.length - 1) { l.splice(i + 1, 0, l.splice(i, 1)[0]); sel = i + 1; }
      if (a === 'dup') { l.splice(i + 1, 0, clone(l[i])); sel = i + 1; }
      if (a === 'hide') l[i].on = l[i].on === false;
      if (a === 'del') { l.splice(i, 1); sel = -1; if (tab === 'props') tab = 'page'; }
    });
    sendSel();
  }
  function move(from, to) {
    var l = secs(); if (from === to || from + 1 === to) return;
    change(function () { var x = l.splice(from, 1)[0]; if (to > from) to--; l.splice(to, 0, x); sel = to; });
    sendSel();
  }
  function select(i) { sel = i; tab = 'props'; drawer(); sendSel(); if (innerWidth < 900) setMobile('edit'); }

  window.addEventListener('message', function (e) {
    if (e.origin !== location.origin || !e.data) return;
    var m = e.data;
    if (m.type === 'lena-ready') { frameReady = true; sendSite(); sendSel(); if (S.brandTouched) sendBrand(); }
    else if (m.type === 'lena-select') select(m.i);
    else if (m.type === 'lena-act') act(m.act, m.i);
    else if (m.type === 'lena-move') move(m.from, m.to);
    else if (m.type === 'lena-add') addAt(m.kind, m.at);
  });
  document.addEventListener('keydown', function (e) {
    if (!(e.ctrlKey || e.metaKey) || /INPUT|TEXTAREA|SELECT/.test((document.activeElement || {}).tagName || '')) return;
    if (e.key === 'z' && !e.shiftKey) { e.preventDefault(); undo(); }
    if (e.key === 'y' || (e.key === 'z' && e.shiftKey)) { e.preventDefault(); redo(); }
  });

  // ------------------------------------------------------------ Mise en page
  function shell() {
    root.innerHTML =
      '<header id="top"></header>' +
      '<div id="main"><aside id="drawer"></aside><section id="stage"><div id="devices"></div><div id="canvas"><iframe id="frame" title="Aperçu"></iframe></div></section></div>' +
      '<nav id="mnav"><button data-v="edit">' + I('pencil') + t('edit') + '</button><button data-v="preview">' + I('eye') + t('preview') + '</button></nav>';
    frame = document.getElementById('frame');
    frame.src = '/b/' + encodeURIComponent(DEMO ? 'exemple' : S.slug) + '?embed&nobadge' + (DEMO ? '&demo' : '&draft') + (L === 'ar' ? '&lang=ar' : '');
    frame.addEventListener('load', fit);
    Array.prototype.forEach.call(document.querySelectorAll('#mnav button'), function (b) { b.onclick = function () { setMobile(b.getAttribute('data-v')); }; });
    window.addEventListener('resize', fit);
    topbar(); devices(); drawer(); setMobile(mobileView); fit();
    document.documentElement.lang = L; document.documentElement.dir = L === 'ar' ? 'rtl' : 'ltr';
  }
  function setMobile(v) { mobileView = v; root.classList.toggle('m-preview', v === 'preview'); Array.prototype.forEach.call(document.querySelectorAll('#mnav button'), function (b) { b.classList.toggle('on', b.getAttribute('data-v') === v); }); fit(); }

  function topbar() {
    var el = document.getElementById('top'); if (!el) return;
    el.innerHTML =
      '<a class="brand" href="/" title="' + t('app') + '"><span class="logo">L</span><b>LENA</b> Studio</a>' +
      '<span id="st-status" class="status s-' + status + '">' + t(status) + '</span>' +
      (DEMO ? '<span class="demo">' + t('demo') + '</span>' : '') +
      '<span class="sp"></span>' +
      '<div class="modes" role="group"><button data-m="0" class="' + (ADV ? '' : 'on') + '">' + t('simple') + '</button><button data-m="1" class="' + (ADV ? 'on' : '') + '">' + t('advanced') + '</button></div>' +
      '<button class="ic" id="b-undo" title="' + t('undo') + '"' + (past.length ? '' : ' disabled') + '>' + I('undo') + '</button>' +
      '<button class="ic" id="b-redo" title="' + t('redo') + '"' + (future.length ? '' : ' disabled') + '>' + I('redo') + '</button>' +
      '<button class="ic txt" id="b-lang" title="عربي / Français">' + (L === 'ar' ? 'FR' : 'ع') + '</button>' +
      '<button class="ghost" id="b-versions" title="' + t('versions') + '">' + I('history') + '<span class="lb">' + t('versions') + '</span></button>' +
      (S.pub ? '<a class="ghost" target="_blank" rel="noopener" title="' + t('view') + '" href="/b/' + encodeURIComponent(S.pub) + '">' + I('external') + '<span class="lb">' + t('view') + '</span></a>' : '') +
      '<button class="primary" id="b-publish">' + I('rocket') + '<span>' + t('publish') + '</span></button>';
    Array.prototype.forEach.call(el.querySelectorAll('.modes button'), function (b) { b.onclick = function () {
      ADV = b.getAttribute('data-m') === '1'; try { localStorage.setItem('lena_studio_adv', ADV ? '1' : '0'); } catch (e) { /* rien */ }
      topbar(); drawer();
    }; });
    document.getElementById('b-undo').onclick = undo;
    document.getElementById('b-redo').onclick = redo;
    document.getElementById('b-publish').onclick = publish;
    document.getElementById('b-versions').onclick = versions;
    document.getElementById('b-lang').onclick = function () { L = L === 'ar' ? 'fr' : 'ar'; try { localStorage.setItem('lena_studio_lang', L); } catch (e) { /* rien */ } shell(); };
  }

  function devices() {
    var el = document.getElementById('devices');
    el.innerHTML = [['phone', 'phone'], ['tablet', 'tablet'], ['desktop', 'monitor']].map(function (d) {
      return '<button data-d="' + d[0] + '" class="' + (device === d[0] ? 'on' : '') + '" title="' + t(d[0]) + '">' + I(d[1]) + '<span>' + t(d[0]) + '</span></button>';
    }).join('');
    Array.prototype.forEach.call(el.querySelectorAll('button'), function (b) { b.onclick = function () { device = b.getAttribute('data-d'); devices(); fit(); }; });
  }
  function fit() {
    var c = document.getElementById('canvas'); if (!c || !frame) return;
    var w = { phone: 390, tablet: 820, desktop: 1280 }[device];
    var aw = c.clientWidth - 24, ah = c.clientHeight - 24, k = Math.min(1, aw / w);
    frame.style.width = w + 'px'; frame.style.height = Math.max(400, ah / k) + 'px';
    frame.style.transform = 'scale(' + k + ')';
    frame.style.marginInlineStart = Math.max(0, (aw - w * k) / 2) + 'px';
    c.classList.toggle('framed', device !== 'desktop');
  }

  // ------------------------------------------------------------ Panneau latéral
  // Redessine le panneau en gardant la position de défilement
  function redrawKeep() { var p = document.querySelector('#drawer .pane'), y = p ? p.scrollTop : 0; drawer(); var n = document.querySelector('#drawer .pane'); if (n) n.scrollTop = y; }
  function drawer() {
    var el = document.getElementById('drawer'); if (!el) return;
    if (tab === 'props' && !secs()[sel]) tab = 'page';
    if (tab === 'products' && !PR) tab = 'page';
    var tabs = tab === 'props' ? '' : '<div class="tabs' + (PR ? ' t5' : '') + '">' + ['add', 'page', 'style', 'products', 'settings'].filter(function (k) { return k !== 'products' || PR; }).map(function (k) {
      return '<button data-t="' + k + '" class="' + (tab === k ? 'on' : '') + '">' + I({ add: 'plusBox', page: 'layers', style: 'brush', products: 'bag', settings: 'sliders' }[k]) + '<span>' + t(k) + '</span></button>';
    }).join('') + '</div>';
    el.innerHTML = tabs + '<div class="pane">' + ({ add: paneAdd, page: panePage, style: paneStyle, settings: paneSettings, props: paneProps, products: function () { return PR.pane(); } }[tab])() + '</div>';
    Array.prototype.forEach.call(el.querySelectorAll('.tabs button'), function (b) { b.onclick = function () { tab = b.getAttribute('data-t'); if (tab !== 'props') { sel = -1; sendSel(); } drawer(); }; });
    ({ add: bindAdd, page: bindPage, style: bindStyle, settings: bindSettings, props: bindProps, products: function (e) { PR.bind(e); } }[tab])(el);
    bindBrand(el);
  }
  var tplNow = function () { return TPL.filter(function (x) { return x.id === S.site.template; })[0] || TPL[0] || {}; };
  function landingNote() { return tplNow().layout === 'landing' ? '<p class="warn">' + t('landingNote') + '</p>' : ''; }

  function paneAdd() {
    return '<p class="hint">' + t('addHint') + '</p>' + landingNote() + FAM.map(function (f) {
      return '<h4 class="fam">' + t('fam_' + f[0]) + '</h4><div class="palette">' + f[1].map(function (k) {
        var x = ty(k);
        return '<div class="pal" draggable="true" data-k="' + k + '"><span class="em">' + I(x[1]) + '</span><span class="pt"><b>' + esc(tname(k)) + '</b><small>' + esc(tdesc(k)) + '</small></span><span class="pl">' + I('add') + '</span></div>';
      }).join('') + '</div>';
    }).join('');
  }
  function bindAdd(el) {
    Array.prototype.forEach.call(el.querySelectorAll('.pal'), function (p) {
      p.onclick = function () { addAt(p.getAttribute('data-k')); };
      p.addEventListener('dragstart', function (e) { e.dataTransfer.effectAllowed = 'copy'; e.dataTransfer.setData('text/plain', 'lena-add:' + p.getAttribute('data-k')); });
    });
  }

  function panePage() {
    return '<p class="hint">' + t('pageHint') + '</p>' + landingNote() + '<ol class="list">' + secs().map(function (s, i) {
      return '<li draggable="true" data-i="' + i + '" class="' + (s.on === false ? 'off ' : '') + (i === sel ? 'sel' : '') + '">' +
        '<span class="grip">' + I('grip') + '</span><span class="em">' + I(ty(s.type)[1]) + '</span><span class="nm">' + esc(tname(s.type)) +
        (s.on === false ? ' <i>(' + t('hidden') + ')</i>' : '') + '<small>' + esc(summary(s)) + '</small></span>' +
        '<button data-a="hide" title="' + t(s.on === false ? 'showS' : 'hide') + '">' + I(s.on === false ? 'eyeOff' : 'eye') + '</button></li>';
    }).join('') + '</ol>';
  }
  function summary(s) {
    var d = s.data || {};
    if (s.type === 'hero') return S.site.title || '';
    if (s.type === 'featured') { var p = S.products.filter(function (x) { return String(x.id) === String(d.product); })[0]; return p ? p.name : ''; }
    if (s.type === 'faq') return (d.items || []).length + ' ' + t('q').toLowerCase();
    return d.title || d.body || d.url || '';
  }
  function bindPage(el) {
    var from = null;
    Array.prototype.forEach.call(el.querySelectorAll('.list li'), function (li) {
      var i = Number(li.getAttribute('data-i'));
      li.onclick = function (e) { if (e.target.closest('button')) { act('hide', i); return; } select(i); };
      li.addEventListener('dragstart', function (e) { from = i; e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', 'lena-move:' + i); li.classList.add('drag'); });
      li.addEventListener('dragend', function () { li.classList.remove('drag'); });
      li.addEventListener('dragover', function (e) {
        e.preventDefault(); var r = li.getBoundingClientRect(), bottom = e.clientY > r.top + r.height / 2;
        li.classList.toggle('ov-b', bottom); li.classList.toggle('ov-t', !bottom);
      });
      li.addEventListener('dragleave', function () { li.classList.remove('ov-b', 'ov-t'); });
      li.addEventListener('drop', function (e) {
        e.preventDefault(); var bottom = li.classList.contains('ov-b'); li.classList.remove('ov-b', 'ov-t');
        var data = e.dataTransfer.getData('text/plain') || '';
        if (data.indexOf('lena-add:') === 0) addAt(data.slice(9), i + (bottom ? 1 : 0));
        else if (from !== null) move(from, i + (bottom ? 1 : 0));
        from = null;
      });
    });
  }

  // ---- Style : modèle + réglages avancés (tout se voit en direct dans l'aperçu)
  var OPT = {
    layout: [['grid2', 'lGrid', 'Grille', 'شبكة'], ['grid3', 'lGrid3', 'Grille serrée', 'شبكة صغيرة'], ['masonry', 'lMasonry', 'Mosaïque', 'فسيفساء'], ['list', 'lList', 'Liste', 'قائمة'],
      ['compact', 'lCompact', 'Compact', 'مضغوط'], ['magazine', 'lMagazine', 'Magazine', 'مجلّة'], ['catalog', 'lCatalog', 'Catalogue', 'كاتالوغ'], ['carousel', 'lCarousel', 'Carrousel', 'دوّار'], ['alternate', 'lAlternate', 'Alterné', 'متناوب']],
    hero: [['slider', 'Diaporama', 'صور تتبدّل'], ['cover', 'Photo plein écran', 'تصويرة كبيرة'], ['gradient', 'Dégradé animé', 'ألوان تتحرّك'], ['split', 'Texte + photo', 'نص وتصويرة'],
      ['centered', 'Logo centré', 'لوغو في الوسط'], ['banner', 'Bandeau coloré', 'شريط ملوّن'], ['minimal', 'Minimal', 'بسيط'], ['none', 'Aucune', 'بلاش']],
    hero_h: [['sm', 'S'], ['md', 'M'], ['lg', 'L'], ['xl', 'XL']],
    hero_align: [['start', 'alignStart', 'À gauche', 'على جنب'], ['center', 'alignCenter', 'Centré', 'في الوسط']],
    header: [['store', 'Boutique + menu', 'حانوت + قائمة'], ['classic', 'Classique', 'كلاسيك'], ['center', 'Centré', 'في الوسط'], ['minimal', 'Minimal', 'بسيط'], ['color', 'Couleur', 'ملوّن'], ['dark', 'Noir', 'أسود']],
    footer: [['simple', 'Simple', 'بسيط'], ['big', 'Complet', 'كامل']],
    card: [['pro', 'Pro (2 photos)', 'برو (تصويرتين)'], ['classic', 'Classique', 'كلاسيك'], ['minimal', 'Épuré', 'بلا إطار'], ['shadow', 'Ombre', 'بظلّ'], ['outline', 'Contour', 'بإطار'], ['overlay', 'Texte sur photo', 'نص على التصويرة'], ['glass', 'Verre', 'زجاج']],
    ratio: [['square', 'rSquare', 'Carré', 'مربّع'], ['portrait', 'rPortrait', 'Portrait', 'طولي'], ['landscape', 'rLandscape', 'Paysage', 'عرضي']],
    price: [['plain', 'Simple', 'عادي'], ['tag', 'Étiquette', 'إتيكات']],
    btn: [['rounded', 'Arrondi', 'مدوّر'], ['pill', 'Pilule', 'كبسولة'], ['square', 'Carré', 'مربّع'], ['outline', 'Contour', 'بإطار']],
    space: [['compact', 'Serré', 'قريب'], ['normal', 'Normal', 'عادي'], ['airy', 'Aéré', 'واسع']],
    shadow: [['none', 'Aucune', 'بلاش'], ['soft', 'Douce', 'خفيف'], ['strong', 'Forte', 'قوي']],
    bgfx: [['none', 'Uni', 'لون واحد'], ['gradient', 'Dégradé', 'تدرّج'], ['waves', 'Halo', 'هالة'], ['dots', 'Points', 'نقاط'], ['grid', 'Quadrillage', 'مربّعات']],
    titles: [['plain', 'Simple', 'عادي'], ['line', 'Avec trait', 'بخطّ'], ['center', 'Centré', 'في الوسط'], ['badge', 'Étiquette', 'إتيكات'], ['caps', 'Majuscules', 'كبار']],
    mode: [['light', 'sun', 'Clair', 'فاتح'], ['dark', 'moon', 'Sombre', 'داكن']],
    mcols: [['1', '1'], ['2', '2']],
  };
  var DEF = { layout: 'grid2', hero: 'cover', hero_h: 'md', hero_align: 'start', header: 'classic', card: 'classic', ratio: 'square', price: 'plain', btn: 'rounded',
    space: 'normal', shadow: 'none', footer: 'simple', bgfx: 'none', titles: 'plain', cols: 4, mcols: 2, scale: 100, anim: true, marquee: false, quick_add: false, sticky_buy: false };
  function th(k) {
    var mine = S.site.theme || {}, base = tplNow().theme || {}, tp = tplNow();
    if (mine[k] != null) return mine[k];
    if (base[k] != null) return base[k];
    if (k === 'hero') return tp.hero || DEF.hero;
    if (k === 'layout') return tp.layout === 'landing' ? 'grid2' : (tp.layout || DEF.layout);
    if (k === 'radius') return tp.radius;
    if (k === 'mode') return tp.dark ? 'dark' : 'light';
    if (k === 'hfont') return tp.hfont || S.site.font || tp.font;
    return DEF[k];
  }
  function lbl(o) { return o.length >= 4 ? (L === 'ar' ? o[3] : o[2]) : (L === 'ar' ? (o[2] || o[1]) : o[1]); }
  function seg(key, cls) {
    var cur = String(th(key));
    return '<div class="segs ' + (cls || '') + '">' + OPT[key].map(function (o) {
      return '<button data-th="' + key + '" data-v="' + o[0] + '" class="' + (String(o[0]) === cur ? 'on' : '') + '">' + (o.length >= 4 ? I(o[1]) : '') + esc(lbl(o)) + '</button>';
    }).join('') + '</div>';
  }
  function row(label, inner) { return '<div class="ctl"><span>' + label + '</span>' + inner + '</div>'; }
  function range(key, min, max, step, suffix) {
    var v = Number(th(key)); return '<div class="rng"><input type="range" data-thr="' + key + '" min="' + min + '" max="' + max + '" step="' + step + '" value="' + v + '"><b>' + v + (suffix || '') + '</b></div>';
  }
  function color(key, label, fallback) {
    var mine = (S.site.theme || {})[key];
    return '<label class="row">' + label + '<span class="cpick"><input type="color" data-thc="' + key + '" value="' + (mine || fallback) + '">' +
      (mine ? '<button class="link" data-thx="' + key + '">' + t('auto') + '</button>' : '<small>' + t('auto') + '</small>') + '</span></label>';
  }
  function sw(key, label) { return '<label class="sw"><input type="checkbox" data-thb="' + key + '"' + (th(key) ? ' checked' : '') + '><span></span>' + label + '</label>'; }
  function fontSel(attr, cur) {
    return '<select class="fsel" ' + attr + '>' + FONTS.map(function (f) { return '<option' + (f === cur ? ' selected' : '') + ' style="font-family:\'' + esc(f) + '\'">' + esc(f) + '</option>'; }).join('') + '</select>';
  }
  function group(id, title, body, open) { return '<details class="grp" data-g="' + id + '"' + (open || openGroups[id] ? ' open' : '') + '><summary>' + title + '</summary><div class="gb">' + body + '</div></details>'; }
  var openGroups = { tpl: true };
  var tplCat = 'all';

  function paneStyle() {
    var cur = tplNow();
    // Modèles : filtres par catégorie, grande vignette nette, phrase « pour qui », aperçu en vrai dans un nouvel onglet
    var CATS = window.LENA_TPL_CATS || [], INFO = window.LENA_TPL_INFO || {};
    var list = TPL.slice().sort(function (a, b) { return (b.pro ? 1 : 0) - (a.pro ? 1 : 0); })
      .filter(function (x) { return tplCat === 'all' || (tplCat === 'pro' ? x.pro : (INFO[x.id] || {}).cat === tplCat); });
    var chips = CATS.length ? '<div class="tcats">' + CATS.filter(function (c) { return c.id === 'all' || c.id === 'pro' || TPL.some(function (x) { return (INFO[x.id] || {}).cat === c.id; }); })
      .map(function (c) { return '<button class="' + (c.id === tplCat ? 'on' : '') + '" data-tcat="' + c.id + '">' + esc(L === 'ar' ? c.ar : c.fr) + '</button>'; }).join('') + '</div>' : '';
    var tpls = chips + '<div class="tpls">' + list.map(function (x) {
      var inf = INFO[x.id] || {}, on = x.id === cur.id;
      return '<div class="tplw"><button class="tpl' + (on ? ' on' : '') + '" data-id="' + x.id + '" aria-pressed="' + on + '"><span class="th" style="background:url(/b/thumbs/' + x.id + '-pc' + (L === 'ar' ? '-ar' : '') + '.jpg) center top/cover,url(/b/thumbs/' + x.id + (L === 'ar' ? '-ar' : '') + '.jpg) center top/cover,' + x.bg + '">' +
        (x.pro ? '<em class="pro">PRO</em>' : '') + (on ? '<em class="ok">' + I('check') + '</em>' : '') + '</span>' +
        '<span class="tn"><b>' + esc(L === 'ar' ? x.ar : x.fr) + '</b><span class="dots"><i style="background:' + x.color + '"></i><i style="background:' + x.accent + '"></i></span></span>' +
        '<small>' + esc(L === 'ar' ? inf.ar || '' : inf.fr || '') + '</small></button>' +
        '<a class="tpv" href="/b/exemple?demo&nobadge&t=' + encodeURIComponent(x.id) + '&lang=' + L + '" target="_blank" rel="noopener" title="' + esc(t('tplSee')) + '" aria-label="' + esc(t('tplSee')) + '">' + I('eye') + '</a></div>';
    }).join('') + '</div>' + (cur.sections ? '<button class="ghost wide" id="tpl-secs">' + I('download') + t('useSecs') + '</button>' : '');
    var landing = cur.layout === 'landing';
    if (!ADV) {
      return '<p class="note">' + I('sparkle') + t('advNote') + '</p>' + brandCard() + group('tpl', t('template') + ' · ' + esc(L === 'ar' ? cur.ar : cur.fr), tpls, true) +
        '<div class="card">' +
        '<label class="row">' + t('main') + '<input type="color" id="c-color" value="' + (S.site.color || cur.color) + '"></label>' +
        '<label class="row">' + t('accent') + '<input type="color" id="c-accent" value="' + (S.site.accent || cur.accent) + '"></label>' +
        row(t('mode'), seg('mode', 'icons')) + row(t('bfont'), fontSel('data-bf', S.site.font || cur.font)) +
        (landing ? '' : row(t('layout'), seg('layout', 'icons lay5'))) +
        '<button class="link" id="c-reset">' + t('reset') + '</button></div>' +
        '<button class="ghost wide" id="go-adv">' + I('sliders') + t('moreSettings') + '</button>' +
        '<button class="ghost wide" id="th-reset">' + I('reset') + t('resetTheme') + '</button>';
    }
    return brandCard() + group('tpl', t('template') + ' · ' + esc(L === 'ar' ? cur.ar : cur.fr), tpls) +
      group('colors', t('g_colors'),
        '<label class="row">' + t('main') + '<input type="color" id="c-color" value="' + (S.site.color || cur.color) + '"></label>' +
        '<label class="row">' + t('accent') + '<input type="color" id="c-accent" value="' + (S.site.accent || cur.accent) + '"></label>' +
        row(t('mode'), seg('mode', 'icons')) +
        color('bg', t('bgc'), cur.bg) + color('surface', t('surfc'), cur.surface) + color('text', t('textc'), cur.text) +
        '<button class="link" id="c-reset">' + t('reset') + '</button>') +
      group('type', t('g_type'), row(t('hfont'), fontSel('data-hf', th('hfont'))) + row(t('bfont'), fontSel('data-bf', S.site.font || cur.font)) + row(t('size'), range('scale', 85, 125, 5, '%'))) +
      (landing ? '' : group('layout', t('g_layout'),
        '<div class="lays">' + OPT.layout.map(function (o) { return '<button data-th="layout" data-v="' + o[0] + '" class="' + (th('layout') === o[0] ? 'on' : '') + '">' + I(o[1]) + esc(lbl(o)) + '</button>'; }).join('') + '</div>' +
        row(t('cols'), range('cols', 2, 6, 1, '')) + row(t('mcols'), seg('mcols')) + row(t('ratio'), seg('ratio')) + row(t('card'), seg('card', 'wrap2')) + row(t('price'), seg('price')) + sw('quick_add', t('quick')) + sw('sticky_buy', t('sticky')))) +
      (landing ? '' : group('hero', t('g_hero'), row(t('heroStyle'), seg('hero', 'wrap2')) + row(t('heroH'), seg('hero_h')) + row(t('heroAlign'), seg('hero_align', 'icons')))) +
      group('header', t('g_header'), row(t('header'), seg('header', 'wrap2')) + sw('marquee', t('marquee')) + row(t('footer'), seg('footer'))) +
      group('btn', t('g_btn'), row(t('btnShape'), seg('btn', 'wrap2')) + row(t('radius'), range('radius', 0, 40, 2, 'px'))) +
      group('mood', t('g_mood'), row(t('space'), seg('space')) + row(t('shadow'), seg('shadow')) + row(t('bgfx'), seg('bgfx', 'wrap2')) + row(t('titles'), seg('titles', 'wrap2')) + sw('anim', t('anim'))) +
      '<button class="ghost wide" id="th-reset">' + I('reset') + t('resetTheme') + '</button>';
  }
  function setTh(k, v) { change(function () { S.site.theme = S.site.theme || {}; S.site.theme[k] = v; }); }
  function bindStyle(el) {
    Array.prototype.forEach.call(el.querySelectorAll('details.grp'), function (d) { d.addEventListener('toggle', function () { openGroups[d.getAttribute('data-g')] = d.open; }); });
    Array.prototype.forEach.call(el.querySelectorAll('.tpl'), function (b) { b.onclick = function () { change(function () {
      var untouched = JSON.stringify((S.site.sections || []).map(function (x) { return x.type; })) === JSON.stringify(tplSecs().map(function (x) { return x.type; }));
      S.site.template = b.getAttribute('data-id'); delete S.site.color; delete S.site.accent; delete S.site.font; delete S.site.theme;
      if (untouched || !S.site.sections) S.site.sections = tplSecs();
    }); }; });
    Array.prototype.forEach.call(el.querySelectorAll('[data-tcat]'), function (b) { b.onclick = function () { tplCat = b.getAttribute('data-tcat'); redrawKeep(); }; });
    var ps = el.querySelector('#tpl-secs'); if (ps) ps.onclick = function () { change(function () { S.site.sections = tplSecs(); }); sel = -1; };
    ['color', 'accent'].forEach(function (k) {
      var i = el.querySelector('#c-' + k);
      i.addEventListener('focus', function () { typingSnap = JSON.stringify(S.site); });
      i.addEventListener('input', function () { S.site[k] = i.value; sendSite(); setStatus('unsaved'); scheduleSave(); });
      i.addEventListener('change', function () { if (typingSnap) { past.push(typingSnap); future = []; typingSnap = null; topbar(); } });
    });
    el.querySelector('#c-reset').onclick = function () { change(function () { delete S.site.color; delete S.site.accent; if (S.site.theme) { delete S.site.theme.bg; delete S.site.theme.surface; delete S.site.theme.text; } }); };
    Array.prototype.forEach.call(el.querySelectorAll('[data-th]'), function (b) {
      b.onclick = function () { var k = b.getAttribute('data-th'), v = b.getAttribute('data-v'); setTh(k, k === 'mcols' ? Number(v) : v); };
    });
    Array.prototype.forEach.call(el.querySelectorAll('[data-thr]'), function (i) {
      var k = i.getAttribute('data-thr');
      i.addEventListener('pointerdown', function () { typingSnap = JSON.stringify(S.site); });
      i.addEventListener('input', function () { S.site.theme = S.site.theme || {}; S.site.theme[k] = Number(i.value); i.nextElementSibling.textContent = i.value + (k === 'scale' ? '%' : k === 'radius' ? 'px' : ''); sendSite(); setStatus('unsaved'); scheduleSave(); });
      i.addEventListener('change', function () { if (typingSnap) { past.push(typingSnap); future = []; typingSnap = null; topbar(); } });
    });
    Array.prototype.forEach.call(el.querySelectorAll('[data-thc]'), function (i) {
      var k = i.getAttribute('data-thc');
      i.addEventListener('focus', function () { typingSnap = JSON.stringify(S.site); });
      i.addEventListener('input', function () { S.site.theme = S.site.theme || {}; S.site.theme[k] = i.value; sendSite(); setStatus('unsaved'); scheduleSave(); });
      i.addEventListener('change', function () { if (typingSnap) { past.push(typingSnap); future = []; typingSnap = null; } drawer(); topbar(); });
    });
    Array.prototype.forEach.call(el.querySelectorAll('[data-thx]'), function (b) { b.onclick = function (e) { e.preventDefault(); change(function () { delete S.site.theme[b.getAttribute('data-thx')]; }); }; });
    Array.prototype.forEach.call(el.querySelectorAll('[data-thb]'), function (i) { i.onchange = function () { setTh(i.getAttribute('data-thb'), i.checked); }; });
    var hf = el.querySelector('[data-hf]'); if (hf) hf.onchange = function () { setTh('hfont', hf.value); };
    var bf = el.querySelector('[data-bf]'); if (bf) bf.onchange = function () { change(function () { S.site.font = bf.value; }); };
    el.querySelector('#th-reset').onclick = function () { change(function () { delete S.site.theme; }); };
    var ga = el.querySelector('#go-adv'); if (ga) ga.onclick = function () { ADV = true; try { localStorage.setItem('lena_studio_adv', '1'); } catch (e) { /* rien */ } topbar(); drawer(); };
  }

  // Champs texte : modification en direct sans redessiner le panneau (le curseur reste en place)
  function field(path, label, opt) {
    opt = opt || {};
    var v = get(path);
    var input = opt.area ? '<textarea data-p="' + path + '" rows="' + (opt.rows || 4) + '" maxlength="' + (opt.max || 1500) + '"' + (opt.ph ? ' placeholder="' + esc(opt.ph) + '"' : '') + '>' + esc(v) + '</textarea>'
      : '<input data-p="' + path + '" type="' + (opt.type || 'text') + '" value="' + esc(v) + '" maxlength="' + (opt.max || 200) + '"' + (opt.ph ? ' placeholder="' + esc(opt.ph) + '"' : '') + '>';
    return '<label class="f"><span>' + label + '</span>' + input + '</label>';
  }
  function toggle(key, label) {
    return '<label class="sw"><input type="checkbox" data-k="' + key + '"' + (S.site[key] === false ? '' : ' checked') + '><span></span>' + label + '</label>';
  }
  function get(path) {
    var p = path.split('.'), o = p[0] === 's' ? S.site : (secs()[sel] || {}).data || {};
    for (var i = 1; i < p.length; i++) { if (o == null) return ''; o = o[p[i]]; }
    return o == null ? '' : o;
  }
  function set(path, v) {
    var p = path.split('.'), o = p[0] === 's' ? S.site : secs()[sel].data;
    for (var i = 1; i < p.length - 1; i++) { if (o[p[i]] == null) o[p[i]] = /^\d+$/.test(p[i + 1]) ? [] : {}; o = o[p[i]]; }
    var k = p[p.length - 1];
    if (v === '' || v == null) delete o[k]; else o[k] = v;
  }
  function bindFields(el) {
    Array.prototype.forEach.call(el.querySelectorAll('[data-p]'), function (i) {
      i.addEventListener('focus', function () { typingSnap = JSON.stringify(S.site); });
      i.addEventListener('input', function () { set(i.getAttribute('data-p'), i.value.trim() === '' ? '' : i.value); sendSite(); setStatus('unsaved'); scheduleSave(); });
      i.addEventListener('blur', function () { if (typingSnap && typingSnap !== JSON.stringify(S.site)) { past.push(typingSnap); future = []; topbar(); } typingSnap = null; });
    });
    Array.prototype.forEach.call(el.querySelectorAll('[data-k]'), function (i) {
      if (i.tagName !== 'INPUT' || i.type !== 'checkbox') return;
      i.onchange = function () { change(function () { S.site[i.getAttribute('data-k')] = i.checked; }, false); };
    });
  }

  function paneSettings() {
    return brandCard() + socialCard() + widgetCard() + '<button class="ai wide" id="ai-site">' + I('sparkle') + t('ai') + '</button>' +
      '<h4>' + t('link') + '</h4>' + field('s._slug', '', { ph: 'boutique-amel' }).replace('data-p="s._slug" type="text" value=""', 'data-slug="1" type="text" value="' + esc(S.slug) + '"') +
      '<p class="hint small">lena.tn/b/<b>' + esc(S.slug) + '</b></p>' +
      field('s.title', t('title')) + field('s.subtitle', t('subtitle')) + field('s.announce', t('announce')) + field('s.button', t('button'), { max: 40 }) +
      field('s.whatsapp', t('whatsapp'), { type: 'tel', ph: '2X XXX XXX', max: 20 }) +
      field('s.about', t('about'), { area: true, max: 800 }) +
      '<h4>' + t('blocks') + '</h4>' + ['show_search', 'show_categories', 'show_reviews', 'show_socials', 'show_whatsapp'].map(function (k) { return toggle(k, t(k)); }).join('') +
      (ADV ? '' : '<p class="note">' + I('sliders') + t('advNote') + '</p>') +
      (!ADV ? '' : '<h4>' + t('pixels') + '</h4>' + field('s.pixel_meta', 'Meta Pixel ID', { ph: '1234567890', max: 20 }) + field('s.pixel_tiktok', 'TikTok Pixel ID', { ph: 'C1ABCDEF23', max: 30 }));
  }
  function bindSettings(el) {
    bindFields(el); bindSocials(el); bindWidget(el);
    if (Q.get('focus') === 'socials' && !bindSettings.done) { bindSettings.done = true; var so = el.querySelector('#socials'); if (so) setTimeout(function () { so.scrollIntoView({ behavior: 'smooth', block: 'start' }); var f = so.querySelector('input'); if (f) f.focus(); }, 300); }
    var ai = el.querySelector('#ai-site'); if (ai) ai.onclick = aiSite;
    var sl = el.querySelector('[data-slug]');
    if (sl) sl.addEventListener('change', function () {
      var v = sl.value.trim().toLowerCase().replace(/[^a-z0-9-]/g, '-').replace(/-+/g, '-').replace(/^-|-$/g, '');
      if (!v || v === S.slug) { sl.value = S.slug; return; }
      var old = S.slug; S.slug = v;
      saveDraft().then(function (ok) { if (!ok) { S.slug = old; sl.value = old; } else drawer(); });
    });
  }

  function paneProps() {
    var s = secs()[sel], d = s.data || (s.data = {}), h = '';
    h += '<div class="ph"><button class="back" id="p-back">' + I('back', 'flip') + t('back') + '</button><b>' + I(ty(s.type)[1]) + esc(tname(s.type)) + '</b></div>';
    h += '<div class="pact"><button data-a="up" title="↑">' + I('up') + '</button><button data-a="down" title="↓">' + I('down') + '</button><button data-a="dup">' + I('copy') + t('dup') + '</button><button data-a="hide">' + I(s.on === false ? 'eye' : 'eyeOff') + (s.on === false ? t('showS') : t('hide')) + '</button><button data-a="del" class="danger">' + I('trash') + t('del') + '</button></div>';
    switch (s.type) {
      case 'hero': h += '<p class="hint">' + t('heroNote') + '</p>' + brandCard() + field('s.title', t('title')) + field('s.subtitle', t('subtitle')) + field('s.announce', t('announce')) + field('s.button', t('button'), { max: 40 }); break;
      case 'trust': h += '<p class="hint">' + t('trustNote') + '</p>'; break;
      case 'about': h += field('s.about', t('about'), { area: true, max: 800 }) + toggle('show_reviews', t('show_reviews')) + toggle('show_socials', t('show_socials')); break;
      case 'products': h += field('d.title', t('title')) + toggle('show_search', t('show_search')) + toggle('show_categories', t('show_categories')); break;
      case 'collections': h += field('d.title', t('title')); break;
      case 'featured':
        h += '<label class="f"><span>' + t('product') + '</span><select data-sel="product"><option value="">—</option>' + S.products.map(function (p) {
          return '<option value="' + esc(p.id) + '"' + (String(p.id) === String(d.product) ? ' selected' : '') + '>' + esc(p.name) + '</option>';
        }).join('') + '</select></label>' + field('d.title', t('label')) + field('d.body', t('body'), { area: true, rows: 3 });
        break;
      case 'banner':
        h += imageField(d) + field('d.title', t('title')) + field('d.body', t('body'), { area: true, rows: 2 }) + field('d.button', t('button'), { max: 40 }) + field('d.link', t('linkBtn'), { type: 'url' });
        break;
      case 'countdown': h += field('d.title', t('title')) + field('d.body', t('body'), { area: true, rows: 2 }) + field('d.ends_at', t('ends'), { type: 'date' }); break;
      case 'text':
        h += field('d.title', t('title')) + field('d.body', t('body'), { area: true, rows: 7 }) +
          '<div class="seg"><span>' + t('align') + '</span><button data-al="left" class="' + (d.align !== 'center' ? 'on' : '') + '">' + t('left') + '</button><button data-al="center" class="' + (d.align === 'center' ? 'on' : '') + '">' + t('center') + '</button></div>';
        break;
      case 'video': h += field('d.title', t('title')) + field('d.url', t('video'), { type: 'url', ph: 'https://youtu.be/…' }); break;
      case 'slides':
        h += '<p class="hint">' + t('slidesNote') + '</p>' + field('d.title', t('label')) + field('d.button', t('button'), { max: 40 }) +
          '<label class="f"><span>' + t('source') + '</span><select data-sel="collection"><option value="">' + t('allProducts') + '</option>' + S.collections.map(function (c) {
            return '<option value="' + esc(c.id) + '"' + (String(c.id) === String(d.collection) ? ' selected' : '') + '>' + esc(c.name) + '</option>'; }).join('') + '</select></label>';
        break;
      case 'features': h += '<p class="hint">' + t('featNote') + '</p>'; break;
      case 'cats': h += field('d.title', t('title')) + '<p class="hint">' + t('catsNote') + '</p>'; break;
      case 'tabs': h += field('d.title', t('title')) + field('d.limit', t('limit'), { type: 'number', ph: '8' }); break;
      case 'deal':
        h += '<label class="f"><span>' + t('product') + '</span><select data-sel="product"><option value="">' + t('autoPromo') + '</option>' + S.products.map(function (p) {
          return '<option value="' + esc(p.id) + '"' + (String(p.id) === String(d.product) ? ' selected' : '') + '>' + esc(p.name) + '</option>'; }).join('') + '</select></label>' +
          field('d.title', t('label')) + field('d.body', t('body'), { area: true, rows: 2 }) + field('d.ends_at', t('ends'), { type: 'date' });
        break;
      case 'reviews': h += field('d.title', t('title')) + '<p class="hint">' + t('revNote') + '</p>'; break;
      case 'hours': h += field('d.title', t('title')) + field('d.body', t('body'), { area: true, rows: 3, ph: t('hoursPh') }); break;
      case 'product_hero': h += '<label class="f"><span>' + t('product') + '</span><select data-sel="product"><option value="">' + t('firstProduct') + '</option>' + S.products.map(function (p) {
          return '<option value="' + esc(p.id) + '"' + (String(p.id) === String(d.product) ? ' selected' : '') + '>' + esc(p.name) + '</option>'; }).join('') + '</select></label>' + field('d.title', t('label')) + field('d.body', t('body'), { area: true, rows: 3 }) + field('d.button', t('button'), { max: 40 }); break;
      case 'benefits': h += field('d.title', t('title')) + field('d.body', t('body'), { area: true, rows: 5 }) + '<p class="hint">' + t('benNote') + '</p>'; break;
      case 'specs': h += '<label class="f"><span>' + t('product') + '</span><select data-sel="product"><option value="">' + t('firstProduct') + '</option>' + S.products.map(function (p) {
          return '<option value="' + esc(p.id) + '"' + (String(p.id) === String(d.product) ? ' selected' : '') + '>' + esc(p.name) + '</option>'; }).join('') + '</select></label>' + field('d.title', t('title')) + '<p class="hint">' + t('specsNote') + '</p>'; break;
      case 'gallery': h += field('d.title', t('title')); break;
      case 'newsletter': h += field('d.title', t('title')) + field('d.body', t('body'), { area: true, rows: 2 }) + field('d.button', t('button'), { max: 40 }) + '<p class="hint">' + t('newsNote') + '</p>'; break;
      case 'faq':
        h += field('d.title', t('title')) + (d.items || []).map(function (it, i) {
          return '<div class="qa">' + field('d.items.' + i + '.q', t('q')) + field('d.items.' + i + '.a', t('a'), { area: true, rows: 2, max: 800 }) + '<button class="link danger" data-rq="' + i + '">' + I('trash') + ' ' + t('remove') + '</button></div>';
        }).join('') + ((d.items || []).length < 12 ? '<button class="ghost wide" id="addq">' + I('add') + ' ' + t('addQ') + '</button>' : '');
        break;
    }
    return h;
  }
  function imageField(d) {
    var url = d.image ? SB.url + '/storage/v1/object/public/mk-public/' + d.image.split('/').map(encodeURIComponent).join('/') : '';
    return '<div class="img">' + (url ? '<img src="' + esc(url) + '" alt="">' : '<div class="noimg">' + I('image') + '</div>') +
      '<div><label class="ghost"><input type="file" accept="image/*" id="up" hidden>' + t('upload') + '</label>' +
      (d.image ? ' <button class="link danger" id="rmimg">' + t('remove') + '</button>' : '') + '</div></div>';
  }
  function bindProps(el) {
    bindFields(el);
    el.querySelector('#p-back').onclick = function () { sel = -1; tab = 'page'; drawer(); sendSel(); };
    Array.prototype.forEach.call(el.querySelectorAll('.pact button'), function (b) { b.onclick = function () { act(b.getAttribute('data-a'), sel); }; });
    var s = secs()[sel];
    var ps = el.querySelector('[data-sel=product]'); if (ps) ps.onchange = function () { change(function () { if (ps.value) s.data.product = ps.value; else delete s.data.product; }, false); };
    var cs = el.querySelector('[data-sel=collection]'); if (cs) cs.onchange = function () { change(function () { if (cs.value) s.data.collection = cs.value; else delete s.data.collection; }, false); };
    Array.prototype.forEach.call(el.querySelectorAll('[data-al]'), function (b) { b.onclick = function () { change(function () { s.data.align = b.getAttribute('data-al'); }); }; });
    var aq = el.querySelector('#addq'); if (aq) aq.onclick = function () { change(function () { (s.data.items = s.data.items || []).push({ q: '', a: '' }); }); };
    Array.prototype.forEach.call(el.querySelectorAll('[data-rq]'), function (b) { b.onclick = function () { change(function () { s.data.items.splice(Number(b.getAttribute('data-rq')), 1); }); }; });
    var rm = el.querySelector('#rmimg'); if (rm) rm.onclick = function () { change(function () { delete s.data.image; }); };
    var up = el.querySelector('#up'); if (up) up.onchange = function () { if (up.files[0]) upload(up.files[0]).then(function (p) { if (p) change(function () { s.data.image = p; }); }); };
  }
  // Les photos du téléphone sont souvent très lourdes : on les réduit avant l'envoi (plus rapide, moins de data).
  function shrink(file, max, png) {
    if (!/^image\//.test(file.type || '') || /gif|svg/.test(file.type)) return Promise.resolve(file);
    var load = window.createImageBitmap ? createImageBitmap(file) : new Promise(function (ok, ko) { var im = new Image(); im.onload = function () { ok(im); }; im.onerror = ko; im.src = URL.createObjectURL(file); });
    return load.then(function (im) {
      var w = im.width, h = im.height, k = Math.min(1, max / Math.max(w, h));
      if (k === 1 && file.size < 900 * 1024) return file;
      var c = document.createElement('canvas'); c.width = Math.round(w * k); c.height = Math.round(h * k);
      var g = c.getContext('2d'); if (!png) { g.fillStyle = '#fff'; g.fillRect(0, 0, c.width, c.height); }
      g.drawImage(im, 0, 0, c.width, c.height);
      return new Promise(function (ok) { c.toBlob(function (b) { ok(b ? new File([b], png ? 'image.png' : 'image.jpg', { type: png ? 'image/png' : 'image/jpeg' }) : file); }, png ? 'image/png' : 'image/jpeg', 0.86); });
    }).catch(function () { return file; });
  }
  function pickImage(kind) {
    var i = document.createElement('input'); i.type = 'file'; i.accept = 'image/*';
    i.onchange = function () {
      var f = i.files && i.files[0]; if (!f) return;
      if (!/^image\//.test(f.type || '')) { toast(t('imgBad'), true); return; }
      shrink(f, kind === 'logo' ? 600 : 1920, kind === 'logo' && /png|webp/.test(f.type)).then(function (sf) {
        if (DEMO) { S[kind] = URL.createObjectURL(sf); S.brandTouched = true; sendBrand(); drawer(); return; }
        return upload(sf).then(function (p) {
          if (!p) return;
          var a = kind === 'logo' ? { p_logo: p } : { p_cover: p };
          return rpc('mk_merchant_branding', a).then(function (b) { S.logo = b.logo; S.cover = b.cover; S.brandTouched = true; sendBrand(); drawer(); setStatus(S.hasDraft ? 'saved' : 'online'); toast(t('imgSaved')); });
        });
      }).catch(function (e) { setStatus('error'); toast(e.message, true); });
    };
    i.click();
  }
  function clearImage(kind) {
    if (DEMO) { S[kind] = null; S.brandTouched = true; sendBrand(); drawer(); return; }
    rpc('mk_merchant_branding', kind === 'logo' ? { p_clear_logo: true } : { p_clear_cover: true })
      .then(function (b) { S.logo = b.logo; S.cover = b.cover; S.brandTouched = true; sendBrand(); drawer(); })
      .catch(function (e) { toast(e.message, true); });
  }
  // Réseaux sociaux (enregistrés tout de suite, comme le logo)
  var SOC_K = [['instagram', 'Instagram', '@maboutique'], ['facebook', 'Facebook', 'facebook.com/maboutique'], ['tiktok', 'TikTok', '@maboutique'], ['website', '', 'www.monsite.tn']];
  var SOC_SVG = {
    instagram: '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="3" width="18" height="18" rx="5"/><circle cx="12" cy="12" r="4"/><circle cx="17.5" cy="6.5" r="1" fill="currentColor" stroke="none"/></svg>',
    facebook: '<svg viewBox="0 0 24 24" width="18" height="18" fill="currentColor"><path d="M13.5 21v-7.5h2.6l.4-3h-3V8.6c0-.9.3-1.5 1.5-1.5h1.6V4.4c-.3 0-1.2-.1-2.3-.1-2.3 0-3.8 1.4-3.8 3.9v2.3H8v3h2.5V21h3z"/></svg>',
    tiktok: '<svg viewBox="0 0 24 24" width="18" height="18" fill="currentColor"><path d="M16.6 3c.3 2.1 1.6 3.6 3.6 3.9v3a7 7 0 0 1-3.6-1.1v6.4a5.6 5.6 0 1 1-5.6-5.6c.3 0 .6 0 .9.1v3.1a2.6 2.6 0 1 0 1.8 2.5V3h2.9z"/></svg>',
    website: '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.5 2.8 2.5 15.2 0 18M12 3c-2.5 2.8-2.5 15.2 0 18"/></svg>' };
  function socialCard() {
    var so = S.socials || {};
    return '<div class="socard" id="socials"><h4>' + t('socT') + '</h4><p class="hint small">' + t('socNote') + '</p>' +
      SOC_K.map(function (k) {
        return '<label class="socin soc-' + k[0] + '"><i>' + SOC_SVG[k[0]] + '</i><span>' + (k[1] || t('socWeb')) + '</span>' +
          '<input data-soc="' + k[0] + '" type="text" inputmode="url" autocomplete="off" maxlength="200" placeholder="' + k[2] + '" value="' + esc(so[k[0]] || '') + '"></label>';
      }).join('') + '<button class="primary wide" id="soc-save">' + t('socSave') + '</button></div>';
  }
  // Panier LENA sur le site du commerçant
  function wgCode() { return '<script src="' + location.origin + '/b/widget.js" data-shop="' + (S.slug || '') + '" async></' + 'script>'; }
  function wgBtn(id) { return '<button data-lena-add="' + id + '">' + (L === 'ar' ? 'زيد للسلة' : 'Ajouter au panier') + '</button>'; }
  function widgetCard() {
    var ps = (S.products || []).filter(function (p) { return p && p.id; });
    return '<div class="socard wgcard"><h4>' + t('wgT') + '</h4><p class="hint small">' + t('wgNote') + '</p>' +
      '<pre class="wgcode" id="wg-code">' + esc(wgCode()) + '</pre><button class="primary wide" data-wgcopy="wg-code">' + t('wgCopy') + '</button>' +
      (ps.length ? '<p class="hint small" style="margin-top:12px">' + t('wgBtn') + '</p><select id="wg-prod">' + ps.map(function (p) { return '<option value="' + esc(p.id) + '">' + esc(p.name) + '</option>'; }).join('') + '</select>' +
        '<pre class="wgcode" id="wg-btn">' + esc(wgBtn(ps[0].id)) + '</pre><button class="ghost wide" data-wgcopy="wg-btn">' + t('wgCopy') + '</button>' : '') +
      '</div>';
  }
  function bindWidget(el) {
    var sel = el.querySelector('#wg-prod');
    if (sel) sel.onchange = function () { el.querySelector('#wg-btn').textContent = wgBtn(sel.value); };
    Array.prototype.forEach.call(el.querySelectorAll('[data-wgcopy]'), function (b) {
      b.onclick = function () {
        var txt = el.querySelector('#' + b.getAttribute('data-wgcopy')).textContent;
        (navigator.clipboard ? navigator.clipboard.writeText(txt) : Promise.reject()).then(function () { toast(t('wgCopied')); }).catch(function () {
          var r = document.createRange(); r.selectNodeContents(el.querySelector('#' + b.getAttribute('data-wgcopy'))); var s = getSelection(); s.removeAllRanges(); s.addRange(r);
        });
      };
    });
  }
  function bindSocials(el) {
    var b = el.querySelector('#soc-save'); if (!b) return;
    b.onclick = function () {
      var v = {}; Array.prototype.forEach.call(el.querySelectorAll('[data-soc]'), function (x) { v[x.getAttribute('data-soc')] = x.value.trim(); });
      b.disabled = true;
      rpc('mk_merchant_socials', { p_socials: v }).then(function (r) {
        S.socials = r || {};
        Array.prototype.forEach.call(el.querySelectorAll('[data-soc]'), function (x) { x.value = S.socials[x.getAttribute('data-soc')] || ''; });
        if (frame && frameReady) frame.contentWindow.postMessage({ type: 'lena-socials', socials: S.socials }, location.origin);
        toast(t('socSaved'));
      }).catch(function (e) { toast((e && e.message) || String(e), true); }).finally(function () { b.disabled = false; });
    };
  }
  function brandCard() {
    function slot(kind) {
      var u = pubUrl(S[kind]);
      return '<div class="bslot bs-' + kind + '"><button class="bimg" data-pick="' + kind + '" title="' + t('upload') + '">' +
        (u ? '<img src="' + esc(u) + '" alt="">' : I(kind === 'logo' ? 'store' : 'image')) + '<span class="bover">' + I('upload') + '</span></button>' +
        '<div class="bmeta"><b>' + t(kind) + '</b><small>' + t(kind + 'Hint') + '</small><div class="bact"><button class="ghost sm" data-pick="' + kind + '">' + I('upload') + (u ? t('change') : t('upload')) + '</button>' +
        (u ? '<button class="link danger sm" data-clear="' + kind + '">' + I('trash') + '</button>' : '') + '</div></div></div>';
    }
    return '<div class="brand-card"><h4>' + t('brandT') + '</h4>' + slot('logo') + slot('cover') + '<p class="hint small">' + t('brandNote') + '</p></div>';
  }
  function bindBrand(el) {
    Array.prototype.forEach.call(el.querySelectorAll('[data-pick]'), function (b) { b.onclick = function (e) { e.preventDefault(); pickImage(b.getAttribute('data-pick')); }; });
    Array.prototype.forEach.call(el.querySelectorAll('[data-clear]'), function (b) { b.onclick = function (e) { e.preventDefault(); clearImage(b.getAttribute('data-clear')); }; });
  }
  function upload(file) {
    if (DEMO) { toast(t('demo')); return Promise.resolve(null); }
    if (file.size > 5 * 1024 * 1024) { toast('Image > 5 Mo', true); return Promise.resolve(null); }
    var ext = (file.name.split('.').pop() || 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 5) || 'jpg';
    var path = uid() + '/studio-' + Date.now() + '.' + ext;
    setStatus('saving');
    return fetch(SB.url + '/storage/v1/object/mk-public/' + path, {
      method: 'POST', headers: { apikey: SB.key, Authorization: 'Bearer ' + token(), 'Content-Type': file.type || 'image/jpeg', 'x-upsert': 'false' }, body: file,
    }).then(function (r) { if (!r.ok) throw new Error('Upload ' + r.status); setStatus('unsaved'); return path; })
      .catch(function (e) { setStatus('error'); toast(e.message, true); return null; });
  }

  // ------------------------------------------------------------ LENA IA (gratuit)
  function aiSite() {
    if (DEMO) { toast(t('demo')); return; }
    var b = document.getElementById('ai-site'); if (b) { b.disabled = true; b.textContent = t('aiWait'); }
    saveDraft().then(function () {
      return fetch(SB.url + '/functions/v1/mk-ai', { method: 'POST', headers: { apikey: SB.key, Authorization: 'Bearer ' + token(), 'Content-Type': 'application/json' },
        body: JSON.stringify({ task: 'site_texts', lang: L }) }).then(function (r) { return r.json().then(function (j) { if (!r.ok) throw new Error(j.error || r.status); return j; }); });
    }).then(function (j) {
      var sg = j.suggestion || {}, p = sg.payload || {};
      var m = document.createElement('div'); m.className = 'modal';
      m.innerHTML = '<div class="box"><h3>' + I('sparkle') + 'LENA IA</h3><p class="hint">' + t('aiNote') + '</p>' + ['title', 'subtitle', 'announce', 'about'].filter(function (k) { return p[k]; }).map(function (k) {
        return '<p><b>' + t(k) + ' :</b> ' + esc(p[k]) + '</p>';
      }).join('') + '<div style="display:flex;gap:8px;justify-content:flex-end"><button class="ghost" id="ai-no">' + t('aiReject') + '</button><button class="primary" id="ai-yes">' + t('aiApply') + '</button></div></div>';
      document.body.appendChild(m);
      document.getElementById('ai-no').onclick = function () { rpc('mk_ai_decide', { p_id: sg.id, p_accept: false }).finally(function () { m.remove(); }); };
      document.getElementById('ai-yes').onclick = function () {
        rpc('mk_ai_decide', { p_id: sg.id, p_accept: true }).then(function () { return rpc('mk_merchant_site'); }).then(function (d) {
          snapshot(); S.site = d.site || S.site; m.remove(); changed(); setStatus('saved');
        }).catch(function (e) { toast(e.message, true); });
      };
    }).catch(function (e) { toast(e.message, true); }).finally(function () { var x = document.getElementById('ai-site'); if (x) { x.disabled = false; x.textContent = t('ai'); } });
  }

  // ------------------------------------------------------------ Versions
  function versions() {
    if (DEMO) { toast(t('demo')); return; }
    rpc('mk_merchant_site_versions').then(function (vs) {
      var m = document.createElement('div'); m.className = 'modal';
      m.innerHTML = '<div class="box"><h3>' + t('versions') + '</h3>' + (vs && vs.length ? vs.map(function (v, i) {
        return '<div class="ver"><div><b>#' + (vs.length - i) + '</b> · ' + new Date(v.created_at).toLocaleString(L === 'ar' ? 'ar-TN' : 'fr-TN') +
          '<small>' + esc(v.template || '') + ' · ' + (v.sections || 0) + ' sections</small></div><button class="ghost" data-v="' + v.id + '">' + t('restore') + '</button></div>';
      }).join('') : '<p>' + t('noVersions') + '</p>') + '<button class="primary wide" id="mclose">OK</button></div>';
      document.body.appendChild(m);
      m.onclick = function (e) { if (e.target === m || e.target.id === 'mclose') m.remove(); };
      Array.prototype.forEach.call(m.querySelectorAll('[data-v]'), function (b) {
        b.onclick = function () {
          rpc('mk_merchant_site_restore', { p_version: Number(b.getAttribute('data-v')) }).then(function (site) {
            snapshot(); S.site = site || {}; S.hasDraft = true; m.remove(); sel = -1; tab = 'page'; changed(); setStatus('saved');
          }).catch(function (e) { toast(e.message, true); });
        };
      });
    }).catch(function (e) { toast(e.message, true); });
  }

  // ------------------------------------------------------------ Démarrage
  function screen(html) { root.innerHTML = '<div class="screen"><div class="card"><div class="logo big">L</div>' + html + '</div></div>'; }
  function askSlug(suggest) {
    screen('<h2>' + t('needSlug') + '</h2><p class="hint">' + t('slugHint') + '</p><div class="slugrow"><span>/b/</span><input id="slug" value="' + esc(suggest || '') + '"></div><button class="primary wide" id="go">' + t('create') + '</button>');
    document.getElementById('go').onclick = function () {
      S.slug = document.getElementById('slug').value.trim().toLowerCase();
      saveDraft().then(function (ok) { if (ok) shell(); else askSlug(S.slug); });
    };
  }
  // Onglet « Produits » (products.js)
  var PR = window.LENA_STUDIO_PRODUCTS ? window.LENA_STUDIO_PRODUCTS({
    rpc: rpc, upload: upload, shrink: shrink, t: t, I: I, esc: esc, toast: toast, pub: pubUrl, demo: DEMO,
    lang: function () { return L; },
    redraw: function () { var p = document.querySelector('#drawer .pane'), y = p ? p.scrollTop : 0; drawer(); var n = document.querySelector('#drawer .pane'); if (n) n.scrollTop = y; },
    go: function () { tab = 'products'; drawer(); var n = document.querySelector('#drawer .pane'); if (n) n.scrollTop = 0; },
    reload: function () { try { if (frame) { frameReady = false; frame.contentWindow.location.reload(); } } catch (e) { /* rien */ } },
    fn: function (name, body) {
      return fetch(SB.url + '/functions/v1/' + name, { method: 'POST', headers: { apikey: SB.key, Authorization: 'Bearer ' + token(), 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (j) { if (!r.ok) throw new Error(j.error || j.message || ('Erreur ' + r.status)); return j; }); });
    },
    ai: function (task, ref) {
      return fetch(SB.url + '/functions/v1/mk-ai', { method: 'POST', headers: { apikey: SB.key, Authorization: 'Bearer ' + token(), 'Content-Type': 'application/json' },
        body: JSON.stringify({ task: task, ref: ref, lang: L }) }).then(function (r) { return r.json().then(function (j) { if (!r.ok) throw new Error(j.error || r.status); return ((j.suggestion || {}).payload || {}).description || ''; }); });
    },
  }) : null;
  function start() {
    if (DEMO) {
      S = { site: { template: 'classique', title: 'Maison Yasmine', subtitle: 'Montres, parfums et accessoires', sections: null }, slug: 'exemple', pub: null, hasDraft: false, cover: '/b/demo/cover.jpg', logo: null,
        products: [{ id: 'd1', name: 'Montre classique' }], collections: [] };
      secs(); S.site.sections.splice(1, 0, { type: 'countdown', on: true, data: { title: 'Soldes : -20 %', ends_at: new Date(Date.now() + 3 * 864e5).toISOString().slice(0, 10) } });
      sel = 1; tab = 'props';
      if (Q.get('tab')) { tab = Q.get('tab'); sel = -1; }
      if (Q.get('step') === 'slug') { sel = -1; tab = 'add'; S.slug = ''; askSlug('maison-yasmine'); return; }
      shell(); return;
    }
    if (!SB.url || !token()) { screen('<p>' + t('login') + '</p><a class="primary wide" href="/">' + t('loginBtn') + '</a>'); return; }
    rpc('mk_merchant_site').then(function (d) {
      S.site = d.site || {}; S.slug = d.slug || ''; S.pub = d.published_slug || null; S.hasDraft = !!d.has_draft;
      S.products = d.products || []; S.collections = d.collections || [];
      rpc('mk_merchant_branding').then(function (b) { S.logo = b.logo; S.cover = b.cover; if (tab === 'style' || tab === 'settings') drawer(); }).catch(function () { /* rien */ });
      rpc('mk_merchant_socials').then(function (so) { S.socials = so || {}; if (tab === 'settings') drawer(); }).catch(function () { /* rien */ });
      status = S.hasDraft ? 'saved' : 'online';
      if (!d.saved) askSlug(S.slug); else shell();
    }).catch(function (e) { screen('<p>' + esc(/commer/i.test(e.message) ? t('noShop') : e.message) + '</p><a class="primary wide" href="/">' + t('app') + '</a>'); });
  }
  start();
})();
