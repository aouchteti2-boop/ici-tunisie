// Site d'un commerçant LENA : /b/<nom>. Page légère (pas de Flutter) pour charger vite depuis la publicité.
// La commande s'ouvre dans LENA (accord de vente, paiement à la livraison, protection du client).
(function () {
  'use strict';
  var SB = window.LENA_SB || {};
  var Q = new URLSearchParams(location.search);
  var TPL = window.LENA_TEMPLATES || [];
  var lang = Q.get('lang') || safeGet('lena_site_lang') || ((navigator.language || '').indexOf('ar') === 0 ? 'ar' : 'fr');
  var T = {
    fr: { hoursT: 'Horaires et adresse', callUs: 'Appeler', orderNow: 'Commander maintenant', left: 'Plus que {n} en stock', limited: 'Stock limité', specsT: 'Caractéristiques',
      descT: 'Description', whyT: 'Pourquoi le choisir ?', b1: 'Qualité vérifiée', b1s: 'Produit contrôlé avant l’envoi', b2: 'Livraison rapide', b2s: '24 à 72 h partout en Tunisie', b3: 'Paiement à la livraison', b3s: 'Vous payez en recevant', b4: 'Satisfait ou échange', b4s: 'Selon les conditions de la boutique',
      shopNow: 'Acheter', from: 'À partir de', discover: 'Découvrir', items: 'articles', newA: 'Nouveautés', best: 'Meilleures ventes', promosT: 'Promotions',
      dealT: 'Offre de la semaine', reviewsT: 'Ce que disent nos clients', galleryT: 'Notre univers', followUs: 'Suivez-nous', newsT: 'Restez informé',
      newsB: 'Recevez nos nouveautés et nos promotions directement sur WhatsApp.', join: 'Rejoindre sur WhatsApp', f1: 'Livraison partout', f1s: 'Dans les 24 gouvernorats',
      f2: 'Paiement à la livraison', f2s: 'Vous payez en recevant', f3: 'Retour possible', f3s: 'Selon les conditions', f4: 'Achat protégé', f4s: 'Par LENA',
      home: 'Accueil', shopM: 'Boutique', contact: 'Contact', help: 'Aide', how: 'Comment commander', rights: 'Tous droits réservés', newB: 'Nouveau', see: 'Voir', menu: 'Menu', avisM: 'Avis',
      topStrip: 'Livraison partout en Tunisie · Paiement à la livraison', verified: 'Vérifiée par LENA', search: 'Rechercher un produit', all: 'Tout', products: 'Nos produits', order: 'Commander',
      orderLena: 'Commander sur LENA', cod: 'Paiement à la livraison', codS: 'Vous payez en recevant le colis', ver: 'Vendeur vérifié',
      verS: 'Identité contrôlée par LENA', ret: 'Retour possible', retS: 'Selon la loi et la boutique', prot: 'Achat protégé', protS: 'LENA règle les litiges',
      about: 'À propos', reviews: 'avis', none: 'Aucun produit pour le moment.', notFound: "Cette boutique n'existe pas ou n'est pas encore en ligne.",
      powered: 'Boutique propulsée par', pwCta: 'Créez votre boutique gratuite', soldOut: 'Épuisé', sold: 'vendus', protNote: 'Commande enregistrée dans LENA : accord de vente écrit, paiement à la réception, aide en cas de problème.',
      details: 'Voir le produit', more: 'Voir plus de produits', collections: 'Nos collections', related: 'Vous aimerez aussi', specs: 'Caractéristiques', options: 'Choix disponibles', allProducts: 'Tous les produits', inStock: 'En stock', notFoundP: "Ce produit n'est plus disponible.", preview: 'Aperçu du modèle', why: 'Pourquoi acheter ici', back: 'Retour', share: 'Partager', switchTo: 'عربي', draft: 'Brouillon (pas encore publié)', ends: 'Se termine dans', d: 'j', faq: 'Questions fréquentes', phone: 'Mobile', tablet: 'Tablette', desktop: 'Ordinateur' },
    ar: { hoursT: 'الأوقات والعنوان', callUs: 'عيّط', orderNow: 'اطلب توّا', left: 'باقي كان {n} في الستوك', limited: 'كمية محدودة', specsT: 'المميّزات',
      descT: 'الوصف', whyT: 'علاش تختارو؟', b1: 'جودة متثبّت منها', b1s: 'المنتوج يتثبّت قبل ما يتبعث', b2: 'توصيل سريع', b2s: 'من 24 حتى 72 ساعة لكل تونس', b3: 'الخلاص عند الاستلام', b3s: 'تخلّص كي يوصلك', b4: 'تبديل ممكن', b4s: 'حسب شروط الحانوت',
      shopNow: 'اشري', from: 'ابتداءً من', discover: 'اكتشف', items: 'منتوج', newA: 'الجديد', best: 'الأكثر بيعًا', promosT: 'البروموات',
      dealT: 'عرض الجمعة', reviewsT: 'شنوّة يقولو الحرفاء', galleryT: 'عالمنا', followUs: 'تابعنا', newsT: 'ابقى على اطلاع',
      newsB: 'وصلتك الجديد والبروموات طول على واتساب.', join: 'ادخل معانا على واتساب', f1: 'توصيل لكل بلاصة', f1s: 'في الـ24 ولاية',
      f2: 'الخلاص عند الاستلام', f2s: 'تخلّص كي توصلك', f3: 'ترجيع ممكن', f3s: 'حسب الشروط', f4: 'شراء محمي', f4s: 'مع LENA',
      home: 'الرئيسية', shopM: 'الحانوت', contact: 'اتصل بينا', help: 'مساعدة', how: 'كيفاش تطلب', rights: 'الحقوق محفوظة', newB: 'جديد', see: 'شوف', menu: 'القائمة', avisM: 'التقييمات',
      topStrip: 'توصيل لكل تونس · الخلاص عند الاستلام', verified: 'متثبّت منها LENA', search: 'لوّج على منتوج', all: 'الكل', products: 'منتوجاتنا', order: 'اطلب',
      orderLena: 'اطلب على LENA', cod: 'الخلاص عند الاستلام', codS: 'تخلّص كي تستلم الكولي', ver: 'بايع متثبّت منو',
      verS: 'LENA ثبّتت في هويتو', ret: 'ترجيع ممكن', retS: 'حسب القانون والحانوت', prot: 'شراء محمي', protS: 'LENA تحلّ المشاكل',
      about: 'علينا', reviews: 'تقييم', none: 'ما فماش منتوجات توّا.', notFound: 'الحانوت هذا موش موجود ولا مازال ما تحلّش.',
      powered: 'حانوت على', pwCta: 'اعمل حانوتك بلاش', soldOut: 'وفى', sold: 'تباعو', protNote: 'الطلبية تتسجّل في LENA: اتفاق بيع مكتوب، الخلاص عند الاستلام، ومعاونة كي يصير مشكل.',
      details: 'شوف المنتوج', more: 'زيد شوف منتوجات', collections: 'المجموعات متاعنا', related: 'تنجم يعجبك زادة', specs: 'الخصائص', options: 'الاختيارات', allProducts: 'المنتوجات الكل', inStock: 'متوفّر', notFoundP: 'المنتوج هذا ما عادش متوفّر.', preview: 'معاينة القالب', why: 'علاش تشري من هنا', back: 'رجوع', share: 'بارتاجي', switchTo: 'Français', draft: 'مسودّة (مازالت ما تنشرتش)', ends: 'يوفى بعد', d: 'ي', faq: 'أسئلة متكرّرة', phone: 'تليفون', tablet: 'تابلات', desktop: 'كمبيوتر' },
  };
  var t = function (k) { return (T[lang] || T.fr)[k] || k; };

  function safeGet(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }
  function safeSet(k, v) { try { localStorage.setItem(k, v); } catch (e) { /* rien */ } }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function money(v) { var n = Number(v || 0); return (Math.round(n * 1000) / 1000).toString().replace('.', ',') + ' DT'; }
  function img(p) { if (!p) return ''; if (/^(https?:|data:|blob:|\/)/.test(p)) return p; return SB.url + '/storage/v1/object/public/mk-public/' + p; }
  function bg(p) { return p ? "background-image:url('" + String(img(p)).replace(/'/g, '%27') + "')" : ''; }
  function token() {
    try {
      for (var i = 0; i < localStorage.length; i++) {
        var k = localStorage.key(i);
        if (/^sb-.*-auth-token$/.test(k)) { var v = JSON.parse(localStorage.getItem(k)); if (v && v.access_token) return v.access_token; }
      }
    } catch (e) { /* rien */ }
    return null;
  }
  function lum(hex) {
    var h = String(hex || '#000').replace('#', ''); if (h.length !== 6) return 0;
    var c = [0, 2, 4].map(function (i) { var x = parseInt(h.substr(i, 2), 16) / 255; return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); });
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
  }
  var onColor = function (hex) { return lum(hex) > 0.45 ? '#111111' : '#FFFFFF'; };
  var hex = function (v) { return /^#[0-9a-fA-F]{6}$/.test(v || '') ? v : null; };

  // Adresse de la boutique : nom.lena.tn (sous-domaine), ou /b/nom (aperçu et ancienne adresse)
  var SUB = (function () {
    var m = location.hostname.toLowerCase().match(/^([a-z0-9][a-z0-9-]{0,62})\.lena\.tn$/);
    return m && ['www', 'app', 'site', 'admin', 'api', 'mail', 'b', 'p', 's', 'studio', 'decouvrir'].indexOf(m[1]) < 0 ? m[1] : null;
  })();
  var slug = SUB || decodeURIComponent((location.pathname.split('/b/')[1] || '').split('/')[0] || '').trim();
  var app = document.getElementById('app');
  var demo = Q.get('demo') !== null;
  function route() {
    var seg = SUB ? location.pathname.split('/') : (location.pathname.split('/b/')[1] || '').split('/');
    return { kind: seg[1] === 'p' ? 'product' : seg[1] === 'c' ? 'collection' : 'shop', id: seg[2] ? decodeURIComponent(seg[2]) : null };
  }
  var R = route();
  function base() { return SUB ? '' : '/b/' + encodeURIComponent(slug); }
  function go(path) { if (EMBED) return; history.pushState({}, '', (path || '/') + location.search); R = route(); render(); window.scrollTo(0, 0); }
  window.addEventListener('popstate', function () { R = route(); render(); });

  // Statistiques de visites (jamais en aperçu ni en exemple)
  function track(kind) {
    if (demo || previewing || !slug || !SB.url) return;
    if (kind === 'visit') { var k = 'lena_v_' + slug; if (sessionStorage.getItem(k)) return; try { sessionStorage.setItem(k, '1'); } catch (e) { /* rien */ } }
    var h = { apikey: SB.key, 'Content-Type': 'application/json', Authorization: 'Bearer ' + SB.key };
    fetch(SB.url + '/rest/v1/rpc/mk_site_track', { method: 'POST', headers: h, body: JSON.stringify({ p_slug: slug, p_kind: kind }), keepalive: true }).catch(function () {});
  }

  // Pixel Meta et TikTok du commerçant
  var pixOn = false;
  function pixels() {
    if (pixOn || demo || previewing) return; pixOn = true;
    if (/^[0-9]{6,20}$/.test(st.pixel_meta || '')) {
      /* eslint-disable */
      !function(f,b,e,v,n,t,s){if(f.fbq)return;n=f.fbq=function(){n.callMethod?n.callMethod.apply(n,arguments):n.queue.push(arguments)};if(!f._fbq)f._fbq=n;n.push=n;n.loaded=!0;n.version='2.0';n.queue=[];t=b.createElement(e);t.async=!0;t.src=v;s=b.getElementsByTagName(e)[0];s.parentNode.insertBefore(t,s)}(window,document,'script','https://connect.facebook.net/en_US/fbevents.js');
      window.fbq('init', st.pixel_meta);
    }
    if (/^[A-Z0-9]{10,30}$/.test(st.pixel_tiktok || '')) {
      !function(w,d,t){w.TiktokAnalyticsObject=t;var ttq=w[t]=w[t]||[];ttq.methods=['page','track','identify','instances','debug','on','off','once','ready','alias','group','enableCookie','disableCookie'];ttq.setAndDefer=function(t,e){t[e]=function(){t.push([e].concat(Array.prototype.slice.call(arguments,0)))}};for(var i=0;i<ttq.methods.length;i++)ttq.setAndDefer(ttq,ttq.methods[i]);ttq.load=function(e){var n='https://analytics.tiktok.com/i18n/pixel/events.js';ttq._i=ttq._i||{};ttq._i[e]=[];ttq._i[e]._u=n;ttq._t=ttq._t||{};ttq._t[e]=+new Date;var s=d.createElement('script');s.type='text/javascript';s.async=!0;s.src=n+'?sdkid='+e+'&lib='+t;var a=d.getElementsByTagName('script')[0];a.parentNode.insertBefore(s,a)};ttq.load(st.pixel_tiktok)}(window,document,'ttq');
      /* eslint-enable */
    }
  }
  // Commande confirmée : montant, produits et numéro (le numéro évite de compter deux fois la même commande)
  function pixOrder(r, info) {
    info = info || {}; var num = r && (r.number || r.id) ? String(r.number || r.id) : undefined;
    var v = Number(info.value || 0), ids = info.ids || [];
    try { if (window.fbq) window.fbq('track', 'Purchase', { value: v, currency: 'TND', content_ids: ids, content_type: 'product', num_items: Number(info.num || ids.length || 1) }, num ? { eventID: num } : undefined); } catch (e) { /* rien */ }
    try { if (window.ttq) window.ttq.track('PlaceAnOrder', { value: v, currency: 'TND', content_type: 'product', contents: ids.map(function (id) { return { content_id: id }; }) }, num ? { event_id: num } : undefined); } catch (e) { /* rien */ }
  }
  function pix(ev, p) {
    var data = p ? { content_ids: [String(p.id)], content_name: p.name, content_type: 'product', value: Number(p.price || 0), currency: 'TND' } : undefined;
    try { if (window.fbq) window.fbq('track', ev, data); } catch (e) { /* rien */ }
    try { if (window.ttq) { if (ev === 'PageView') window.ttq.page(); else window.ttq.track(ev, p ? { content_id: String(p.id), content_name: p.name, content_type: 'product', value: Number(p.price || 0), currency: 'TND' } : undefined); } } catch (e) { /* rien */ }
  }

  function load() {
    if (Q.get('demo') !== null) return Promise.resolve(demoFor(Q.get('t')));
    if (!slug || !SB.url) return Promise.resolve(null);
    var h = { apikey: SB.key, 'Content-Type': 'application/json', Authorization: 'Bearer ' + (token() || SB.key) };
    if (Q.get('draft') !== null && token()) {
      return fetch(SB.url + '/rest/v1/rpc/mk_site_draft', { method: 'POST', headers: h, body: JSON.stringify({ p_slug: slug }) })
        .then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; })
        .then(function (d) { if (d && d.name) { previewing = !!d.draft; draftMode = !!d.draft; return d; } return fetch(SB.url + '/rest/v1/rpc/mk_site', { method: 'POST', headers: h, body: JSON.stringify({ p_slug: slug }) }).then(function (r) { return r.ok ? r.json() : null; }); });
    }
    return fetch(SB.url + '/rest/v1/rpc/mk_site', { method: 'POST', headers: h, body: JSON.stringify({ p_slug: slug }) })
      .then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; });
  }

  var TH = {}, S = null, tpl = null, st = {}, cat = null, query = '', previewing = false, draftMode = false;

  function setup(d) {
    S = d; st = Object.assign({}, d.site || {});
    if (Q.get('t')) { st.template = Q.get('t'); previewing = true; }
    if (hex(Q.get('c'))) { st.color = Q.get('c'); previewing = true; }
    if (hex(Q.get('a'))) { st.accent = Q.get('a'); previewing = true; }
    if (Q.get('f')) { st.font = Q.get('f'); previewing = true; }
    var base = TPL.filter(function (x) { return x.id === st.template; })[0] || TPL[0];
    // Réglages avancés du modèle : valeurs du modèle, puis celles du commerçant (st.theme)
    var th = Object.assign({}, base.theme || {}, st.theme && typeof st.theme === 'object' ? st.theme : {});
    if (Q.get('th')) { try { Object.assign(th, JSON.parse(Q.get('th'))); previewing = true; } catch (e) { /* rien */ } }
    TH = th;
    tpl = Object.assign({}, base, {
      hero: th.hero || base.hero,
      layout: base.layout === 'landing' && !th.layout ? 'landing' : (th.layout || base.layout),
    });
    var dark = th.mode ? th.mode === 'dark' : !!base.dark;
    var pal = dark === !!base.dark ? { bg: base.bg, surface: base.surface, text: base.text, muted: base.muted }
      : dark ? { bg: '#0E1116', surface: '#171C24', text: '#EEF2F7', muted: '#9AA6B8' } : { bg: '#F5F6F8', surface: '#FFFFFF', text: '#111827', muted: '#6B7280' };
    var color = hex(st.color) || base.color, accent = hex(st.accent) || base.accent;
    var FONTS = window.LENA_FONTS || [];
    var font = FONTS.indexOf(st.font) >= 0 ? st.font : base.font;
    var hfont = FONTS.indexOf(th.hfont) >= 0 ? th.hfont : (base.hfont || font);
    var r = document.documentElement.style, de = document.documentElement;
    r.setProperty('--bg', hex(th.bg) || pal.bg); r.setProperty('--surface', hex(th.surface) || pal.surface);
    r.setProperty('--text', hex(th.text) || pal.text); r.setProperty('--muted', pal.muted);
    r.setProperty('--color', color); r.setProperty('--accent', accent); r.setProperty('--on', onColor(color)); r.setProperty('--on2', onColor(accent));
    var rad = th.radius != null && !isNaN(Number(th.radius)) ? Math.max(0, Math.min(40, Number(th.radius))) : base.radius;
    r.setProperty('--r', rad + 'px'); r.setProperty('--font', "'" + font + "'"); r.setProperty('--hfont', "'" + hfont + "'");
    r.setProperty('--line', dark ? '#ffffff1f' : '#0000001a');
    r.setProperty('--cols', String(Math.max(2, Math.min(6, Number(th.cols) || 4))));
    r.setProperty('--mcols', String(Number(th.mcols) === 1 ? 1 : 2));
    r.setProperty('--scale', String(Math.max(.85, Math.min(1.25, (Number(th.scale) || 100) / 100))));
    ['header', 'card', 'ratio', 'btn', 'space', 'shadow', 'bgfx', 'titles', 'hero_h', 'hero_align', 'price'].forEach(function (k) {
      if (th[k]) de.setAttribute('data-' + k.replace('_', '-'), String(th[k]).replace(/[^a-z0-9-]/g, '')); else de.removeAttribute('data-' + k.replace('_', '-'));
    });
    de.setAttribute('data-anim', th.anim === false ? 'off' : 'on');
    de.classList.toggle('dark', dark);
    var fams = [font, hfont !== font ? hfont : null, lang === 'ar' && ['Cairo', 'Tajawal', 'El Messiri', 'Amiri', 'Reem Kufi', 'Noto Kufi Arabic', 'Almarai'].indexOf(font) < 0 ? 'Cairo' : null].filter(Boolean);
    if (Q.get('demo') === null || Q.get('fonts') !== null) {
      var l = document.getElementById('lena-fonts') || document.createElement('link'); l.id = 'lena-fonts'; l.rel = 'stylesheet';
      l.href = 'https://fonts.googleapis.com/css2?' + fams.map(function (f) { return 'family=' + f.replace(/ /g, '+') + ':wght@400;600;700;800;900'; }).join('&') + '&display=swap';
      document.head.appendChild(l);
    }
    document.documentElement.lang = lang; document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr';
    document.title = d.name + ' · LENA';
    var m = document.querySelector('meta[name=theme-color]'); if (m) m.content = tpl.bg;
  }

  // Boutique d'exemple : chaque modèle met en avant les produits qui lui vont (Tech → casque, Beauté → rouge à lèvres…)
  var DEMO_FIRST = { luxe: ['d1', 'd3', 'd2'], bijoux: ['d1', 'd2'], mode: ['d4', 'd3'], urban: ['d4', 'd5'], sport: ['d4', 'd5'], aurora: ['d4', 'd8'],
    promo: ['d4', 'd5'], noir: ['d3', 'd1'], magazine: ['d3', 'd2'], tech: ['d5', 'd4'], electro: ['d5', 'd6'], lancement: ['d5'], unique: ['d5'],
    produit: ['d3'], mega: ['d5', 'd4', 'd8'], beaute: ['d8', 'd2'], florale: ['d2', 'd8'], parfum: ['d2', 'd8'], elegance: ['d2', 'd3'],
    maison: ['d7', 'd6'], enfants: ['d6', 'd7'], minimal: ['d7', 'd6'], classique: ['d6', 'd9'], epicerie: ['d9', 'd6'], souk: ['d9', 'd6'] };
  function demoFor(t) {
    var D = window.LENA_DEMO; if (!D) return null;
    var first = DEMO_FIRST[t]; if (!first) return D;
    var rank = function (p) { var i = first.indexOf(p.id); return i < 0 ? 99 : i; };
    var C = JSON.parse(JSON.stringify(D));
    C.products.sort(function (a, b) { return rank(a) - rank(b); });
    C.collections.forEach(function (c) { (c.products || []).sort(function (a, b) { return rank({ id: a }) - rank({ id: b }); }); });
    C.collections.sort(function (a, b) { return Math.min.apply(null, a.products.map(function (x) { return rank({ id: x }); })) - Math.min.apply(null, b.products.map(function (x) { return rank({ id: x }); })); });
    return C;
  }
  function appUrl() { var a = (window.LENA_SB || {}).app; return a && a.indexOf('__') < 0 ? a : '/'; }
  function productUrl(p) { return demo ? '#' : appUrl() + '?p=' + encodeURIComponent(p.id) + '&from=site'; }
  function orderAttrs(p) { return ' href="' + productUrl(p) + '" data-order="' + esc(p.id) + '"'; }
  function off(p) { return p.old_price && Number(p.old_price) > Number(p.price) ? Math.round((1 - p.price / p.old_price) * 100) : 0; }
  function priceHtml(p) { return '<div class="pr">' + money(p.price) + (off(p) ? ' <s>' + money(p.old_price) + '</s>' : '') + '</div>'; }

  function card(p, extra) {
    if (TH.card === 'pro' && ['grid2', 'grid3', 'masonry', 'carousel', 'magazine'].indexOf(tpl.layout) >= 0 || extra === ' pro') return cardPro(p);
    var o = off(p), out = p.stock != null && Number(p.stock) <= 0;
    var h = tpl.layout === 'masonry' ? ' style="--h:' + (180 + (p.name.length * 7) % 120) + 'px;' + bg((p.images || [])[0]) + '"' : ' style="' + bg((p.images || [])[0]) + '"';
    var desc = (tpl.layout === 'list' || tpl.layout === 'alternate') ? '<div class="desc">' + esc(p.description) + '</div>' : '';
    var btn = tpl.layout === 'compact' || (TH.quick_add && tpl.layout !== 'alternate') ? '<button class="add">' + t('order') + '</button>' : tpl.layout === 'alternate' ? '<span class="btn">' + t('details') + '</span>' : '';
    var go = tpl.layout === 'catalog' ? '<button class="go" aria-label="' + t('order') + '">+</button>' : '';
    return '<div class="card' + (out ? ' out' : '') + (extra || '') + '" data-id="' + esc(p.id) + '">' + (o ? '<span class="off">-' + o + '%</span>' : '') +
      '<div class="ph"' + h + '></div><div class="b"><div class="nm">' + esc(p.name) + '</div>' + desc + priceHtml(p) +
      (out ? '<small>' + t('soldOut') + '</small>' : '') + btn + '</div>' + go + '</div>';
  }

  // Carte produit « Pro » : 2e photo au survol, badges, catégorie, actions rapides
  function cardPro(p) {
    var o = off(p), out = p.stock != null && Number(p.stock) <= 0, ims = p.images || [];
    var catN = (lang === 'ar' && p.category_ar) || p.category || '';
    var isNew = (S.products || []).slice(0, 3).some(function (x) { return x.id === p.id; });
    return '<div class="card pro' + (out ? ' out' : '') + '" data-id="' + esc(p.id) + '"><div class="pw"><div class="ph" style="' + bg(ims[0]) + '"></div>' +
      (ims[1] ? '<div class="ph ph2" style="' + bg(ims[1]) + '"></div>' : '') +
      '<div class="badges">' + (o ? '<span class="off">-' + o + '%</span>' : '') + (isNew && !o ? '<span class="nw">' + t('newB') + '</span>' : '') + '</div>' +
      '<div class="qa"><span>' + t('see') + '</span><span class="go2">' + t('order') + '</span></div></div>' +
      '<div class="b">' + (catN ? '<small class="ct">' + esc(catN) + '</small>' : '') + '<div class="nm">' + esc(p.name) + '</div>' + priceHtml(p) +
      (out ? '<small>' + t('soldOut') + '</small>' : '') + '</div></div>';
  }

  // « Powered by LENA » en bas de chaque boutique : lien vers la page d'accueil de LENA (créer sa boutique)
  function poweredBy() {
    var home = SUB ? 'https://lena.tn/' : location.origin + '/decouvrir/';
    return '<a class="lena-pw" href="' + esc(home) + '?ref=' + encodeURIComponent(slug) + '" target="_blank" rel="noopener" aria-label="Powered by LENA">' +
      '<i aria-hidden="true">L</i><span>Powered by <b>LENA</b></span><em>' + esc(t('pwCta')) + '</em></a>';
  }
  // Réseaux sociaux : icônes + liens propres (accepte aussi « @nom » des anciennes fiches)
  var SOC_ICON = {
    instagram: '<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><rect x="3" y="3" width="18" height="18" rx="5"/><circle cx="12" cy="12" r="4"/><circle cx="17.5" cy="6.5" r="1" fill="currentColor" stroke="none"/></svg>',
    facebook: '<svg viewBox="0 0 24 24" width="20" height="20" fill="currentColor" aria-hidden="true"><path d="M13.5 21v-7.5h2.6l.4-3h-3V8.6c0-.9.3-1.5 1.5-1.5h1.6V4.4c-.3 0-1.2-.1-2.3-.1-2.3 0-3.8 1.4-3.8 3.9v2.3H8v3h2.5V21h3z"/></svg>',
    tiktok: '<svg viewBox="0 0 24 24" width="20" height="20" fill="currentColor" aria-hidden="true"><path d="M16.6 3c.3 2.1 1.6 3.6 3.6 3.9v3a7 7 0 0 1-3.6-1.1v6.4a5.6 5.6 0 1 1-5.6-5.6c.3 0 .6 0 .9.1v3.1a2.6 2.6 0 1 0 1.8 2.5V3h2.9z"/></svg>',
    website: '<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.5 2.8 2.5 15.2 0 18M12 3c-2.5 2.8-2.5 15.2 0 18"/></svg>' };
  var SOC_NAME = { instagram: 'Instagram', facebook: 'Facebook', tiktok: 'TikTok', website: 'Site web' };
  function socUrl(k, v) {
    v = String(v || '').trim(); if (!v) return null;
    if (/^https:\/\//i.test(v)) return v;
    var h = v.replace(/^@/, '');
    if (!/^[A-Za-z0-9._-]{1,60}$/.test(h)) return null;
    return k === 'instagram' ? 'https://www.instagram.com/' + h + '/' : k === 'facebook' ? 'https://www.facebook.com/' + h : k === 'tiktok' ? 'https://www.tiktok.com/@' + h : null;
  }
  function socLinks() {
    return ['instagram', 'facebook', 'tiktok', 'website'].map(function (k) {
      var u = socUrl(k, (S.socials || {})[k]);
      return u ? '<a class="soc soc-' + k + '" href="' + (demo ? '#' : esc(u)) + '" target="_blank" rel="noopener" aria-label="' + SOC_NAME[k] + '" title="' + SOC_NAME[k] + '">' + SOC_ICON[k] + '</a>' : '';
    }).join('');
  }
  function footer() {
    if (TH.footer !== 'big') { var sl = socLinks(); return '<footer>' + (sl ? '<div class="fsoc">' + sl + '</div>' : '') + '<div class="wrap">' + esc(t('protNote')) + '</div>' + poweredBy() + '</footer>'; }
    var soc = socLinks();
    var cols = (S.collections || []).slice(0, 5).map(function (c) { return '<a href="' + base() + '/c/' + encodeURIComponent(c.id) + '" data-go="/c/' + esc(c.id) + '">' + esc(c.name) + '</a>'; }).join('');
    return '<footer class="big" id="contact"><div class="wrap fcols">' +
      '<div><div class="fbrand">' + esc(S.name) + '</div><p>' + esc((st.about || S.description || '').slice(0, 180)) + '</p>' + (soc ? '<div class="fsoc">' + soc + '</div>' : '') + '</div>' +
      '<div><b>' + t('shopM') + '</b><a href="#produits">' + t('products') + '</a>' + cols + '</div>' +
      '<div><b>' + t('help') + '</b><span>💵 ' + t('cod') + '</span><span>↩️ ' + t('ret') + '</span><span>🛡️ ' + t('prot') + '</span></div>' +
      '<div><b>' + t('contact') + '</b>' + (S.phone ? '<a href="tel:' + esc(S.phone) + '">☎ ' + esc(S.phone) + '</a>' : '') + (S.governorate ? '<span>📍 ' + esc(S.governorate) + '</span>' : '') + '</div>' +
      '</div><div class="fbot"><div class="wrap">© ' + new Date().getFullYear() + ' ' + esc(S.name) + ' · ' + t('rights') + '</div>' + poweredBy() + '</div></footer>';
  }

  // ---- Sections « Pro »
  function waLink() { var w = String(st.whatsapp || S.phone || '').replace(/\D/g, ''); if (w.length === 8) w = '216' + w; return w ? 'https://wa.me/' + w : null; }
  function bestOf(kind, n) {
    var l = (S.products || []).slice();
    // 'best' : le serveur renvoie déjà les produits triés par ventes (sans le chiffre), on garde cet ordre.
    if (kind === 'promo') l = l.filter(function (p) { return off(p); });
    return l.slice(0, n);
  }
  function proSection(s) {
    var d = s.data || {}, P = S.products || [];
    switch (s.type) {
      case 'slides':
        var col = (S.collections || []).filter(function (c) { return String(c.id) === String(d.collection); })[0];
        var list = (col ? P.filter(function (p) { return (col.products || []).map(String).indexOf(String(p.id)) >= 0; }) : P.slice()).filter(function (p) { return (p.images || [])[0]; }).slice(0, 4);
        if (!list.length) return hero();
        return '<section class="slides" data-n="' + list.length + '">' + list.map(function (p, i) {
          return '<div class="sd' + (i ? '' : ' on') + '"><div class="wrap sdw"><div class="tx"><small>' + esc(i === 0 && d.title ? d.title : ((lang === 'ar' && p.category_ar) || p.category || S.name)) + '</small>' +
            '<h1>' + esc(i === 0 && st.title ? st.title : p.name) + '</h1><p>' + t('from') + ' <b>' + money(p.price) + '</b>' + (off(p) ? ' <s>' + money(p.old_price) + '</s>' : '') + '</p>' +
            '<a class="btn" data-go="/p/' + esc(p.id) + '" href="#">' + esc(d.button || t('shopNow')) + ' →</a></div><div class="im" style="' + bg(p.images[0]) + '"></div></div></div>';
        }).join('') + (list.length > 1 ? '<button class="arr prev" aria-label="prev">‹</button><button class="arr next" aria-label="next">›</button><div class="sdots">' +
          list.map(function (p, i) { return '<i class="' + (i ? '' : 'on') + '"></i>'; }).join('') + '</div>' : '') + '</section>';
      case 'features':
        return '<div class="wrap"><section class="feats">' + [['🚚', 'f1'], ['💵', 'f2'], ['↩️', 'f3'], ['🛡️', 'f4']].map(function (x) {
          return '<div><i>' + x[0] + '</i><b>' + t(x[1]) + '</b><small>' + t(x[1] + 's') + '</small></div>'; }).join('') + '</section></div>';
      case 'cats':
        var tiles = (S.collections || []).map(function (c) {
          var p = P.filter(function (x) { return (c.products || []).map(String).indexOf(String(x.id)) >= 0 && (x.images || [])[0]; })[0];
          return { href: '/c/' + c.id, name: c.name, n: (c.products || []).length, img: c.image || (p && p.images[0]) };
        });
        if (tiles.length < 2) {
          var seen = {}; tiles = [];
          P.forEach(function (p) { if (p.category_id != null && !seen[p.category_id]) { seen[p.category_id] = { href: null, cat: String(p.category_id), name: (lang === 'ar' && p.category_ar) || p.category, n: 0, img: (p.images || [])[0] }; tiles.push(seen[p.category_id]); } if (seen[p.category_id]) seen[p.category_id].n++; });
        }
        tiles = tiles.slice(0, 5);
        if (!tiles.length) return '';
        return '<div class="wrap">' + (d.title ? '<h2 class="sec">' + esc(d.title) + '</h2>' : '') + '<section class="bento n' + tiles.length + '" id="cols">' + tiles.map(function (x) {
          return '<a class="tile" href="#"' + (x.href ? ' data-go="' + esc(x.href) + '"' : ' data-cat="' + esc(x.cat) + '"') + ' style="' + bg(x.img) + '"><span><b>' + esc(x.name || '') + '</b><small>' + x.n + ' ' + t('items') + '</small><em>' + t('discover') + ' →</em></span></a>';
        }).join('') + '</section></div>';
      case 'tabs':
        var n = Math.max(4, Math.min(12, Number(d.limit) || 8));
        var tabs = [['new', t('newA'), P.slice(0, n)], ['best', t('best'), bestOf('best', n)], ['promo', t('promosT'), bestOf('promo', n)]].filter(function (x) { return x[2].length; });
        if (!tabs.length) return '';
        return '<div class="wrap"><section class="ptabs">' + (d.title ? '<h2 class="sec">' + esc(d.title) + '</h2>' : '') + '<div class="tbar">' + tabs.map(function (x, i) {
          return '<button data-tab="' + x[0] + '" class="' + (i ? '' : 'on') + '">' + esc(x[1]) + '</button>'; }).join('') + '</div>' +
          tabs.map(function (x, i) { return '<div class="tpane grid2' + (i ? '' : ' on') + '" data-pane="' + x[0] + '">' + x[2].map(function (p) { return cardPro(p); }).join('') + '</div>'; }).join('') + '</section></div>';
      case 'deal':
        var p = P.filter(function (x) { return String(x.id) === String(d.product); })[0] || bestOf('promo', 1)[0] || P[0];
        if (!p) return '';
        var end = d.ends_at ? Date.parse(d.ends_at.length <= 10 ? d.ends_at + 'T23:59:59' : d.ends_at) : Date.now() + 3 * 864e5;
        return '<div class="wrap"><section class="deal"><div class="dim" style="' + bg((p.images || [])[0]) + '">' + (off(p) ? '<span class="off">-' + off(p) + '%</span>' : '') + '</div><div class="dtx">' +
          '<small>' + esc(d.title || t('dealT')) + '</small><h2>' + esc(p.name) + '</h2>' + (d.body ? '<p>' + esc(d.body) + '</p>' : '') +
          '<div class="dpr">' + money(p.price) + (off(p) ? ' <s>' + money(p.old_price) + '</s>' : '') + '</div>' +
          (end > Date.now() ? '<div class="clock big4" data-end="' + end + '">' + clockBoxes(end) + '</div>' : '') +
          '<a class="btn"' + orderAttrs(p) + '>' + t('shopNow') + ' →</a></div></section></div>';
      case 'reviews':
        return '<div class="wrap" id="avis"><h2 class="sec">' + esc(d.title || t('reviewsT')) + '</h2>' +
          (S.ratings_count ? '<div class="rsum">★ ' + Number(S.rating || 0).toFixed(1) + ' <small>· ' + S.ratings_count + ' ' + t('reviews') + '</small></div>' : '') +
          '<section class="revs" data-revs="1">' + revsHtml() + '</section></div>';
      case 'gallery':
        var ims = []; P.forEach(function (p) { (p.images || []).forEach(function (u) { if (ims.length < 8) ims.push({ u: u, id: p.id }); }); });
        if (!ims.length) return '';
        var ig = (S.socials || {}).instagram;
        return '<div class="wrap"><h2 class="sec">' + esc(d.title || t('galleryT')) + '</h2><section class="gal8">' + ims.map(function (x) {
          return '<a href="#" data-go="/p/' + esc(x.id) + '" style="' + bg(x.u) + '"></a>'; }).join('') + '</section>' +
          (ig && /^https?:/.test(ig) ? '<div style="text-align:center;margin-top:12px"><a class="btn ghost" href="' + esc(ig) + '" target="_blank" rel="noopener">' + t('followUs') + ' · Instagram</a></div>' : '') + '</div>';
      case 'hours':
        var w2 = waLink();
        return '<div class="wrap"><section class="hours"><div><h2>' + esc(d.title || t('hoursT')) + '</h2>' + (d.body ? '<p>' + esc(d.body).replace(/\n/g, '<br>') + '</p>' : '') +
          (S.governorate ? '<p class="addr">📍 ' + esc(S.governorate) + '</p>' : '') + '</div><div class="hbtn">' +
          (S.phone ? '<a class="btn" href="tel:' + esc(S.phone) + '">☎ ' + t('callUs') + '</a>' : '') + (w2 ? '<a class="btn ghost" href="' + esc(w2) + '" target="_blank" rel="noopener">✆ WhatsApp</a>' : '') + '</div></section></div>';
      case 'product_hero':
        var hp = P.filter(function (x) { return String(x.id) === String(d.product); })[0] || P[0];
        if (!hp) return '';
        var him = (hp.images || []).length ? hp.images : [''];
        var vars = (hp.variants || []).map(function (v) { return '<span>' + esc(v.label || v.name || '') + '</span>'; }).join('');
        var low = hp.stock_level ? hp.stock_level === 'low' : (hp.stock != null && Number(hp.stock) > 0 && Number(hp.stock) <= 5);
        var st2 = low ? '<div class="low">🔥 ' + (hp.stock_level ? t('limited') : t('left').replace('{n}', hp.stock)) + '</div>' : '';
        return '<div class="wrap"><section class="phero" data-pid="' + esc(hp.id) + '"><div class="pg"><div class="ph main" style="' + bg(him[0]) + '">' + (off(hp) ? '<span class="off">-' + off(hp) + '%</span>' : '') + '</div>' +
          (him.length > 1 ? '<div class="thumbs">' + him.slice(0, 5).map(function (u, i) { return '<div class="ph' + (i ? '' : ' on') + '" data-img="' + esc(u) + '" style="' + bg(u) + '"></div>'; }).join('') + '</div>' : '') + '</div>' +
          '<div class="pi">' + (d.title ? '<small class="kick">' + esc(d.title) + '</small>' : '') + '<h1>' + esc(hp.name) + '</h1>' +
          (S.ratings_count ? '<div class="pstars">★★★★★ <small>' + Number(S.rating || 5).toFixed(1) + ' · ' + S.ratings_count + ' ' + t('reviews') + '</small></div>' : '') +
          '<div class="big">' + money(hp.price) + (off(hp) ? ' <s>' + money(hp.old_price) + '</s>' : '') + '</div>' +
          (d.body || hp.description ? '<p class="lead">' + esc(d.body || hp.description) + '</p>' : '') + (vars ? '<div class="vars">' + vars + '</div>' : '') + st2 +
          '<a class="btn xl"' + orderAttrs(hp) + '>' + esc(d.button || t('orderNow')) + ' · ' + money(hp.price) + '</a>' +
          '<ul class="ok"><li>💵 ' + t('cod') + '</li><li>🚚 ' + t('b2s') + '</li><li>🛡️ ' + t('prot') + '</li></ul></div></section></div>';
      case 'benefits':
        var lines = String(d.body || '').split(/\n+/).map(function (x) { return x.trim(); }).filter(Boolean).slice(0, 6);
        var items = lines.length ? lines.map(function (x) { var m = x.match(/^(\S+)\s+(.+?)(?:\s+[—:-]\s+(.+))?$/); return m ? [m[1], m[2], m[3] || ''] : ['✔', x, '']; })
          : [['🏅', t('b1'), t('b1s')], ['🚚', t('b2'), t('b2s')], ['💵', t('b3'), t('b3s')], ['🔁', t('b4'), t('b4s')]];
        return '<div class="wrap"><h2 class="sec">' + esc(d.title || t('whyT')) + '</h2><section class="bens n' + items.length + '">' + items.map(function (x) {
          return '<div><i>' + esc(x[0]) + '</i><b>' + esc(x[1]) + '</b>' + (x[2] ? '<small>' + esc(x[2]) + '</small>' : '') + '</div>'; }).join('') + '</section></div>';
      case 'specs':
        var sp = P.filter(function (x) { return String(x.id) === String(d.product); })[0] || P[0];
        if (!sp) return '';
        var rows = (Array.isArray(sp.specs) ? sp.specs : []).map(function (x) {
          return x && typeof x === 'object' ? [x.label || x.key || x.name || '', x.value || x.v || ''] : ['', String(x)]; }).filter(function (r) { return r[0] || r[1]; });
        return '<div class="wrap"><section class="specs2"><div><h2 class="sec">' + esc(d.title || t('descT')) + '</h2><p>' + esc(sp.description || '').replace(/\n/g, '<br>') + '</p></div>' +
          (rows.length ? '<div><h2 class="sec">' + t('specsT') + '</h2><table>' + rows.map(function (r) { return '<tr><th>' + esc(r[0]) + '</th><td>' + esc(r[1]) + '</td></tr>'; }).join('') + '</table></div>' : '') + '</section></div>';
      case 'newsletter':
        var w = waLink();
        return '<div class="wrap"><section class="news"><div><h2>' + esc(d.title || t('newsT')) + '</h2><p>' + esc(d.body || t('newsB')) + '</p></div>' +
          (w ? '<a class="btn" href="' + esc(w) + '" target="_blank" rel="noopener">✆ ' + esc(d.button || t('join')) + '</a>' : '') + '</section></div>';
    }
    return '';
  }
  var REVS = null;
  function revsHtml() {
    if (REVS === null) return '<div class="rv sk"></div><div class="rv sk"></div><div class="rv sk"></div>';
    var l = REVS.filter(function (r) { return r.comment; }).slice(0, 9);
    if (!l.length) return '<div class="rv"><p>' + t('reviewsT') + ' : ★ ' + Number(S.rating || 5).toFixed(1) + '</p></div>';
    return l.map(function (r) {
      return '<div class="rv"><div class="st">' + '★★★★★'.slice(0, Math.round(r.rating || 5)) + '<span>' + '★★★★★'.slice(Math.round(r.rating || 5)) + '</span></div><p>« ' + esc(r.comment) + ' »</p><b>' + esc(r.name || '') + ' <small>✓</small></b></div>';
    }).join('');
  }
  function loadRevs() {
    if (REVS !== null || !document.querySelector('[data-revs]')) return;
    if (demo) { REVS = [{ rating: 5, comment: 'Livraison rapide et produit conforme, je recommande !', name: 'Amira' }, { rating: 5, comment: 'Très belle qualité, emballage soigné.', name: 'Karim' }, { rating: 4, comment: 'Bon rapport qualité prix, le livreur était très gentil.', name: 'Sana' }]; paintRevs(); return; }
    REVS = [];
    fetch(SB.url + '/rest/v1/rpc/mk_store_reviews', { method: 'POST', headers: { apikey: SB.key, 'Content-Type': 'application/json', Authorization: 'Bearer ' + SB.key }, body: JSON.stringify({ p_merchant: S.id }) })
      .then(function (r) { return r.ok ? r.json() : []; }).then(function (l) { REVS = Array.isArray(l) ? l : []; paintRevs(); }).catch(function () { paintRevs(); });
  }
  function paintRevs() { Array.prototype.forEach.call(document.querySelectorAll('[data-revs]'), function (e) { e.innerHTML = revsHtml(); }); }
  function clockBoxes(end) {
    var s = Math.max(0, Math.floor((end - Date.now()) / 1000)), v = [Math.floor(s / 86400), Math.floor(s % 86400 / 3600), Math.floor(s % 3600 / 60), s % 60];
    var lb = lang === 'ar' ? ['يوم', 'ساعة', 'دقيقة', 'ثانية'] : ['jours', 'heures', 'min', 'sec'];
    return v.map(function (x, i) { return '<span><b>' + (x < 10 ? '0' : '') + x + '</b><small>' + lb[i] + '</small></span>'; }).join('');
  }

  function curCollection() { return R.kind === 'collection' ? (S.collections || []).filter(function (c) { return String(c.id) === R.id; })[0] : null; }
  function filtered() {
    var col = curCollection(), ids = col ? (col.products || []).map(String) : null;
    return (S.products || []).filter(function (p) {
      return (!ids || ids.indexOf(String(p.id)) >= 0) && (!cat || String(p.category_id) === cat) && (!query || (p.name + ' ' + (p.description || '')).toLowerCase().indexOf(query) >= 0);
    });
  }

  function moreBtn() {
    var left = Number(S.products_total || 0) - (S.products || []).length;
    return left > 0 && !cat && !query && R.kind === 'shop' ? '<div style="text-align:center;margin:18px 0"><button class="btn ghost" id="more">' + t('more') + ' (' + left + ')</button></div>' : '';
  }

  function productsHtml() { return productsInner() + moreBtn(); }

  function productsInner() {
    var ps = filtered();
    if (!ps.length) return '<div class="empty">' + t('none') + '</div>';
    switch (tpl.layout) {
      case 'magazine':
        return '<div class="magazine"><div class="lead">' + card(ps[0]) + '</div><div class="side">' + ps.slice(1, 5).map(function (p) { return card(p); }).join('') +
          '</div>' + (ps.length > 5 ? '<div class="rest">' + ps.slice(5).map(function (p) { return card(p); }).join('') + '</div>' : '') + '</div>';
      case 'catalog':
        return '<div class="catalog"><div class="rows">' + ps.map(function (p) { return card(p); }).join('') + '</div></div>';
      case 'carousel':
        return '<div class="carousel">' + ps.slice(0, 8).map(function (p) { return card(p); }).join('') + '</div>' +
          (ps.length > 8 ? '<div class="grid2">' + ps.slice(8).map(function (p) { return card(p); }).join('') + '</div>' : '');
      default:
        return '<div class="' + tpl.layout + '">' + ps.map(function (p) { return card(p); }).join('') + '</div>';
    }
  }

  function cats() {
    var seen = {}, out = [];
    (S.products || []).forEach(function (p) { if (p.category_id != null && !seen[p.category_id]) { seen[p.category_id] = 1; out.push({ id: String(p.category_id), name: (lang === 'ar' && p.category_ar) || p.category || '' }); } });
    return out;
  }

  function header() {
    var logo = S.logo ? '<img class="logo" src="' + esc(img(S.logo)) + '" alt="">' : '<div class="logo">' + esc((S.name || 'L').trim().charAt(0).toUpperCase()) + '</div>';
    var ann = st.announce ? (TH.marquee ? '<div class="ann mq"><div><span>' + esc(st.announce) + '</span><span>' + esc(st.announce) + '</span><span>' + esc(st.announce) + '</span></div></div>' : '<div class="ann">' + esc(st.announce) + '</div>') : '';
    if (TH.header === 'store') {
      var nav = '<a href="#top-site">' + t('home') + '</a><a href="#produits">' + t('shopM') + '</a>' + ((S.collections || []).length ? '<a href="#cols">' + t('collections') + '</a>' : '') +
        '<a href="#avis">' + t('avisM') + '</a><a href="#contact">' + t('contact') + '</a>';
      return ann + '<div class="strip"><div class="wrap"><span>🚚 ' + t('topStrip') + '</span>' + (S.phone ? '<a href="tel:' + esc(S.phone) + '">☎ ' + esc(S.phone) + '</a>' : '') + '</div></div>' +
        '<header class="top store" id="top-site"><div class="wrap"><button class="burger" id="burger" aria-label="' + t('menu') + '">☰</button>' + logo + '<div class="brand">' + esc(S.name) +
        (S.verified ? '<small><span class="vbadge">✓ ' + t('verified') + '</span></small>' : '') + '</div><nav id="nav">' + nav + '</nav>' +
        '<button class="ico" id="find" aria-label="' + t('search') + '">⌕</button><button class="lang" id="lang">' + t('switchTo') + '</button></div></header>';
    }
    return ann +
      '<header class="top"><div class="wrap">' + logo + '<div class="brand">' + esc(S.name) +
      (S.verified ? '<small><span class="vbadge">✓ ' + t('verified') + '</span></small>' : '') +
      '</div><button class="lang" id="lang">' + t('switchTo') + '</button></div></header>';
  }

  function hero() {
    var title = esc(st.title || S.name), sub = esc(st.subtitle || S.description || ''), first = (S.products || [])[0];
    var cover = S.cover || (first && (first.images || [])[0]);
    var cta = '<a class="btn" href="#produits">' + esc(st.button || t('products')) + '</a>';
    switch (tpl.hero) {
      case 'cover': return '<section class="hero cover" style="' + bg(cover) + '"><div class="in"><h1>' + title + '</h1>' + (sub ? '<p>' + sub + '</p>' : '') + cta + '</div></section>';
      case 'centered':
        return '<section class="hero centered">' + (S.logo ? '<img class="logo" src="' + esc(img(S.logo)) + '" alt="">' : '<div class="logo">' + esc((S.name || 'L').charAt(0)) + '</div>') +
          '<h1>' + title + '</h1>' + (sub ? '<p>' + sub + '</p>' : '') + cta + '</section>';
      case 'split': return '<section class="hero split"><div class="wrap"><div><h1>' + title + '</h1>' + (sub ? '<p>' + sub + '</p>' : '') + cta + '</div><div class="pic" style="' + bg(S.cover || (first && (first.images || [])[0]) || cover) + '"></div></div></section>';
      case 'banner': return '<div class="wrap"><section class="hero banner"><h1>' + title + '</h1>' + (sub ? '<p>' + sub + '</p>' : '') + cta + '</section></div>';
      case 'slider':
        var ims = (S.products || []).map(function (p) { return (p.images || [])[0]; }).filter(Boolean).slice(0, 5);
        if (S.cover) ims.unshift(S.cover); // la couverture choisie par le commerçant passe en premier
        if (!ims.length) ims = [''];
        return '<section class="hero slider">' + ims.map(function (u, i) { return '<div class="sl' + (i ? '' : ' on') + '" style="' + bg(u) + '"></div>'; }).join('') +
          '<div class="in"><h1>' + title + '</h1>' + (sub ? '<p>' + sub + '</p>' : '') + cta + '</div>' +
          (ims.length > 1 ? '<div class="dots">' + ims.map(function (u, i) { return '<i class="' + (i ? '' : 'on') + '"></i>'; }).join('') + '</div>' : '') + '</section>';
      case 'gradient':
        return '<section class="hero gradient"><div class="blob b1"></div><div class="blob b2"></div><div class="wrap in"><h1>' + title + '</h1>' + (sub ? '<p>' + sub + '</p>' : '') + cta + '</div></section>';
      case 'minimal': return '<div class="wrap"><section class="hero minimal"><h1>' + title + '</h1>' + (sub ? '<p>' + sub + '</p>' : '') + '</section></div>';
      default: return '';
    }
  }

  function trust() {
    if (st.show_trust === false) return '';
    return '<div class="wrap"><div class="trust">' +
      '<div><i>💵</i><span>' + t('cod') + '<small>' + t('codS') + '</small></span></div>' +
      '<div><i>✅</i><span>' + t('ver') + '<small>' + t('verS') + '</small></span></div>' +
      '<div><i>↩️</i><span>' + t('ret') + '<small>' + t('retS') + '</small></span></div>' +
      '<div><i>🛡️</i><span>' + t('prot') + '<small>' + t('protS') + '</small></span></div></div></div>';
  }

  function aboutBlock() {
    var socials = st.show_socials === false ? '' : socLinks();
    var rating = st.show_reviews !== false && S.ratings_count ? '<div class="stars">★ ' + Number(S.rating || 0).toFixed(1) + '<small>' + S.ratings_count + ' ' + t('reviews') + '</small></div>' : '';
    var about = st.about || S.description;
    if (!about && !rating && !socials) return '';
    return '<div class="wrap"><section class="about"><div><b>' + t('about') + '</b>' + (about ? '<p>' + esc(about) + '</p>' : '') +
      (socials ? '<div class="socials">' + socials + '</div>' : '') + '</div>' + rating + '</section></div>';
  }

  function landing() {
    var p = (S.products || [])[0];
    if (!p) return '<div class="wrap"><div class="empty">' + t('none') + '</div></div>';
    var ims = (p.images || []).length ? p.images : [''];
    var vars = (p.variants || []).map(function (v) { return '<span>' + esc(v.label || v.name || '') + '</span>'; }).join('');
    return '<div class="wrap"><section class="landing"><div class="gal"><div class="ph" id="main" style="' + bg(ims[0]) + '"></div>' +
      (ims.length > 1 ? '<div class="thumbs">' + ims.slice(0, 5).map(function (u) { return '<div class="ph" data-img="' + esc(u) + '" style="' + bg(u) + '"></div>'; }).join('') + '</div>' : '') +
      '</div><div>' + (S.verified ? '<span class="vbadge">✓ ' + t('verified') + '</span>' : '') + '<h1>' + esc(st.title || p.name) + '</h1>' +
      '<div class="big">' + money(p.price) + (off(p) ? '<s>' + money(p.old_price) + '</s>' : '') + '</div>' +
      (st.subtitle ? '<p><b>' + esc(st.subtitle) + '</b></p>' : '') + '<div class="desc">' + esc(p.description) + '</div>' +
      (vars ? '<div class="vars">' + vars + '</div>' : '') +
      '<ul class="ok"><li>💵 ' + t('cod') + '</li><li>✅ ' + t('ver') + '</li><li>🛡️ ' + t('prot') + '</li></ul>' +
      '<a class="btn" style="width:100%"' + orderAttrs(p) + '>' + esc(st.button || t('orderLena')) + ' · ' + money(p.price) + '</a></div></section></div>' +
      ((S.products || []).length > 1 ? '<div class="wrap"><h2 class="sec">' + t('products') + '</h2><div class="grid2">' + S.products.slice(1).map(function (x) { return card(x); }).join('') + '</div></div>' : '') +
      '<div class="sticky"><a class="btn"' + orderAttrs(p) + '>' + esc(st.button || t('orderLena')) + ' · ' + money(p.price) + '</a></div>';
  }

  function colImage(c) {
    if (c.image) return c.image;
    var first = (S.products || []).filter(function (p) { return (c.products || []).map(String).indexOf(String(p.id)) >= 0; })[0];
    return first && (first.images || [])[0];
  }
  function collectionsBlock(title) {
    var cs = (S.collections || []).filter(function (c) { return (c.products || []).length; });
    if (st.show_collections === false || !cs.length) return '';
    return '<div class="wrap"><h2 class="sec">' + esc(title || t('collections')) + '</h2><div class="cols">' + cs.map(function (c) {
      return '<a class="col" href="' + base() + '/c/' + encodeURIComponent(c.id) + location.search + '" data-go="/c/' + esc(c.id) + '"><div class="ph" style="' + bg(colImage(c)) + '"></div><b>' + esc(c.name) + '</b><small>' + (c.products || []).length + '</small></a>';
    }).join('') + '</div></div>';
  }

  function crumbs(label) {
    return '<div class="wrap crumbs"><a href="' + (base() || '/') + location.search + '" data-go="">' + esc(S.name) + '</a> › <span>' + esc(label) + '</span></div>';
  }

  function collectionPage() {
    var c = curCollection();
    if (!c) return crumbs('—') + '<div class="wrap"><div class="empty">' + t('none') + '</div></div>';
    return crumbs(c.name) + '<div class="wrap"><section class="hero minimal"><h1>' + esc(c.name) + '</h1>' + (c.description ? '<p>' + esc(c.description) + '</p>' : '') +
      '</section><div id="list">' + productsHtml() + '</div></div>';
  }

  var pcache = {};
  function productPage() {
    var p = (S.products || []).filter(function (x) { return String(x.id) === R.id; })[0] || pcache[R.id];
    if (!p && !demo) {
      var h = { apikey: SB.key, 'Content-Type': 'application/json', Authorization: 'Bearer ' + (token() || SB.key) };
      fetch(SB.url + '/rest/v1/rpc/mk_site_product', { method: 'POST', headers: h, body: JSON.stringify({ p_slug: slug, p_id: R.id }) })
        .then(function (r) { return r.ok ? r.json() : null; }).then(function (d) { pcache[R.id] = d || { missing: true }; render(); }).catch(function () {});
      return '<div class="boot"><div class="spin"></div></div>';
    }
    if (!p || p.missing) return crumbs('—') + '<div class="wrap"><div class="empty">' + t('notFoundP') + '</div></div>';
    var ims = (p.images || []).length ? p.images : [''];
    var vars = (p.variants || []).map(function (v) { return '<span>' + esc(v.label || v.name || '') + (v.price ? ' · ' + money(v.price) : '') + '</span>'; }).join('');
    var specs = Array.isArray(p.specs) ? p.specs : Object.keys(p.specs || {}).map(function (k) { return { label: k, value: p.specs[k] }; });
    var specRows = specs.filter(function (x) { return x && (x.label || x.k) && (x.value || x.v); }).map(function (x) { return '<tr><td>' + esc(x.label || x.k) + '</td><td>' + esc(x.value || x.v) + '</td></tr>'; }).join('');
    var col = (S.collections || []).filter(function (c) { return (c.products || []).map(String).indexOf(String(p.id)) >= 0; })[0];
    var rel = (S.products || []).filter(function (x) {
      return x.id !== p.id && (col ? (col.products || []).map(String).indexOf(String(x.id)) >= 0 : String(x.category_id) === String(p.category_id));
    }).slice(0, 4);
    if (rel.length < 4) rel = rel.concat((S.products || []).filter(function (x) { return x.id !== p.id && rel.indexOf(x) < 0; }).slice(0, 4 - rel.length));
    var out = p.stock != null && Number(p.stock) <= 0;
    document.title = p.name + ' · ' + S.name;
    return crumbs(p.name) + '<div class="wrap"><section class="landing"><div class="gal"><div class="ph" id="main" style="' + bg(ims[0]) + '"></div>' +
      (ims.length > 1 ? '<div class="thumbs">' + ims.slice(0, 8).map(function (u) { return '<div class="ph" data-img="' + esc(u) + '" style="' + bg(u) + '"></div>'; }).join('') + '</div>' : '') +
      '</div><div>' + (S.verified ? '<span class="vbadge">✓ ' + t('verified') + '</span>' : '') + '<h1>' + esc(p.name) + '</h1>' +
      '<div class="big">' + money(p.price) + (off(p) ? '<s>' + money(p.old_price) + '</s>' : '') + '</div>' +
      '<p><b>' + (out ? t('soldOut') : t('inStock')) + '</b></p>' +
      (vars ? '<b>' + t('options') + '</b><div class="vars">' + vars + '</div>' : '') +
      (p.description ? '<div class="desc" style="margin-top:12px">' + esc(p.description) + '</div>' : '') +
      (specRows ? '<h3 style="margin:18px 0 6px">' + t('specs') + '</h3><table class="specs">' + specRows + '</table>' : '') +
      '<ul class="ok"><li>💵 ' + t('cod') + '</li><li>✅ ' + t('ver') + '</li><li>🛡️ ' + t('prot') + '</li></ul>' +
      (out ? '' : '<a class="btn" style="width:100%"' + orderAttrs(p) + '>' + esc(st.button || t('orderLena')) + ' · ' + money(p.price) + '</a>') +
      (window.LENA_CHAT && !EMBED ? '<button type="button" class="ask-q" data-ask="' + esc(p.id) + '">' + esc(window.LENA_CHAT.label()) + '</button>' : '') +
      '</div></section>' + (rel.length ? '<h2 class="sec">' + t('related') + '</h2><div class="grid2">' + rel.map(function (x) { return card(x); }).join('') + '</div>' : '') +
      '</div>' + (out ? '' : '<div class="sticky"><a class="btn"' + orderAttrs(p) + '>' + esc(st.button || t('orderLena')) + ' · ' + money(p.price) + '</a></div>');
  }

  // LENA Studio : sections dans l'ordre choisi par le commerçant
  var DEFAULT_SECTIONS = [{ type: 'hero' }, { type: 'trust' }, { type: 'collections' }, { type: 'products' }, { type: 'about' }];
  function ytId(u) { var m = String(u || '').match(/(?:youtu\.be\/|v=|embed\/|shorts\/)([A-Za-z0-9_-]{6,15})/); return m ? m[1] : null; }
  function linkAttr(l) { return l ? (/^\/b\//.test(l) ? ' href="' + esc(l) + '"' : ' href="' + esc(l) + '" target="_blank" rel="noopener"') : ' href="#produits" data-scroll="1"'; }
  function section(s) {
    var d = s.data || {};
    switch (s.type) {
      case 'hero': return hero();
      case 'trust': return trustInner();
      case 'collections': return collectionsBlock(d.title);
      case 'about': return aboutBlock();
      case 'products': return productsSection(d.title);
      case 'slides': case 'features': case 'cats': case 'tabs': case 'deal': case 'reviews': case 'gallery': case 'newsletter':
      case 'hours': case 'product_hero': case 'benefits': case 'specs': return proSection(s);
      case 'text':
        return '<div class="wrap"><section class="txt' + (d.align === 'center' ? ' c' : '') + '">' + (d.title ? '<h2 class="sec">' + esc(d.title) + '</h2>' : '') +
          (d.body ? '<p>' + esc(d.body).replace(/\n/g, '<br>') + '</p>' : '') + '</section></div>';
      case 'faq':
        var it = (d.items || []).filter(function (x) { return x && x.q; });
        if (!it.length) return '';
        return '<div class="wrap"><h2 class="sec">' + esc(d.title || t('faq')) + '</h2><div class="faq">' + it.map(function (x) {
          return '<details><summary>' + esc(x.q) + '</summary><p>' + esc(x.a || '').replace(/\n/g, '<br>') + '</p></details>'; }).join('') + '</div></div>';
      case 'banner':
        return '<div class="wrap"><a class="bnr"' + linkAttr(d.link) + ' style="' + bg(d.image) + '"><div class="in">' + (d.title ? '<h2>' + esc(d.title) + '</h2>' : '') +
          (d.body ? '<p>' + esc(d.body) + '</p>' : '') + (d.button ? '<span class="btn">' + esc(d.button) + '</span>' : '') + '</div></a></div>';
      case 'countdown':
        var end = d.ends_at ? Date.parse(d.ends_at.length <= 10 ? d.ends_at + 'T23:59:59' : d.ends_at) : NaN;
        if (!(end > Date.now())) return '';
        return '<div class="wrap"><section class="cd"><div><h2>' + esc(d.title || '') + '</h2>' + (d.body ? '<p>' + esc(d.body) + '</p>' : '') + '</div>' +
          '<div class="clock" data-end="' + end + '"><small>' + t('ends') + '</small><b>' + clockText(end) + '</b></div></section></div>';
      case 'video':
        var id = ytId(d.url); if (!id) return '';
        return '<div class="wrap">' + (d.title ? '<h2 class="sec">' + esc(d.title) + '</h2>' : '') + '<div class="vid"><iframe src="https://www.youtube-nocookie.com/embed/' + esc(id) +
          '" title="video" loading="lazy" allow="encrypted-media; picture-in-picture" allowfullscreen></iframe></div></div>';
      case 'featured':
        var p = (S.products || []).filter(function (x) { return String(x.id) === String(d.product); })[0];
        if (!p) return '';
        return '<div class="wrap"><section class="feat">' + '<div class="pic" style="' + bg((p.images || [])[0]) + '"></div><div>' + (d.title ? '<small>' + esc(d.title) + '</small>' : '') +
          '<h2>' + esc(p.name) + '</h2>' + priceHtml(p) + (d.body ? '<p>' + esc(d.body) + '</p>' : '') +
          '<a class="btn" data-go="/p/' + esc(p.id) + '" href="#">' + t('details') + '</a></div></section></div>';
    }
    return '';
  }
  function clockText(end) {
    var s = Math.max(0, Math.floor((end - Date.now()) / 1000)), dd = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60), x = s % 60;
    var p2 = function (n) { return (n < 10 ? '0' : '') + n; };
    return (dd ? dd + t('d') + ' ' : '') + p2(h) + ':' + p2(m) + ':' + p2(x);
  }
  setInterval(function () { Array.prototype.forEach.call(document.querySelectorAll('.clock[data-end]'), function (c) { var e = Number(c.getAttribute('data-end')); if (c.classList.contains('big4')) c.innerHTML = clockBoxes(e); else c.querySelector('b').textContent = clockText(e); }); }, 1000);
  function trustInner() { var k = st.show_trust; st.show_trust = true; var h = trust(); st.show_trust = k; return h; }

  // Mode éditeur (LENA Studio visuel) : chaque section est entourée d'un cadre sélectionnable et déplaçable
  var EMBED = Q.get('embed') !== null;
  // Panier LENA sur le site du commerçant (widget.js) : la boutique s'ouvre dans un panneau, la commande passe par LENA
  var WIDGET = Q.get('w') !== null && window.parent !== window;
  if (WIDGET) document.documentElement.classList.add('lena-w');
  var SEC_FR = { hero: 'Bannière d\u2019accueil', trust: 'Garanties', collections: 'Collections', products: 'Produits', featured: 'Produit vedette',
    banner: 'Bannière image', countdown: 'Compte à rebours', text: 'Texte', faq: 'Questions', video: 'Vidéo', about: 'À propos',
    hours: 'Horaires et adresse', product_hero: 'Produit en vedette', benefits: 'Avantages', specs: 'Description et caractéristiques', slides: 'Diaporama Pro', features: 'Atouts', cats: 'Catégories', tabs: 'Onglets produits', deal: 'Offre de la semaine', reviews: 'Avis clients', gallery: 'Galerie', newsletter: 'Bandeau WhatsApp' };
  function edWrap(i, s, html) {
    var hidden = s.on === false;
    if (!html) html = '<div class="wrap"><div class="ed-empty">' + esc(SEC_FR[s.type] || s.type) + ' · ' + (hidden ? 'masquée' : 'à compléter') + '</div></div>';
    return '<div class="ed-sec' + (hidden ? ' ed-off' : '') + '" data-i="' + i + '" draggable="true"><div class="ed-bar"><b>' + esc(SEC_FR[s.type] || s.type) + '</b>' +
      '<button data-a="up" title="Monter">' + edIc('up') + '</button><button data-a="down" title="Descendre">' + edIc('down') + '</button><button data-a="dup" title="Dupliquer">' + edIc('copy') + '</button>' +
      '<button data-a="hide" title="' + (hidden ? 'Afficher' : 'Masquer') + '">' + edIc(hidden ? 'eyeOff' : 'eye') + '</button><button data-a="del" title="Supprimer">' + edIc('trash') + '</button></div>' + html + '</div>';
  }
  // Petites icônes de la barre d'édition (même style que LENA Studio)
  var ED_IC = { up: '<path d="m6 15 6-6 6 6"/>', down: '<path d="m6 9 6 6 6-6"/>',
    copy: '<rect x="8.5" y="8.5" width="12" height="12" rx="2.5"/><path d="M15.5 8.5V6a2.5 2.5 0 0 0-2.5-2.5H6A2.5 2.5 0 0 0 3.5 6v7A2.5 2.5 0 0 0 6 15.5h2.5"/>',
    eye: '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12Z"/><circle cx="12" cy="12" r="2.8"/>',
    eyeOff: '<path d="M10 5.7c.6-.1 1.3-.2 2-.2 6 0 9.5 6.5 9.5 6.5a17 17 0 0 1-2.6 3.4M6.3 7.2C3.9 8.9 2.5 12 2.5 12S6 18.5 12 18.5c1.8 0 3.3-.5 4.6-1.3"/><path d="m3.5 3.5 17 17M9.9 9.9a2.8 2.8 0 0 0 4.2 4.2"/>',
    trash: '<path d="M4 7h16M9.5 7V4.5h5V7M6 7l1 13h10l1-13"/><path d="M10 11v5M14 11v5"/>' };
  function edIc(k) { return '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' + ED_IC[k] + '</svg>'; }
  function shopBody() {
    var secs = Array.isArray(st.sections) && st.sections.length ? st.sections : (tpl.sections ? tpl.sections.map(function (k) { return { type: k, on: true, data: {} }; }) : null);
    if (EMBED && secs) {
      return secs.map(function (s, i) { return s ? edWrap(i, s, s.on === false ? '' : section(s)) : ''; }).join('') + '<div class="ed-drop-end" data-i="' + secs.length + '">+ Déposez une section ici</div>';
    }
    if (!secs) return hero() + trust() + collectionsBlock() + productsSection() + aboutBlock();
    var done = false, html = secs.filter(function (s) { return s && s.on !== false; }).map(function (s) {
      if (s.type === 'products') { if (done) return ''; done = true; }
      if (s.type === 'product_hero') done = true;
      return section(s);
    }).join('');
    return html + (done ? '' : productsSection(tpl.pro ? t('products') : undefined));
  }

  function shop() { return shopBody(); }

  function productsSection(title) {
    var cs = cats(), showCats = st.show_categories !== false && cs.length > 1, showSearch = st.show_search !== false && (S.products || []).length > 6;
    var chips = showCats ? (tpl.layout === 'catalog'
      ? '<div class="catalog"><div class="tabs"><button class="tab' + (!cat ? ' on' : '') + '" data-cat="">' + t('all') + '</button>' + cs.map(function (c) { return '<button class="tab' + (cat === c.id ? ' on' : '') + '" data-cat="' + esc(c.id) + '">' + esc(c.name) + '</button>'; }).join('') + '</div></div>'
      : '<div class="chips"><button class="chip' + (!cat ? ' on' : '') + '" data-cat="">' + t('all') + '</button>' + cs.map(function (c) { return '<button class="chip' + (cat === c.id ? ' on' : '') + '" data-cat="' + esc(c.id) + '">' + esc(c.name) + '</button>'; }).join('') + '</div>') : '';
    return '<div class="wrap" id="produits">' +
      (showSearch ? '<div class="tools"><input class="search" id="q" type="search" placeholder="' + t('search') + '" value="' + esc(query) + '"></div>' : '') +
      (title ? '<h2 class="sec">' + esc(title) + '</h2>' : tpl.hero === 'none' || tpl.hero === 'cover' || tpl.hero === 'centered' || tpl.hero === 'split' ? '<h2 class="sec">' + t('products') + '</h2>' : '') +
      chips + '<div id="list">' + productsHtml() + '</div></div>';
  }

  function render() {
    var wa = (st.show_whatsapp !== false) && (st.whatsapp || S.phone) ? String(st.whatsapp || S.phone).replace(/\D/g, '') : '';
    if (wa && wa.length === 8) wa = '216' + wa;
    app.innerHTML = (draftMode ? '<div class="preview">' + t('draft') + '</div>' : previewing && Q.get('nobadge') === null ? '<div class="preview">' + t('preview') + ' · ' + esc(lang === 'ar' ? tpl.ar : tpl.fr) + '</div>' : '') +
      header() + (R.kind === 'product' ? productPage() : R.kind === 'collection' ? collectionPage() : tpl.layout === 'landing' ? landing() : shop()) +
      footer() +
      (wa ? '<a class="wa" href="https://wa.me/' + wa + '" target="_blank" rel="noopener" aria-label="WhatsApp">✆</a>' : '');
    bind();
    fx();
    motion();
    if (R.kind === 'shop') document.title = S.name + ' · LENA';
    pixels();
    var key = R.kind + ':' + R.id;
    if (render.last !== key) {
      render.last = key;
      pix('PageView');
      if (R.kind === 'product') {
        var p = (S.products || []).filter(function (x) { return String(x.id) === R.id; })[0] || pcache[R.id];
        if (p && !p.missing) { pix('ViewContent', p); track('product'); } else render.last = null;
      }
    }
  }

  // Effets : diaporama de la bannière, apparition au défilement
  var slideTimer = null, io = null;
  var sdTimer = null;
  // Photos chargées seulement quand elles approchent de l'écran (plus rapide, moins de data mobile)
  var lzObs = null;
  function lazyBg(rootEl) {
    if (!('IntersectionObserver' in window)) return;
    if (!lzObs) lzObs = new IntersectionObserver(function (es) {
      es.forEach(function (e) { if (e.isIntersecting) { var el = e.target; el.style.backgroundImage = el.getAttribute('data-lz'); el.removeAttribute('data-lz'); lzObs.unobserve(el); } });
    }, { rootMargin: '700px 0px' });
    Array.prototype.forEach.call((rootEl || document).querySelectorAll('.card .ph, .card.mi .ph, .gal8 .ph, .co-im, .col .ph, .bento .ph'), function (el) {
      var b = el.style.backgroundImage; if (!b || b === 'none' || el.hasAttribute('data-lz')) return;
      el.setAttribute('data-lz', b); el.style.backgroundImage = 'none'; lzObs.observe(el);
    });
  }
  function fx() {
    lazyBg(app);
    clearInterval(slideTimer); clearInterval(sdTimer);
    Array.prototype.forEach.call(document.querySelectorAll('.slides'), function (box) {
      var sl = box.querySelectorAll('.sd'), dots = box.querySelectorAll('.sdots i'), k = 0;
      function show(n) { sl[k].classList.remove('on'); if (dots[k]) dots[k].classList.remove('on'); k = (n + sl.length) % sl.length; sl[k].classList.add('on'); if (dots[k]) dots[k].classList.add('on'); }
      var nx = box.querySelector('.next'), pv = box.querySelector('.prev');
      if (nx) nx.onclick = function (e) { e.preventDefault(); show(k + 1); };
      if (pv) pv.onclick = function (e) { e.preventDefault(); show(k - 1); };
      Array.prototype.forEach.call(dots, function (d, i) { d.onclick = function () { show(i); }; });
      if (sl.length > 1) sdTimer = setInterval(function () { show(k + 1); }, 5200);
    });
    Array.prototype.forEach.call(document.querySelectorAll('.ptabs'), function (box) {
      Array.prototype.forEach.call(box.querySelectorAll('[data-tab]'), function (b) {
        b.onclick = function (e) {
          e.preventDefault(); var k2 = b.getAttribute('data-tab');
          Array.prototype.forEach.call(box.querySelectorAll('[data-tab]'), function (x) { x.classList.toggle('on', x === b); });
          Array.prototype.forEach.call(box.querySelectorAll('[data-pane]'), function (x) { x.classList.toggle('on', x.getAttribute('data-pane') === k2); x.querySelectorAll('.card').forEach(function (c) { c.classList.add('vis'); }); });
        };
      });
    });
    var bu = document.getElementById('burger'), nav = document.getElementById('nav');
    if (bu && nav) { bu.onclick = function () { nav.classList.toggle('open'); }; nav.onclick = function () { nav.classList.remove('open'); }; }
    var fd = document.getElementById('find');
    if (fd) fd.onclick = function () { var q = document.getElementById('q'), el = document.getElementById('produits'); if (el) el.scrollIntoView({ behavior: 'smooth' }); if (q) setTimeout(function () { q.focus(); }, 400); };
    loadRevs();
    Array.prototype.forEach.call(document.querySelectorAll('.phero .thumbs .ph'), function (tn) {
      tn.onclick = function (e) { e.stopPropagation(); var box = tn.closest('.phero'); box.querySelector('.ph.main').style.backgroundImage = tn.style.backgroundImage;
        box.querySelectorAll('.thumbs .ph').forEach(function (x) { x.classList.toggle('on', x === tn); }); };
    });
    var sb = document.getElementById('sbuy'); if (sb) sb.remove();
    var ph = document.querySelector('.phero');
    if (TH.sticky_buy && ph && R.kind === 'shop' && !EMBED) {
      var pp = (S.products || []).filter(function (x) { return String(x.id) === ph.getAttribute('data-pid'); })[0];
      if (pp) {
        var bar = document.createElement('div'); bar.id = 'sbuy';
        bar.innerHTML = '<div><b>' + esc(pp.name) + '</b><span>' + money(pp.price) + '</span></div><a class="btn"' + orderAttrs(pp) + '>' + t('orderNow') + '</a>';
        document.body.appendChild(bar);
        var hb = ph.querySelector('.btn.xl');
        var o2 = new IntersectionObserver(function (es) { bar.classList.toggle('on', !es[0].isIntersecting); }); if (hb) o2.observe(hb);
        bar.querySelector('a').addEventListener('click', function (e) { if (window.LENA_CART) { e.preventDefault(); track('order'); window.LENA_CART.add(pp); } });
      }
    }
    var sl = document.querySelectorAll('.hero.slider .sl'), dots = document.querySelectorAll('.hero.slider .dots i'), k = 0;
    if (sl.length > 1) slideTimer = setInterval(function () {
      sl[k].classList.remove('on'); if (dots[k]) dots[k].classList.remove('on');
      k = (k + 1) % sl.length; sl[k].classList.add('on'); if (dots[k]) dots[k].classList.add('on');
    }, 4200);
    if (io) io.disconnect();
    var els = document.querySelectorAll('.card,h2.sec,.trust>div,.about,.bnr,.feat,.cd,.faq,.txt,.phero .pg,.phero .pi,.bens>div,.rv,.feats>div,.bento>*,.news,.deal,.hours,.specs2>div,.col,.gal8>*');
    if (TH.anim === false || !('IntersectionObserver' in window)) { Array.prototype.forEach.call(els, function (e) { e.classList.add('vis'); }); return; }
    io = new IntersectionObserver(function (es) { es.forEach(function (e) { if (e.isIntersecting) { e.target.classList.add('vis'); io.unobserve(e.target); } }); }, { rootMargin: '0px 0px -6% 0px' });
    Array.prototype.forEach.call(els, function (e, i) { e.style.setProperty('--d', (i % 8) * 45 + 'ms'); io.observe(e); });
  }

  // Petits effets de mouvement : barre de lecture, en-tête au défilement, parallaxe de la bannière, transition de page
  var motionOn = false;
  function motion() {
    if (EMBED || TH.anim === false) return;
    app.classList.remove('pg-in'); void app.offsetWidth; app.classList.add('pg-in');
    if (motionOn) { onScroll(); return; }
    motionOn = true;
    var bar = document.createElement('div'); bar.id = 'lena-prog'; document.body.appendChild(bar);
    window.addEventListener('scroll', onScroll, { passive: true }); onScroll();
  }
  var ticking = false;
  function onScroll() {
    if (ticking) return; ticking = true;
    requestAnimationFrame(function () {
      ticking = false;
      var y = window.scrollY, h = document.documentElement.scrollHeight - window.innerHeight;
      var bar = document.getElementById('lena-prog'); if (bar) bar.style.setProperty('--p', h > 0 ? Math.min(1, y / h) : 0);
      var top = document.querySelector('.top'); if (top) top.classList.toggle('scrolled', y > 10);
      var hero = document.querySelector('.hero .in, .hero.cover > .wrap, .hero.slider .in');
      if (hero && y < 700 && !matchMedia('(prefers-reduced-motion: reduce)').matches) hero.style.transform = 'translateY(' + (y * 0.18) + 'px)';
    });
  }
  function rerenderList() { var l = document.getElementById('list'); if (l) { l.innerHTML = productsHtml(); bindCards(l); bindMore(); fx(); } }

  function bindMore() {
    var b = document.getElementById('more');
    if (!b) return;
    b.onclick = function () {
      b.disabled = true;
      var h = { apikey: SB.key, 'Content-Type': 'application/json', Authorization: 'Bearer ' + (token() || SB.key) };
      fetch(SB.url + '/rest/v1/rpc/mk_site_products', { method: 'POST', headers: h, body: JSON.stringify({ p_slug: slug, p_offset: (S.products || []).length, p_limit: 60 }) })
        .then(function (r) { return r.ok ? r.json() : []; })
        .then(function (l) { S.products = (S.products || []).concat(l || []); if (!l || !l.length) S.products_total = S.products.length; rerenderList(); })
        .catch(function () { b.disabled = false; });
    };
  }

  function bindCards(root) {
    Array.prototype.forEach.call(root.querySelectorAll('.card'), function (c) {
      c.addEventListener('click', function (e) {
        var q = e.target.closest && e.target.closest('.add, .qa .go2');
        var p = (S.products || []).filter(function (x) { return String(x.id) === c.getAttribute('data-id'); })[0];
        if (q && window.LENA_CART && p && !EMBED) { e.preventDefault(); e.stopPropagation(); track('order'); window.LENA_CART.add(p); return; }
        go(base() + '/p/' + encodeURIComponent(c.getAttribute('data-id')));
      });
    });
  }

  function bind() {
    document.getElementById('lang').onclick = function () { lang = lang === 'ar' ? 'fr' : 'ar'; safeSet('lena_site_lang', lang); setup(S); render(); if (window.LENA_CART) window.LENA_CART.setLang(lang); if (window.LENA_CHAT) window.LENA_CHAT.setLang(lang); };
    var q = document.getElementById('q');
    if (q) q.oninput = function () { query = q.value.trim().toLowerCase(); rerenderList(); };
    Array.prototype.forEach.call(document.querySelectorAll('[data-cat]'), function (b) {
      b.onclick = function () { cat = b.getAttribute('data-cat') || null; render(); var el = document.getElementById('produits'); if (el) el.scrollIntoView({ block: 'start' }); };
    });
    Array.prototype.forEach.call(document.querySelectorAll('.thumbs .ph'), function (th) {
      th.onclick = function () { document.getElementById('main').setAttribute('style', bg(th.getAttribute('data-img'))); };
    });
    bindCards(document);
    bindMore();
    Array.prototype.forEach.call(document.querySelectorAll('[data-scroll]'), function (a) {
      a.onclick = function (e) { e.preventDefault(); var el = document.getElementById('produits'); if (el) el.scrollIntoView({ behavior: 'smooth' }); };
    });
    Array.prototype.forEach.call(document.querySelectorAll('[data-go]'), function (a) {
      a.onclick = function (e) { e.preventDefault(); go(base() + a.getAttribute('data-go')); };
    });
    Array.prototype.forEach.call(document.querySelectorAll('[data-ask]'), function (b) {
      b.onclick = function () { var id = b.getAttribute('data-ask'); var p = (S.products || []).filter(function (x) { return String(x.id) === id; })[0] || pcache[id]; if (window.LENA_CHAT) window.LENA_CHAT.open(p); };
    });
    Array.prototype.forEach.call(document.querySelectorAll('[data-order]'), function (a) {
      a.addEventListener('click', function (e) {
        var id = a.getAttribute('data-order');
        var p = (S.products || []).filter(function (x) { return String(x.id) === id; })[0] || pcache[id];
        track('order'); pix('InitiateCheckout', p);
        if (window.LENA_CART && p && !EMBED) { e.preventDefault(); e.stopPropagation(); window.LENA_CART.add(p); }
      });
    });
  }

  // Aperçu sur 3 écrans : /b/<nom>?devices (avec les autres paramètres)
  if (Q.get('devices') !== null) {
    var qs = new URLSearchParams(location.search); qs.delete('devices'); qs.set('nobadge', '');
    var src = location.pathname + '?' + qs.toString();
    document.documentElement.style.setProperty('--bg', '#1B2333');
    var dev = [['phone', 390, 760], ['tablet', 820, 1000], ['desktop', 1366, 860]];
    app.innerHTML = '<div class="devices">' + dev.map(function (x) {
      return '<figure class="dv dv-' + x[0] + '" style="--w:' + x[1] + ';--h:' + x[2] + '"><div class="sc"><iframe src="' + esc(src) + '" width="' + x[1] + '" height="' + x[2] + '" title="' + x[0] + '"></iframe></div><figcaption>' + t(x[0]) + ' · ' + x[1] + 'px</figcaption></figure>';
    }).join('') + '</div>';
    var fit = function () { Array.prototype.forEach.call(document.querySelectorAll('.dv'), function (f) {
      var w = Number(f.style.getPropertyValue('--w')), h = Number(f.style.getPropertyValue('--h')), avail = f.clientWidth, k = Math.min(1, avail / w);
      var sc = f.querySelector('.sc'); sc.style.height = (h * k) + 'px'; f.querySelector('iframe').style.transform = 'scale(' + k + ')';
    }); };
    window.addEventListener('resize', fit); setTimeout(fit, 0);
    return;
  }

  function post(m) { try { parent.postMessage(m, location.origin); } catch (e) { /* rien */ } }
  var sel = -1;
  function edBind() {
    if (!EMBED) return;
    // Pas de navigation dans l'éditeur
    document.addEventListener('click', function (e) {
      var a = e.target.closest && e.target.closest('a,.card,button');
      if (a && !a.closest('.ed-bar')) e.preventDefault();
    }, true);
    app.addEventListener('click', function (e) {
      var b = e.target.closest('.ed-bar button');
      var box = e.target.closest('.ed-sec');
      if (!box) return;
      var i = Number(box.getAttribute('data-i'));
      if (b) { e.preventDefault(); post({ type: 'lena-act', act: b.getAttribute('data-a'), i: i }); return; }
      post({ type: 'lena-select', i: i });
    });
    var dragFrom = null, over = null;
    function clearOver() { if (over) { over.classList.remove('ed-over-top', 'ed-over-bottom'); over = null; } }
    app.addEventListener('dragstart', function (e) {
      var box = e.target.closest && e.target.closest('.ed-sec'); if (!box) return;
      dragFrom = Number(box.getAttribute('data-i')); e.dataTransfer.effectAllowed = 'move';
      try { e.dataTransfer.setData('text/plain', 'lena-move:' + dragFrom); } catch (x) { /* rien */ }
      box.classList.add('ed-dragging');
    });
    app.addEventListener('dragend', function () { dragFrom = null; clearOver(); Array.prototype.forEach.call(document.querySelectorAll('.ed-dragging'), function (x) { x.classList.remove('ed-dragging'); }); });
    function target(e) {
      var box = e.target.closest && e.target.closest('.ed-sec,.ed-drop-end'); if (!box) return null;
      var i = Number(box.getAttribute('data-i'));
      if (box.classList.contains('ed-sec')) { var r = box.getBoundingClientRect(); if (e.clientY > r.top + r.height / 2) i += 1; }
      return { box: box, at: i, bottom: box.classList.contains('ed-sec') && i > Number(box.getAttribute('data-i')) };
    }
    app.addEventListener('dragover', function (e) {
      var tg = target(e); if (!tg) return;
      e.preventDefault(); clearOver(); over = tg.box; over.classList.add(tg.bottom ? 'ed-over-bottom' : 'ed-over-top');
    });
    app.addEventListener('drop', function (e) {
      var tg = target(e); clearOver(); if (!tg) return; e.preventDefault();
      var data = ''; try { data = e.dataTransfer.getData('text/plain') || ''; } catch (x) { /* rien */ }
      if (data.indexOf('lena-add:') === 0) post({ type: 'lena-add', kind: data.slice(9), at: tg.at });
      else if (dragFrom !== null) post({ type: 'lena-move', from: dragFrom, to: tg.at });
      dragFrom = null;
    });
    window.addEventListener('message', function (e) {
      if (e.origin !== location.origin || !e.data || !S) return;
      if (e.data.type === 'lena-site') {
        var y = window.scrollY; S.site = e.data.site; setup(S); render(); window.scrollTo(0, y); mark();
      } else if (e.data.type === 'lena-brand') {
        var y2 = window.scrollY; S.logo = e.data.logo || null; S.cover = e.data.cover || null; setup(S); render(); window.scrollTo(0, y2); mark();
      } else if (e.data.type === 'lena-socials') {
        var y3 = window.scrollY; S.socials = e.data.socials || {}; setup(S); render(); window.scrollTo(0, y3); mark();
      } else if (e.data.type === 'lena-sel') { sel = e.data.i; mark(true); }
    });
  }
  function mark(scroll) {
    Array.prototype.forEach.call(document.querySelectorAll('.ed-sec'), function (x) {
      var on = Number(x.getAttribute('data-i')) === sel; x.classList.toggle('ed-sel', on);
      if (on && scroll) x.scrollIntoView({ behavior: 'smooth', block: 'center' });
    });
  }
  if (EMBED) { previewing = true; document.documentElement.classList.add('ed'); }

  load().then(function (d) {
    if (EMBED) { edBind(); post({ type: 'lena-ready' }); }
    if (!d || !d.name) {
      document.documentElement.style.setProperty('--bg', '#F4F6FA'); document.documentElement.style.setProperty('--muted', '#5B6B82');
      app.innerHTML = '<div class="empty" style="min-height:80vh;display:grid;place-items:center"><div><h2>LENA</h2><p>' + t('notFound') + '</p><a class="btn" style="background:#F26B21;color:#fff" href="/">LENA</a></div></div>';
      return;
    }
    setup(d); render(); track('visit');
    // Panier et commande sur le site : toute commande est enregistrée dans LENA
    if (window.LENA_CART && !EMBED && !previewing) {
      window.LENA_CART.init({ merchant: { id: S.id, name: S.name, slug: slug, wa: (st.show_whatsapp !== false) ? (st.whatsapp || S.phone || '') : '' }, products: S.products || [], lang: lang, demo: demo,
        onOrder: function (r, info) { pixOrder(r, info); if (WIDGET) window.parent.postMessage({ type: 'lena-w-order' }, '*'); },
        onCount: WIDGET ? function (n) { window.parent.postMessage({ type: 'lena-w-count', n: n }, '*'); } : null });
      if (WIDGET) {
        window.parent.postMessage({ type: 'lena-w-ready', color: (TH && TH.color) || null, name: S.name }, '*');
        // Bouton « Ajouter au panier » du site du commerçant → le produit part dans le panier LENA
        window.addEventListener('message', function (e) {
          var m = e.data || {};
          if (m.type === 'lena-w-add' && m.id) {
            var p = (S.products || []).filter(function (x) { return String(x.id) === String(m.id) || String(x.slug || '') === String(m.id); })[0];
            if (p) { track('order'); window.LENA_CART.add(p); } else go('/p/' + encodeURIComponent(m.id));
          } else if (m.type === 'lena-w-cart') { window.LENA_CART.open(); }
        });
      }
    }
    // Lien de commande (lena.tn/p/<id> → ?buy) : le produit s'ouvre et part directement dans le panier
    if (window.LENA_CART && !EMBED && !previewing && R.kind === 'product' && Q.has('buy')) {
      try { history.replaceState({}, '', location.pathname); } catch (e) { /* rien */ }
      var tries = 0, pid = R.id;
      (function buy() {
        var p = (S.products || []).filter(function (x) { return String(x.id) === pid; })[0] || pcache[pid];
        if (!p || p.missing) { if (++tries < 15) setTimeout(buy, 200); return; }
        var vs = (Array.isArray(p.variants) ? p.variants : []).filter(function (v) { return v && (v.label || v.name); });
        if (Number(p.stock) > 0 && vs.length <= 1) { track('order'); window.LENA_CART.add(p); }
      })();
    }
    // Questions des clients : le commerçant répond depuis l'app, ou LENA IA s'il l'a activée
    if (window.LENA_CHAT && !EMBED && !previewing) window.LENA_CHAT.init({ slug: slug, name: S.name, lang: lang, demo: demo });
  });
})();
