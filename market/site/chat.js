// LENA — « Une question ? » sur le site d'une boutique. Le client écrit sans compte (jeton gardé dans le navigateur) ;
// le commerçant répond depuis l'app LENA, ou LENA IA répond à sa place s'il l'a activée (réponse marquée comme automatique).
(function () {
  'use strict';
  var SB = window.LENA_SB || {};
  var C = { slug: '', name: '', lang: 'fr', demo: false, product: null };
  var root = null, fabEl = null, timer = null, thread = null, sending = false, seen = 0;
  var TX = {
    fr: { fab: 'Une question ?', title: 'Posez votre question', sub: 'Le commerçant vous répond ici.', subAi: 'Réponse rapide, même la nuit.',
      ph: 'Votre question (taille, couleur, livraison…)', name: 'Votre prénom (facultatif)', send: 'Envoyer', ai: 'Réponse automatique LENA IA',
      hello: 'Bonjour ! Posez votre question sur un produit, la livraison ou le paiement. Ne partagez pas votre numéro ici : pour commander, utilisez le bouton « Commander ».',
      about: 'À propos de', wait: 'Message envoyé. La réponse s’affiche ici, gardez cette page ouverte ou revenez plus tard.', err: 'Envoi impossible, réessayez.',
      demo: 'Aperçu : dans la vraie boutique, le commerçant ou LENA IA répond ici.', close: 'Fermer', ask: 'Poser une question' },
    ar: { fab: 'عندك سؤال؟', title: 'إسأل سؤالك', sub: 'التاجر يجاوبك هوني.', subAi: 'جواب سريع، حتى في الليل.',
      ph: 'سؤالك (القياس، اللون، التوصيل…)', name: 'إسمك (اختياري)', send: 'إبعث', ai: 'جواب أوتوماتيك من LENA IA',
      hello: 'عسلامة! إسأل على منتوج، التوصيل ولا الخلاص. ما تكتبش نومرو تليفونك هوني: باش تكموندي استعمل زر «Commander».',
      about: 'على', wait: 'الميساج تبعث. الجواب يظهر هوني، خلّي الصفحة محلولة ولا إرجع بعد.', err: 'ما نجمناش نبعثو، عاود.',
      demo: 'معاينة: في البوتيك الحقيقية التاجر ولا LENA IA يجاوب هوني.', close: 'سكّر', ask: 'إسأل سؤال' },
  };
  function t(k) { return (TX[C.lang] || TX.fr)[k] || TX.fr[k] || k; }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function tkKey() { return 'lena_chat_' + C.slug.toLowerCase(); }
  function token(create) {
    var v = null; try { v = localStorage.getItem(tkKey()); } catch (e) { /* rien */ }
    if (!v && create) {
      var a = new Uint8Array(24); (window.crypto || {}).getRandomValues ? crypto.getRandomValues(a) : a.forEach(function (_, i) { a[i] = Math.random() * 256; });
      v = 'c' + Array.prototype.map.call(a, function (b) { return ('0' + b.toString(16)).slice(-2); }).join('');
      try { localStorage.setItem(tkKey(), v); } catch (e) { /* rien */ }
    }
    return v;
  }
  function rpc(fn, body) {
    var h = { apikey: SB.key, 'Content-Type': 'application/json', Authorization: 'Bearer ' + SB.key };
    // Un client déjà connecté à LENA est reconnu (la réponse du commerçant lui arrive aussi en notification)
    try { var ref = new URL(SB.url).host.split('.')[0]; var s = JSON.parse(localStorage.getItem('sb-' + ref + '-auth-token') || 'null');
      if (s && s.access_token && (!s.expires_at || s.expires_at - Date.now() / 1000 > 60)) h.Authorization = 'Bearer ' + s.access_token; } catch (e) { /* rien */ }
    return fetch(SB.url + '/rest/v1/rpc/' + fn, { method: 'POST', headers: h, body: JSON.stringify(body) })
      .then(function (r) { return r.text().then(function (x) { var j = null; try { j = x ? JSON.parse(x) : null; } catch (e) { /* rien */ } if (!r.ok) throw new Error((j && j.message) || t('err')); return j; }); });
  }
  var IC = '<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12a8 8 0 0 1-11.6 7.1L4 20l1-4.6A8 8 0 1 1 21 12z"/><path d="M9.6 9.5a2.5 2.5 0 1 1 3.4 2.3c-.6.3-1 .8-1 1.4v.3"/><circle cx="12" cy="16.6" r=".6" fill="currentColor"/></svg>';

  function fab() {
    if (fabEl) { fabEl.querySelector('span').textContent = t('fab'); return; }
    fabEl = document.createElement('button');
    fabEl.id = 'lena-chat-fab'; fabEl.type = 'button';
    fabEl.innerHTML = IC + '<span>' + esc(t('fab')) + '</span><i></i>';
    fabEl.onclick = function () { open(); };
    document.body.appendChild(fabEl);
  }
  function unreadDot() {
    var n = thread ? (thread.messages || []).filter(function (m) { return m.role !== 'client'; }).length : 0;
    var on = n > seen && !(root && root.classList.contains('on'));
    if (fabEl) fabEl.classList.toggle('new', on);
  }
  function load() {
    var tk = token(false);
    if (!tk || C.demo) return Promise.resolve(null);
    return rpc('mk_shop_thread', { p_slug: C.slug, p_token: tk }).then(function (d) {
      var before = thread ? (thread.messages || []).length : -1;
      thread = d;
      if (root && root.classList.contains('on') && (thread ? thread.messages.length : 0) !== before) draw();
      unreadDot();
      return d;
    }).catch(function () { return null; });
  }
  function poll() {
    clearTimeout(timer);
    var isOpen = root && root.classList.contains('on');
    if (!token(false) || C.demo || (!isOpen && document.hidden)) { timer = setTimeout(poll, 30000); return; }
    load().then(function () { timer = setTimeout(poll, isOpen ? 5000 : 30000); });
  }

  function msgHtml(m) {
    var who = m.role === 'client' ? '' : m.role === 'ai' ? '<b class="ch-ai">✦ ' + esc(t('ai')) + '</b>' : '<b>' + esc(C.name) + '</b>';
    return '<div class="ch-m ch-' + esc(m.role) + '">' + who + '<p>' + esc(m.body).replace(/\n/g, '<br>') + '</p></div>';
  }
  function draw() {
    if (!root) return;
    var msgs = thread ? thread.messages || [] : [];
    var aiOn = thread ? thread.ai_on : C.aiOn;
    var prod = (thread && thread.product) || C.product;
    var waiting = msgs.length && msgs[msgs.length - 1].role === 'client';
    root.dir = C.lang === 'ar' ? 'rtl' : 'ltr';
    root.innerHTML = '<div class="ch-box" role="dialog" aria-label="' + esc(t('title')) + '">' +
      '<div class="ch-top"><div><b>' + esc(t('title')) + '</b><small>' + esc(C.name) + ' · ' + esc(aiOn ? t('subAi') : t('sub')) + '</small></div>' +
      '<button class="ch-x" aria-label="' + esc(t('close')) + '">✕</button></div>' +
      (prod ? '<div class="ch-prod">' + (prod.image ? '<img src="' + esc(prod.image) + '" alt="">' : '') + '<span>' + esc(t('about')) + ' <b>' + esc(prod.name) + '</b></span></div>' : '') +
      '<div class="ch-list"><div class="ch-m ch-merchant ch-hello"><b>' + esc(C.name) + '</b><p>' + esc(C.demo ? t('demo') : t('hello')) + '</p></div>' +
      msgs.map(msgHtml).join('') + (waiting ? '<div class="ch-wait">' + esc(t('wait')) + '</div>' : '') + '</div>' +
      '<form class="ch-form">' + (!thread ? '<input class="ch-name" maxlength="60" autocomplete="given-name" placeholder="' + esc(t('name')) + '">' : '') +
      '<div class="ch-row"><textarea rows="1" maxlength="1000" placeholder="' + esc(t('ph')) + '"></textarea><button class="ch-send" aria-label="' + esc(t('send')) + '"><svg viewBox="0 0 24 24" width="20" height="20" fill="currentColor"><path d="M3.4 20.4 21 12 3.4 3.6 3.4 10l12.6 2-12.6 2z"/></svg></button></div></form></div>';
    var list = root.querySelector('.ch-list'); list.scrollTop = list.scrollHeight;
    root.querySelector('.ch-x').onclick = close;
    var ta = root.querySelector('textarea');
    ta.addEventListener('input', function () { ta.style.height = 'auto'; ta.style.height = Math.min(ta.scrollHeight, 120) + 'px'; });
    ta.addEventListener('keydown', function (e) { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); submit(); } });
    root.querySelector('.ch-form').onsubmit = function (e) { e.preventDefault(); submit(); };
    seen = msgs.filter(function (m) { return m.role !== 'client'; }).length;
    try { localStorage.setItem('lena_chat_seen_' + C.slug.toLowerCase(), String(seen)); } catch (e) { /* rien */ }
    unreadDot();
  }
  function submit() {
    if (sending || !root) return;
    var ta = root.querySelector('textarea'), body = ta.value.trim();
    if (body.length < 2) { ta.focus(); return; }
    var nm = root.querySelector('.ch-name');
    if (C.demo) {
      thread = thread || { messages: [], ai_on: true };
      thread.messages.push({ role: 'client', body: body });
      thread.messages.push({ role: 'ai', body: C.lang === 'ar' ? 'هذا مثال على جواب أوتوماتيك. في البوتيك الحقيقية، LENA IA يجاوب كان من معلومات البوتيك.' : 'Ceci est un exemple de réponse automatique. Dans la vraie boutique, LENA IA répond seulement avec les informations de la boutique.' });
      draw(); return;
    }
    sending = true; root.querySelector('.ch-send').disabled = true;
    rpc('mk_shop_ask', { p_slug: C.slug, p_token: token(true), p_body: body, p_name: nm ? nm.value.trim() || null : null, p_product: C.product ? C.product.id : null })
      .then(function (d) { thread = d; draw(); poll(); })
      .catch(function (e) { alert1(e.message || t('err')); })
      .then(function () { sending = false; var b = root && root.querySelector('.ch-send'); if (b) b.disabled = false; });
  }
  function alert1(msg) {
    var l = root && root.querySelector('.ch-list'); if (!l) return;
    var d = document.createElement('div'); d.className = 'ch-err'; d.textContent = msg; l.appendChild(d); l.scrollTop = l.scrollHeight;
  }
  function open(product) {
    if (product) C.product = { id: product.id, name: product.name, image: (product.images || [])[0] || product.image || null };
    if (!root) { root = document.createElement('div'); root.id = 'lena-chat'; document.body.appendChild(root);
      root.addEventListener('click', function (e) { if (e.target === root) close(); }); }
    root.classList.add('on'); document.documentElement.classList.add('ch-open');
    draw();
    load().then(function () { poll(); });
    setTimeout(function () { var ta = root.querySelector('textarea'); if (ta && matchMedia('(min-width:700px)').matches) ta.focus(); }, 60);
  }
  function close() {
    if (!root) return; root.classList.remove('on'); document.documentElement.classList.remove('ch-open');
    if (!(thread && thread.messages && thread.messages.length)) C.product = null;
    unreadDot(); poll();
  }
  window.addEventListener('keydown', function (e) { if (e.key === 'Escape' && root && root.classList.contains('on')) close(); });
  document.addEventListener('visibilitychange', function () { if (!document.hidden) poll(); });

  window.LENA_CHAT = {
    init: function (o) {
      C.slug = o.slug || ''; C.name = o.name || ''; C.lang = o.lang || 'fr'; C.demo = !!o.demo; C.aiOn = !!o.aiOn;
      if (!C.slug || !SB.url) return;
      fab();
      seen = Number(safe('lena_chat_seen_' + C.slug.toLowerCase())) || 0;
      if (token(false)) load().then(function (d) {
        poll();
      });
    },
    open: open,
    setLang: function (l) { C.lang = l; fab(); if (root && root.classList.contains('on')) draw(); },
    label: function () { return t('ask'); },
  };
  function safe(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }
})();
