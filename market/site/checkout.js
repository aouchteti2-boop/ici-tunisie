// LENA — panier et commande directement sur le site de la boutique (/b/<nom>).
// Toute commande est enregistrée dans LENA (mk_place_order) : compte LENA, numéro vérifié, adresse,
// paiement à la livraison, accord d'achat, suivi dans l'app. La session est la même que celle de l'app LENA
// (même clé dans le navigateur), donc un client déjà connecté à LENA n'a rien à refaire.
(function () {
  'use strict';
  var SB = window.LENA_SB || {};
  var REF = (function () { try { return new URL(SB.url).host.split('.')[0]; } catch (e) { return 'lena'; } })();
  var SKEY = 'sb-' + REF + '-auth-token';
  var GOV = ['Ariana', 'Béja', 'Ben Arous', 'Bizerte', 'Gabès', 'Gafsa', 'Jendouba', 'Kairouan', 'Kasserine', 'Kébili', 'Le Kef', 'Mahdia',
    'La Manouba', 'Médenine', 'Monastir', 'Nabeul', 'Sfax', 'Sidi Bouzid', 'Siliana', 'Sousse', 'Tataouine', 'Tozeur', 'Tunis', 'Zaghouan'];

  var TX = {
    fr: {
      guest: 'Commander sans compte', guestS: 'Juste votre nom, votre numéro et votre adresse. La boutique vous appelle pour confirmer.', orAcc: 'ou avec un compte LENA (suivi de vos commandes)',
      byWa: 'Commander par WhatsApp', waSend: 'Envoyer la commande sur WhatsApp', waNote: 'Votre commande est enregistrée dans LENA. Envoyez-la aussi sur WhatsApp pour parler directement à la boutique.', waHello: 'Bonjour {shop}, je viens de passer la commande {number} sur LENA :', waTotal: 'Total', waName: 'Nom',
      cart: 'Mon panier', empty: 'Votre panier est vide.', keep: 'Continuer mes achats', order: 'Commander', total: 'Total', subtotal: 'Produits',
      delivery: 'Livraison', deliveryAt: 'Livraison à', cod: 'Paiement à la livraison : vous payez en recevant le colis.', added: 'Ajouté au panier',
      option: 'Option', qty: 'Quantité', remove: 'Retirer', next: 'Continuer', back: 'Retour',
      authT: 'Connectez-vous à LENA', authS: 'Un seul compte LENA pour toutes les boutiques : suivi du colis, achat protégé.', login: 'Se connecter', signup: 'Créer un compte',
      email: 'E-mail ou téléphone', emailOnly: 'E-mail', pass: 'Mot de passe', name: 'Nom et prénom', checkEmail: 'Compte créé. Ouvrez l\u2019e-mail reçu pour l\u2019activer, puis connectez-vous.',
      phoneT: 'Vérifiez votre numéro', phoneS: 'Le livreur vous appellera sur ce numéro. Un code vous est envoyé par SMS.', phoneS2: 'Le livreur vous appellera sur ce numéro.', phone: 'Téléphone', send: 'Recevoir le code', code: 'Code reçu par SMS', verify: 'Vérifier', sentTo: 'Code envoyé au',
      addrT: 'Adresse de livraison', newAddr: 'Nouvelle adresse', address: 'Adresse (rue, n°, repère)', city: 'Ville', gov: 'Gouvernorat', instr: 'Instructions pour le livreur (facultatif)', save: 'Enregistrer l\u2019adresse',
      reviewT: 'Vérifiez votre commande', accept: 'J\u2019accepte l\u2019accord d\u2019achat LENA (paiement à la livraison, retour selon les conditions de la boutique, protection LENA).',
      confirm: 'Confirmer la commande', needAccept: 'Cochez l\u2019accord d\u2019achat pour continuer.', doneT: 'Commande envoyée !', doneS: 'La boutique va confirmer votre commande. Vous recevrez les nouvelles dans LENA.',
      number: 'Commande n°', track: 'Suivre ma commande dans LENA', changed: 'Des prix ou des stocks ont changé, vérifiez votre panier.', unavailable: 'n\u2019est plus disponible',
      demo: 'Exemple : aucune commande n\u2019est envoyée.', protect: 'Commande protégée par LENA', logout: 'Changer de compte', approx: 'environ', secure: 'Achat protégé · vendeur vérifié',
      left: 'Stock insuffisant', soon: 'Bientôt', err: 'Une erreur est survenue, réessayez.',
    },
    ar: {
      guest: 'كوموندي بلا كونط', guestS: 'كان الاسم، النومرو والعنوان. البوتيك تعيّطلك باش تأكّد.', orAcc: 'ولا بكونط LENA (تتبّع الكوموندات متاعك)',
      byWa: 'كوموندي بـ WhatsApp', waSend: 'ابعث الكوموند على WhatsApp', waNote: 'الكوموند متاعك تسجّلت في LENA. ابعثها زادا على WhatsApp باش تحكي مع البوتيك ديراكت.', waHello: 'عسلامة {shop}، توّا عدّيت الكوموند {number} على LENA:', waTotal: 'المجموع', waName: 'الاسم',
      cart: 'السلّة متاعي', empty: 'السلّة فارغة.', keep: 'كمّل الشراء', order: 'اطلب', total: 'المجموع', subtotal: 'المنتوجات',
      delivery: 'التوصيل', deliveryAt: 'التوصيل لـ', cod: 'الخلاص عند الاستلام: تخلّص كي يوصلك الكولي.', added: 'تزاد للسلّة',
      option: 'الاختيار', qty: 'الكمية', remove: 'نحّي', next: 'كمّل', back: 'ارجع',
      authT: 'ادخل لحسابك في LENA', authS: 'حساب LENA واحد لكل الحوانيت: تتبّع الكولي وشراء محمي.', login: 'ادخل', signup: 'اعمل حساب',
      email: 'الإيمايل ولا التليفون', emailOnly: 'الإيمايل', pass: 'كلمة السرّ', name: 'الاسم واللقب', checkEmail: 'الحساب تعمل. حلّ الإيمايل اللي جاك باش تفعّلو، وبعد ادخل.',
      phoneT: 'ثبّت النومرو متاعك', phoneS: 'الليفرور باش يعيّطلك على النومرو هذا. باش يجيك كود بالـSMS.', phoneS2: 'الليفرور باش يعيّطلك على النومرو هذا.', phone: 'التليفون', send: 'ابعثلي الكود', code: 'الكود اللي جاك', verify: 'ثبّت', sentTo: 'الكود تبعث لـ',
      addrT: 'عنوان التوصيل', newAddr: 'عنوان جديد', address: 'العنوان (النهج، النومرو، علامة)', city: 'المدينة', gov: 'الولاية', instr: 'ملاحظة للّيفرور (اختياري)', save: 'سجّل العنوان',
      reviewT: 'ثبّت في الكوموند متاعك', accept: 'نقبل عقد الشراء متاع LENA (الخلاص عند الاستلام، الترجيع حسب شروط الحانوت، حماية LENA).',
      confirm: 'أكّد الكوموند', needAccept: 'اختار عقد الشراء باش تكمّل.', doneT: 'الكوموند تبعثت!', doneS: 'الحانوت باش يأكّد الكوموند متاعك. باش توصلك الأخبار في LENA.',
      number: 'كوموند رقم', track: 'تبّع الكوموند في LENA', changed: 'فما أسوام ولا ستوك تبدّلو، ثبّت في السلّة.', unavailable: 'ما عادش موجود',
      demo: 'مثال: حتى كوموند ما تتبعث.', protect: 'كوموند محمية بـLENA', logout: 'بدّل الحساب', approx: 'تقريبًا', secure: 'شراء محمي · بايع متثبّت منو',
      left: 'الستوك ما يكفيش', soon: 'قريب', err: 'صار مشكل، عاود.',
    },
  };

  var C = { merchant: null, products: [], lang: 'fr', demo: false, step: 'cart', me: null, busy: false, err: '', fee: null, accepted: false, mode: 'login', sent: null, done: null, addrId: null, addrNew: false };
  var root = null;
  function t(k) { return (TX[C.lang] || TX.fr)[k] || TX.fr[k] || k; }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function money(v) { var n = Number(v || 0); return (Math.round(n * 1000) / 1000).toString().replace('.', ',') + ' DT'; }
  function img(p) { if (!p) return ''; if (/^(https?:|data:|blob:|\/)/.test(p)) return p; return SB.url + '/storage/v1/object/public/mk-public/' + p; }
  var ICON = {
    bag: '<path d="M5 8h14l-1 12.5H6L5 8Z"/><path d="M9 10.5V6.5a3 3 0 0 1 6 0v4"/>', wa: '<path d="M3.5 20.5l1.3-4A8.5 8.5 0 1 1 8 19.3l-4.5 1.2Z"/><path d="M9 8.6c.3 2.6 2.6 5.3 5.6 6.2l1.2-1.3-1.8-1-1 .8c-1-.5-1.8-1.3-2.3-2.3l.8-1-1-1.8L9 8.6Z"/>', x: '<path d="M6 6l12 12M18 6 6 18"/>',
    minus: '<path d="M6 12h12"/>', plus: '<path d="M12 6v12M6 12h12"/>', trash: '<path d="M4 7h16M9.5 7V4.5h5V7M6 7l1 13h10l1-13"/>',
    shield: '<path d="M12 3 4.5 6v5.5c0 4.6 3.1 8.2 7.5 9.5 4.4-1.3 7.5-4.9 7.5-9.5V6L12 3Z"/><path d="m8.8 12 2.3 2.3 4.2-4.3"/>',
    check: '<path d="m5 12.5 4.5 4.5L19 7.5"/>', back: '<path d="m14.5 6-6 6 6 6"/>', pin: '<path d="M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21Z"/><circle cx="12" cy="9.5" r="2.5"/>',
    truck: '<path d="M2.5 6.5h11v9.5h-11zM13.5 10h4l3 3v3h-7"/><circle cx="7" cy="17.5" r="1.8"/><circle cx="17" cy="17.5" r="1.8"/>',
  };
  function I(k) { return '<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + ICON[k] + '</svg>'; }

  // ------------------------------------------------------------------ Session LENA (même que l'app)
  function session() { try { var v = JSON.parse(localStorage.getItem(SKEY) || 'null'); return v && v.access_token ? v : null; } catch (e) { return null; } }
  function saveSession(s) {
    if (!s || !s.access_token) return;
    if (!s.expires_at && s.expires_in) s.expires_at = Math.floor(Date.now() / 1000) + Number(s.expires_in);
    try { localStorage.setItem(SKEY, JSON.stringify(s)); } catch (e) { /* rien */ }
  }
  function auth(path, body) {
    return fetch(SB.url + '/auth/v1/' + path, { method: 'POST', headers: { apikey: SB.key, 'Content-Type': 'application/json' }, body: JSON.stringify(body) })
      .then(function (r) { return r.json().then(function (j) { if (!r.ok) throw new Error(j.msg || j.error_description || j.message || j.error || t('err')); return j; }); });
  }
  function fresh() {
    var s = session(); if (!s) return Promise.resolve(null);
    if (s.expires_at && s.expires_at - Date.now() / 1000 > 60) return Promise.resolve(s.access_token);
    return auth('token?grant_type=refresh_token', { refresh_token: s.refresh_token }).then(function (n) { saveSession(n); return n.access_token; })
      .catch(function () { try { localStorage.removeItem(SKEY); } catch (e) { /* rien */ } return null; });
  }
  function rpc(fn, body) {
    return fresh().then(function (tk) {
      return fetch(SB.url + '/rest/v1/rpc/' + fn, { method: 'POST', headers: { apikey: SB.key, 'Content-Type': 'application/json', Authorization: 'Bearer ' + (tk || SB.key) }, body: JSON.stringify(body || {}) });
    }).then(function (r) { return r.text().then(function (x) { var j = null; try { j = x ? JSON.parse(x) : null; } catch (e) { /* rien */ } if (!r.ok) throw new Error((j && (j.message || j.error)) || t('err')); return j; }); });
  }
  function fn(name, body) {
    return fresh().then(function (tk) {
      return fetch(SB.url + '/functions/v1/' + name, { method: 'POST', headers: { apikey: SB.key, 'Content-Type': 'application/json', Authorization: 'Bearer ' + (tk || SB.key) }, body: JSON.stringify(body || {}) });
    }).then(function (r) { return r.json().catch(function () { return {}; }).then(function (j) { if (!r.ok) throw new Error(j.message || (j.error === 'sms_not_configured' ? 'SMS : service indisponible pour le moment.' : j.error) || t('err')); return j; }); });
  }

  // ------------------------------------------------------------------ Panier (gardé dans le navigateur, par boutique)
  function key() { return 'lena_cart_' + (C.merchant && C.merchant.id); }
  function lines() { try { return JSON.parse(localStorage.getItem(key()) || '[]'); } catch (e) { return []; } }
  function setLines(l) { try { localStorage.setItem(key(), JSON.stringify(l)); } catch (e) { /* rien */ } fab(); }
  function vars(p) { return (p && Array.isArray(p.variants) ? p.variants : []).filter(function (v) { return v && (v.label || v.name); }); }
  function unit(l) { var p = prod(l.id); var v = vars(p).filter(function (x) { return (x.label || x.name) === l.variant; })[0]; return Number((v && v.price) || (p && p.price) || l.price || 0); }
  function prod(id) { return (C.products || []).filter(function (p) { return String(p.id) === String(id); })[0] || null; }
  function sub() { return lines().reduce(function (a, l) { return a + unit(l) * l.qty; }, 0); }
  function count() { return lines().reduce(function (a, l) { return a + l.qty; }, 0); }

  function add(p, variant) {
    if (!p) return;
    var v = variant || ((vars(p)[0] || {}).label) || null;
    var l = lines(), f = l.filter(function (x) { return x.id === String(p.id) && (x.variant || null) === v; })[0];
    if (f) f.qty = Math.min(50, f.qty + 1);
    else l.push({ id: String(p.id), name: p.name, price: Number(p.price), image: (p.images || [])[0] || null, variant: v, qty: 1 });
    setLines(l);
    if (!prod(p.id)) C.products.push(p);
    C.step = 'cart'; C.err = ''; open();
    var fb = document.getElementById('lena-cart-fab'); if (fb) { fb.classList.remove('bump'); void fb.offsetWidth; fb.classList.add('bump'); }
  }

  // ------------------------------------------------------------------ Interface
  function fab() {
    var b = document.getElementById('lena-cart-fab'), n = count();
    if (!b) { b = document.createElement('button'); b.id = 'lena-cart-fab'; b.type = 'button'; b.onclick = function () { C.step = 'cart'; open(); }; document.body.appendChild(b); }
    b.innerHTML = I('bag') + '<span>' + t('cart') + '</span><b>' + n + '</b>';
    b.classList.toggle('on', n > 0);
    b.setAttribute('aria-label', t('cart') + ' (' + n + ')');
    if (C.onCount) C.onCount(n);
  }
  function open() {
    if (!root) {
      root = document.createElement('div'); root.id = 'lena-co'; root.setAttribute('role', 'dialog'); root.setAttribute('aria-modal', 'true');
      root.innerHTML = '<div class="co-bg"></div><aside class="co-panel"></aside>';
      root.querySelector('.co-bg').onclick = close;
      document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && root.classList.contains('on')) close(); });
      document.body.appendChild(root);
    }
    root.dir = C.lang === 'ar' ? 'rtl' : 'ltr';
    draw();
    requestAnimationFrame(function () { root.classList.add('on'); });
    document.documentElement.classList.add('co-lock');
  }
  function close() { if (root) root.classList.remove('on'); document.documentElement.classList.remove('co-lock'); if (C.step === 'done') { C.step = 'cart'; C.done = null; } }
  function head(title, backTo) {
    return '<header class="co-h">' + (backTo ? '<button class="co-ic" data-go="' + backTo + '" aria-label="' + t('back') + '">' + I('back') + '</button>' : '') +
      '<h2>' + esc(title) + '</h2><button class="co-ic" data-x aria-label="×">' + I('x') + '</button></header>';
  }
  function steps(n) {
    return '<ol class="co-steps">' + [0, 1, 2, 3].map(function (i) { return '<li class="' + (i < n ? 'ok' : i === n ? 'on' : '') + '"><i>' + (i < n ? I('check') : i + 1) + '</i></li>'; }).join('') + '</ol>';
  }
  function errBox() { return C.err ? '<p class="co-err" role="alert">' + esc(C.err) + '</p>' : ''; }
  function trustRow() { return '<p class="co-trust">' + I('shield') + '<span>' + t('secure') + '</span></p>'; }

  function vCart() {
    var l = lines();
    if (!l.length) return head(t('cart')) + '<div class="co-b co-empty">' + I('bag') + '<p>' + t('empty') + '</p><button class="co-btn ghost" data-x>' + t('keep') + '</button></div>';
    return head(t('cart')) + steps(0) + '<div class="co-b">' + (C.changed ? '<p class="co-warn">' + t('changed') + '</p>' : '') + l.map(function (x, i) {
      var p = prod(x.id), vs = vars(p);
      return '<div class="co-line"><span class="co-im" style="background-image:url(\'' + esc(img(x.image)) + '\')"></span><div class="co-li"><b>' + esc(x.name) + '</b>' +
        (vs.length ? '<select data-var="' + i + '" aria-label="' + t('option') + '">' + vs.map(function (v) { var lb = v.label || v.name; return '<option' + (lb === x.variant ? ' selected' : '') + '>' + esc(lb) + '</option>'; }).join('') + '</select>' : '') +
        '<div class="co-qty"><button data-q="' + i + '" data-d="-1" aria-label="-">' + I('minus') + '</button><span>' + x.qty + '</span><button data-q="' + i + '" data-d="1" aria-label="+">' + I('plus') + '</button>' +
        '<button class="co-rm" data-rm="' + i + '" aria-label="' + t('remove') + '">' + I('trash') + '</button></div></div><strong>' + money(unit(x) * x.qty) + '</strong></div>';
    }).join('') + '</div><footer class="co-f"><div class="co-sum"><span>' + t('subtotal') + '</span><b>' + money(sub()) + '</b></div>' + trustRow() +
      '<button class="co-btn" data-next="1">' + t('order') + ' · ' + money(sub()) + '</button>' +
      (C.merchant && C.merchant.wa ? '<button class="co-btn co-wa" data-wa="1">' + I('wa') + ' ' + t('byWa') + '</button>' : '') + '</footer>';
  }
  function vAuth() {
    var up = C.mode === 'signup';
    return head(t('authT'), 'cart') + steps(1) + '<form class="co-b" id="co-auth" novalidate>' +
      '<button type="button" class="co-btn co-guest" data-guest="1" ' + (C.busy ? 'disabled' : '') + '>' + I('bag') + ' ' + t('guest') + '</button><p class="co-s co-guest-s">' + t('guestS') + '</p>' +
      '<p class="co-or"><span>' + t('orAcc') + '</span></p><p class="co-s">' + t('authS') + '</p>' +
      '<div class="co-seg"><button type="button" data-mode="login" class="' + (up ? '' : 'on') + '">' + t('login') + '</button><button type="button" data-mode="signup" class="' + (up ? 'on' : '') + '">' + t('signup') + '</button></div>' +
      (up ? '<label class="co-f1"><span>' + t('name') + '</span><input name="name" autocomplete="name" required minlength="2"></label>' : '') +
      '<label class="co-f1"><span>' + (up ? t('emailOnly') : t('email')) + '</span><input name="id" type="' + (up ? 'email' : 'text') + '" autocomplete="' + (up ? 'email' : 'username') + '" required inputmode="' + (up ? 'email' : 'text') + '"></label>' +
      '<label class="co-f1"><span>' + t('pass') + '</span><input name="pass" type="password" autocomplete="' + (up ? 'new-password' : 'current-password') + '" required minlength="6"></label>' +
      errBox() + '<button class="co-btn" ' + (C.busy ? 'disabled' : '') + '>' + (C.busy ? '…' : up ? t('signup') : t('login')) + '</button></form>';
  }
  function vPhone() {
    var a = (C.me && C.me.account) || {};
    return head(C.noCode ? t('phone') : t('phoneT'), 'cart') + steps(1) + '<form class="co-b" id="co-phone" novalidate><p class="co-s">' + (C.noCode ? t('phoneS2') : t('phoneS')) + '</p>' +
      (C.sent ? '<p class="co-ok">' + t('sentTo') + ' ' + esc(C.sent) + '</p><label class="co-f1"><span>' + t('code') + '</span><input name="code" inputmode="numeric" autocomplete="one-time-code" required minlength="4" maxlength="8"></label>'
        : '<label class="co-f1"><span>' + t('name') + '</span><input name="name" required minlength="2" value="' + esc(a.full_name || '') + '"></label>' +
          '<label class="co-f1"><span>' + t('phone') + '</span><div class="co-pre"><em>+216</em><input name="phone" type="tel" inputmode="tel" required value="' + esc(String(a.phone || '').replace('+216', '')) + '" placeholder="2X XXX XXX"></div></label>') +
      errBox() + '<button class="co-btn" ' + (C.busy ? 'disabled' : '') + '>' + (C.busy ? '…' : C.sent ? t('verify') : C.noCode ? t('next') : t('send')) + '</button></form>';
  }
  function vAddr() {
    var ad = (C.me && C.me.addresses) || [];
    var list = ad.length && !C.addrNew;
    return head(t('addrT'), 'cart') + steps(2) + '<div class="co-b">' + (list ? '<div class="co-addrs">' + ad.map(function (x) {
      var on = String(x.id) === String(C.addrId || (ad.filter(function (y) { return y.is_default; })[0] || ad[0]).id);
      return '<label class="co-addr' + (on ? ' on' : '') + '"><input type="radio" name="addr" value="' + esc(x.id) + '"' + (on ? ' checked' : '') + '>' + I('pin') +
        '<span><b>' + esc(x.label || x.city || x.governorate) + '</b><small>' + esc([x.address, x.city, x.governorate].filter(Boolean).join(', ')) + '</small></span></label>';
    }).join('') + '<button class="co-link" data-new="1">+ ' + t('newAddr') + '</button></div>' + errBox() + '<button class="co-btn" data-next="addr">' + t('next') + '</button>'
      : '<form id="co-addr" novalidate>' +
        '<label class="co-f1"><span>' + t('address') + '</span><input name="address" required minlength="3" autocomplete="street-address"></label>' +
        '<div class="co-2"><label class="co-f1"><span>' + t('city') + '</span><input name="city" required autocomplete="address-level2"></label>' +
        '<label class="co-f1"><span>' + t('gov') + '</span><select name="gov" required>' + (C.govs || GOV).map(function (g) { return '<option>' + esc(g) + '</option>'; }).join('') + '</select></label></div>' +
        '<label class="co-f1"><span>' + t('instr') + '</span><input name="instr" maxlength="200"></label>' + errBox() +
        '<button class="co-btn" ' + (C.busy ? 'disabled' : '') + '>' + (C.busy ? '…' : t('save')) + '</button>' + (ad.length ? '<button type="button" class="co-link" data-list="1">' + t('back') + '</button>' : '') + '</form>') + '</div>';
  }
  function curAddr() { var ad = (C.me && C.me.addresses) || []; return ad.filter(function (x) { return String(x.id) === String(C.addrId); })[0] || ad.filter(function (x) { return x.is_default; })[0] || ad[0] || null; }
  function vReview() {
    var a = curAddr(), fee = C.fee, tot = sub() + (fee || 0);
    return head(t('reviewT'), 'addr') + steps(3) + '<div class="co-b">' + lines().map(function (x) {
      return '<div class="co-r"><span>' + x.qty + ' × ' + esc(x.name) + (x.variant ? ' <small>(' + esc(x.variant) + ')</small>' : '') + '</span><b>' + money(unit(x) * x.qty) + '</b></div>';
    }).join('') + '<div class="co-r"><span>' + I('truck') + ' ' + t('delivery') + '</span><b>' + (fee == null ? '…' : money(fee)) + '</b></div>' +
      '<div class="co-r big"><span>' + t('total') + '</span><b>' + (fee == null ? money(sub()) + ' + ' + t('delivery').toLowerCase() : money(tot)) + '</b></div>' +
      (a ? '<p class="co-where">' + I('pin') + '<span>' + t('deliveryAt') + ' <b>' + esc([a.address, a.city, a.governorate].filter(Boolean).join(', ')) + '</b></span></p>' : '') +
      '<p class="co-cod">' + t('cod') + '</p>' +
      '<label class="co-acc"><input type="checkbox" id="co-acc"' + (C.accepted ? ' checked' : '') + ' aria-describedby="co-err"><span>' + t('accept') + '</span></label>' +
      '<p class="co-err" id="co-err" aria-live="polite">' + esc(C.err) + '</p></div><footer class="co-f">' + trustRow() +
      '<button class="co-btn" data-place="1" ' + (C.busy ? 'disabled' : '') + '>' + (C.busy ? '…' : t('confirm') + (fee == null ? '' : ' · ' + money(tot))) + '</button></footer>';
  }
  function waUrl(d) {
    var ac = (C.me && C.me.account) || {}, a = curAddr() || {}, L = C.doneLines || [];
    var txt = t('waHello').replace('{shop}', C.merchant.name || '').replace('{number}', d.number || '') + '\n' +
      L.map(function (x) { return '• ' + x.qty + ' × ' + x.name + (x.variant ? ' (' + x.variant + ')' : '') + ' : ' + money(x.price * x.qty); }).join('\n') +
      (d.total != null ? '\n' + t('waTotal') + ' : ' + money(d.total) : '') +
      '\n' + t('waName') + ' : ' + (ac.full_name || '') + ' · ' + [a.city, a.governorate].filter(Boolean).join(', ');
    return 'https://wa.me/' + C.merchant.wa + '?text=' + encodeURIComponent(txt);
  }
  function vDone() {
    var d = C.done || {};
    return head(t('doneT')) + '<div class="co-b co-done"><img class="co-pipo" src="/b/img/pipo-colis.webp" alt="Pipo" width="150" height="175" onerror="this.remove()"><div class="co-tick">' + I('check') + '</div><h3>' + t('doneT') + '</h3><p>' + t('doneS') + '</p>' +
      (d.number ? '<p class="co-num">' + t('number') + ' <b>' + esc(d.number) + '</b></p>' : '') +
      (C.viaWa && C.merchant && C.merchant.wa ? '<p class="co-s">' + t('waNote') + '</p><a class="co-btn co-wa" data-wasend="1" target="_blank" rel="noopener" href="' + esc(waUrl(d)) + '">' + I('wa') + ' ' + t('waSend') + '</a>' : '') +
      (d.id ? '<a class="co-btn" href="' + (((window.LENA_SB || {}).app || '').indexOf('__') < 0 && (window.LENA_SB || {}).app ? window.LENA_SB.app : '/') + '?o=' + encodeURIComponent(d.id) + '">' + t('track') + '</a>' : '') + '<button class="co-btn ghost" data-x>' + t('keep') + '</button></div>';
  }
  function draw() {
    var p = root.querySelector('.co-panel');
    p.innerHTML = ({ cart: vCart, auth: vAuth, phone: vPhone, addr: vAddr, review: vReview, done: vDone }[C.step] || vCart)();
    bind(p);
  }
  function go(step) { C.step = step; C.err = ''; draw(); }

  function bind(p) {
    Array.prototype.forEach.call(p.querySelectorAll('[data-x]'), function (b) { b.onclick = close; });
    Array.prototype.forEach.call(p.querySelectorAll('[data-go]'), function (b) { b.onclick = function () { go(b.getAttribute('data-go')); }; });
    Array.prototype.forEach.call(p.querySelectorAll('[data-q]'), function (b) { b.onclick = function () {
      var l = lines(), i = Number(b.getAttribute('data-q')); l[i].qty = Math.max(1, Math.min(50, l[i].qty + Number(b.getAttribute('data-d')))); setLines(l); draw(); }; });
    Array.prototype.forEach.call(p.querySelectorAll('[data-rm]'), function (b) { b.onclick = function () { var l = lines(); l.splice(Number(b.getAttribute('data-rm')), 1); setLines(l); draw(); }; });
    Array.prototype.forEach.call(p.querySelectorAll('[data-var]'), function (s) { s.onchange = function () { var l = lines(); l[Number(s.getAttribute('data-var'))].variant = s.value; setLines(l); draw(); }; });
    Array.prototype.forEach.call(p.querySelectorAll('[data-mode]'), function (b) { b.onclick = function () { C.mode = b.getAttribute('data-mode'); C.err = ''; draw(); }; });
    var nx = p.querySelector('[data-next="1"]'); if (nx) nx.onclick = function () { C.viaWa = false; startCheckout(); };
    var wb = p.querySelector('[data-wa]'); if (wb) wb.onclick = function () { C.viaWa = true; startCheckout(); };
    var gb = p.querySelector('[data-guest]'); if (gb) gb.onclick = doGuest;
    var ws = p.querySelector('[data-wasend]'); if (ws) ws.onclick = function () { var d = C.done || {}; if (d.id) rpc('mk_order_set_channel', { p_id: d.id, p_channel: 'whatsapp' }).catch(function () { /* rien */ }); };
    var na = p.querySelector('[data-next="addr"]'); if (na) na.onclick = function () { var r = p.querySelector('input[name=addr]:checked'); if (r) C.addrId = r.value; toReview(); };
    Array.prototype.forEach.call(p.querySelectorAll('input[name=addr]'), function (r) { r.onchange = function () { C.addrId = r.value; draw(); }; });
    var nn = p.querySelector('[data-new]'); if (nn) nn.onclick = function () { C.addrNew = true; draw(); };
    var nl = p.querySelector('[data-list]'); if (nl) nl.onclick = function () { C.addrNew = false; draw(); };
    var acc = p.querySelector('#co-acc'); if (acc) acc.onchange = function () { C.accepted = acc.checked; if (acc.checked) { C.err = ''; var e = p.querySelector('#co-err'); if (e) e.textContent = ''; } };
    var pl = p.querySelector('[data-place]'); if (pl) pl.onclick = place;
    var fa = p.querySelector('#co-auth'); if (fa) fa.onsubmit = function (e) { e.preventDefault(); doAuth(fa); };
    var fp = p.querySelector('#co-phone'); if (fp) fp.onsubmit = function (e) { e.preventDefault(); doPhone(fp); };
    var fd = p.querySelector('#co-addr'); if (fd) fd.onsubmit = function (e) { e.preventDefault(); doAddr(fd); };
    var first = p.querySelector('form input:not([type=hidden])'); if (first && window.innerWidth > 700) first.focus();
  }
  function fail(e) { C.busy = false; C.err = (e && e.message) || t('err'); draw(); }

  // ------------------------------------------------------------------ Étapes
  function startCheckout() {
    C.err = '';
    if (C.demo) { C.me = { account: { full_name: 'Amira', phone_verified_at: 'x' }, addresses: [{ id: 'a1', label: 'Maison', address: '12 rue de Carthage', city: 'Sousse', governorate: 'Sousse', is_default: true }] }; C.fee = 10; return go('addr'); }
    var ids = lines().map(function (l) { return l.id; });
    C.busy = true;
    rpc('mk_cart_check', { p_ids: ids }).then(function (rows) {
      var changed = false, l = lines().filter(function (x) {
        var r = (rows || []).filter(function (y) { return String(y.id) === x.id; })[0];
        if (!r || !r.available) { changed = true; return false; }
        var p = prod(x.id); if (p) { if (Number(p.price) !== Number(r.price)) changed = true; p.price = r.price; p.stock = r.stock; p.variants = r.variants || p.variants; }
        if (r.stock != null && Number(r.stock) < x.qty) { changed = true; x.qty = Math.max(1, Number(r.stock)); }
        return Number(r.stock) > 0;
      });
      setLines(l); C.busy = false; C.changed = changed;
      if (changed) { C.step = 'cart'; return draw(); }
      return afterAuth();
    }).catch(fail);
  }
  function afterAuth() {
    if (!session()) return go('auth');
    C.busy = true;
    return rpc('mk_me').then(function (me) {
      C.me = me || {}; C.busy = false;
      var ac = C.me.account || {};
      // Sans vérification par code (réglage LENA), un numéro indiqué suffit
      if (!ac.phone_verified_at && !(C.noCode && ac.phone)) return go('phone');
      return go('addr');
    }).catch(function (e) { if (/JWT|token/i.test(e.message)) { try { localStorage.removeItem(SKEY); } catch (x) { /* rien */ } return go('auth'); } fail(e); });
  }
  function doAuth(f) {
    var id = f.id.value.trim(), pass = f.pass.value, up = C.mode === 'signup';
    if (up && f.name.value.trim().length < 2) { C.err = t('name') + ' ?'; return draw(); }
    if (!id || pass.length < 6) { C.err = (id ? t('pass') : t('email')) + ' ?'; return draw(); }
    C.busy = true; C.err = ''; draw();
    var p;
    if (up) p = auth('signup', { email: id, password: pass, data: { first_name: f.name.value.trim(), language: C.lang } }).then(function (r) {
      if (!r.access_token) { C.mode = 'login'; throw new Error(t('checkEmail')); } saveSession(r); });
    else if (id.indexOf('@') > 0) p = auth('token?grant_type=password', { email: id, password: pass }).then(saveSession);
    else p = fn('mk-phone-login', { phone: id, password: pass }).then(function (r) { return auth('token?grant_type=refresh_token', { refresh_token: r.refresh_token }); }).then(saveSession);
    p.then(function () { C.busy = false; return afterAuth(); }).catch(fail);
  }
  function doGuest() {
    if (C.demo) { C.me = { account: {}, addresses: [] }; return go('phone'); }
    C.busy = true; C.err = ''; draw();
    auth('signup', { data: { language: C.lang, source: 'site' } }).then(function (r) {
      if (!r || !r.access_token) throw new Error(t('guest') + ' : indisponible');
      saveSession(r); C.busy = false; return afterAuth();
    }).catch(fail);
  }
  function doPhone(f) {
    C.busy = true; C.err = ''; draw();
    if (C.sent) {
      var code = (f.code.value || '').trim();
      if (code.length < 4) return fail(new Error(t('code') + ' ?'));
      return rpc('mk_phone_verify', { p_code: code }).then(function () { C.busy = false; C.sent = null; return afterAuth(); }).catch(fail);
    }
    var d = (f.phone.value || '').replace(/\D/g, '').slice(-8);
    if (f.name.value.trim().length < 2) return fail(new Error(t('name') + ' ?'));
    if (!/^[2-9]\d{7}$/.test(d)) return fail(new Error(t('phone') + ' ?'));
    var saved = rpc('mk_save_profile', { p_name: f.name.value.trim(), p_phone: '+216' + d, p_language: C.lang });
    if (C.noCode) return saved.then(function () { C.busy = false; return afterAuth(); }).catch(fail);
    saved.then(function () { return fn('mk-send-code', { phone: d, lang: C.lang }); })
      .then(function (r) { C.busy = false; C.sent = r.to || ('+216 ' + d); draw(); }).catch(fail);
  }
  function doAddr(f) {
    if (f.address.value.trim().length < 3) { C.err = t('address') + ' ?'; return draw(); }
    if (!f.city.value.trim()) { C.err = t('city') + ' ?'; return draw(); }
    if (C.demo) { C.me.addresses.unshift({ id: 'a2', address: f.address.value, city: f.city.value, governorate: f.gov.value, is_default: true }); C.addrId = 'a2'; C.addrNew = false; return toReview(); }
    C.busy = true; C.err = ''; draw();
    rpc('mk_save_address', { p_id: null, p_label: f.city.value.trim(), p_address: f.address.value.trim(), p_city: f.city.value.trim(), p_governorate: f.gov.value, p_instructions: f.instr.value.trim() || null, p_default: true })
      .then(function (id) { C.addrId = id; C.addrNew = false; return rpc('mk_me'); })
      .then(function (me) { C.me = me || C.me; C.busy = false; toReview(); }).catch(fail);
  }
  function toReview() {
    var a = curAddr(); C.fee = C.demo ? 10 : null; C.accepted = false; go('review');
    if (C.demo || !a) return;
    rpc('mk_delivery_quote', { p_merchant: C.merchant.id, p_governorate: a.governorate }).then(function (f) { if (f != null) C.fee = Number(f); if (C.step === 'review') draw(); }).catch(function () { /* l'estimation reste « … » : mk_place_order calcule le vrai prix */ });
  }
  function place() {
    if (!C.accepted) { C.err = t('needAccept'); var e = root.querySelector('#co-err'); if (e) e.textContent = C.err; return; }
    if (C.demo) { C.done = { number: 'LN-EXEMPLE', id: null }; C.doneLines = lines().map(function (l) { return { name: l.name, qty: l.qty, variant: l.variant, price: unit(l) }; }); setLines([]); C.step = 'done'; draw(); toast(t('demo')); return; }
    C.busy = true; C.err = ''; draw();
    if (!C.ckey) C.ckey = 'site-' + Date.now() + '-' + Math.random().toString(36).slice(2, 10);
    var a = curAddr();
    rpc('mk_place_order', { p_merchant: C.merchant.id, p_items: lines().map(function (l) { return { product_id: l.id, qty: l.qty, variant: l.variant }; }),
      p_address_id: a && a.id, p_payment: 'cod', p_client_key: C.ckey, p_promo: null })
      .then(function (r) {
        var info = { value: sub(), ids: lines().map(function (l) { return String(l.id); }), num: lines().reduce(function (a, l) { return a + Number(l.qty || 1); }, 0) };
        C.busy = false; C.done = r || {}; C.doneLines = lines().map(function (l) { return { name: l.name, qty: l.qty, variant: l.variant, price: unit(l) }; }); C.ckey = null; setLines([]); C.step = 'done'; draw();
        if (typeof C.onOrder === 'function') try { C.onOrder(r, info); } catch (x) { /* rien */ }
      }).catch(fail);
  }
  function toast(m) { var d = document.createElement('div'); d.className = 'co-toast'; d.textContent = m; document.body.appendChild(d); setTimeout(function () { d.classList.add('out'); }, 2600); setTimeout(function () { d.remove(); }, 3200); }

  window.LENA_CART = {
    init: function (o) {
      C.merchant = o.merchant; C.products = (o.products || []).slice(); C.lang = o.lang || 'fr'; C.demo = !!o.demo; C.onOrder = o.onOrder; C.onCount = o.onCount;
      if (C.merchant) { var w = String(C.merchant.wa || '').replace(/\D/g, ''); if (w.length === 8) w = '216' + w; C.merchant.wa = w.length >= 11 ? w : null; }
      fab();
      if (!C.govs && !C.demo) rpc('mk_settings').then(function (s) { if (s && Array.isArray(s.governorates) && s.governorates.length) C.govs = s.governorates; C.noCode = !!(s && s.platform && s.platform.require_phone_verification === false); }).catch(function () { /* liste par défaut */ });
    },
    setLang: function (l) { C.lang = l; fab(); if (root && root.classList.contains('on')) { root.dir = l === 'ar' ? 'rtl' : 'ltr'; draw(); } },
    add: add, open: function () { C.step = 'cart'; open(); }, count: count,
    hide: function (h) { var b = document.getElementById('lena-cart-fab'); if (b) b.style.display = h ? 'none' : ''; },
  };
})();
