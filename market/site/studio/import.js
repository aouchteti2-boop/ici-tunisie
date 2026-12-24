// LENA Studio — « Importer depuis mon ancien site » : le commerçant colle l'adresse de son site, LENA trouve les produits
// (Shopify, WooCommerce ou fiches produits), il coche ceux qu'il veut, et ils sont créés HORS LIGNE avec leurs photos.
// Utilise la fonction serveur mk-import-site. S'enregistre par window.LENA_STUDIO_IMPORT(A) ; products.js l'affiche.
(function () {
  'use strict';
  var TX = {
    fr: {
      btn: 'Importer depuis mon ancien site', title: 'Importer mes produits', back: 'Retour aux produits',
      intro: 'Collez l\u2019adresse de votre site (Shopify, WooCommerce, WordPress ou autre). LENA trouve vos produits, leurs photos et leurs prix.',
      url: 'Adresse de votre site', ph: 'www.ma-boutique.tn', find: 'Chercher mes produits', finding: 'Recherche en cours… (jusqu\u2019à 1 minute)',
      none: 'Aucun produit trouvé sur ce site. Vérifiez l\u2019adresse, ou ajoutez vos produits à la main.',
      found: '{n} produits trouvés', all: 'Tout cocher', noneSel: 'Tout décocher', noPrice: 'Prix introuvable : ajoutez ce produit à la main',
      go: 'Importer {n} produits', going: 'Import en cours : {d} / {n}', photos: '{n} photos',
      done: '{n} produits importés.', doneHint: 'Ils sont HORS LIGNE : vérifiez le prix, la catégorie et le stock, puis affichez-les (œil).',
      failed: '{n} non importés', demo: 'Exemple : rien n\u2019est enregistré.', again: 'Importer un autre site',
      dsT: 'Votre design, en plus beau', dsS: 'LENA reprend vos couleurs, votre logo, votre bannière et vos polices, sur le modèle Pro « {tpl} ».',
      dsOn: 'Créer mon site LENA dans ce style', dsFont: 'Police', dsDone: 'Votre nouveau design est prêt (brouillon).', dsSee: 'Voir mon nouveau design',
      dsHint: 'Rien n\u2019est publié : regardez-le, changez ce que vous voulez, puis « Publier ».', goDesign: 'Créer mon design', goBoth: 'Importer {n} produits + le design',
    },
    ar: {
      btn: 'جيب المنتوجات من السيت القديم', title: 'جيب المنتوجات متاعي', back: 'ارجع للمنتوجات',
      intro: 'حطّ رابط السيت متاعك (Shopify، WooCommerce، WordPress ولا غيرهم). LENA تلقى المنتوجات والتصاور والسوام.',
      url: 'رابط السيت متاعك', ph: 'www.ma-boutique.tn', find: 'لوّج على المنتوجات', finding: 'نلوّجو… (حتى دقيقة)',
      none: 'ما لقينا حتى منتوج في السيت هذا. ثبّت في الرابط، ولا زيد المنتوجات بيدك.',
      found: 'لقينا {n} منتوج', all: 'اختار الكل', noneSel: 'نحّي الكل', noPrice: 'السوم ما لقيناهش: زيدو بيدك',
      go: 'جيب {n} منتوج', going: 'نجيبو: {d} / {n}', photos: '{n} تصاور',
      done: 'جبنا {n} منتوج.', doneHint: 'هوما مخبّيين: ثبّت السوم والصنف والستوك، ومن بعد ورّيهم (العين).',
      failed: '{n} ما تجابوش', demo: 'مثال: حتى شي ما يتسجّل.', again: 'جيب من سيت آخر',
      dsT: 'الديزاين متاعك، أحلى', dsS: 'LENA تاخذ الألوان، اللوغو، البانيار والخطوط متاعك، على الموديل برو « {tpl} ».',
      dsOn: 'اعمل السيت متاعي في LENA بهالستيل', dsFont: 'الخط', dsDone: 'الديزاين الجديد حاضر (مسودّة).', dsSee: 'شوف الديزاين الجديد',
      dsHint: 'حتى شي ما تنشر: شوفو، بدّل اللي تحب، ومن بعد « Publier ».', goDesign: 'اعمل الديزاين', goBoth: 'جيب {n} منتوج + الديزاين',
    },
  };
  var DEMO = [
    { name: 'Montre automatique acier', price: 239, old_price: 289, images: ['/b/demo/montre.jpg'], variants: [], description: '' },
    { name: 'Parfum oriental 100 ml', price: 95, old_price: null, images: ['/b/demo/parfum.jpg'], variants: [{ label: '50 ml', price: 65 }, { label: '100 ml', price: 95 }], description: '' },
    { name: 'Sac bandoulière', price: null, old_price: null, images: ['/b/demo/sac.jpg'], variants: [], description: '' },
  ];

  var DEMO_DESIGN = { title: 'Maison Yasmine', tagline: 'Montres et parfums', logo: null, cover: '/b/demo/cover.jpg', color: '#7A3E2B', accent: '#C9A227',
    dark: false, font: 'Inter', hfont: 'Playfair Display', radius: 6, template: 'elegance', fonts_seen: ['Cormorant Garamond', 'Lato'] };
  var TPL_NAME = function (id, L) { var x = (window.LENA_TEMPLATES || []).filter(function (t) { return t.id === id; })[0]; return x ? (L === 'ar' ? x.ar : x.fr) : id; };

  window.LENA_STUDIO_IMPORT = function (A) {
    var st = { url: '', busy: false, err: '', items: null, sel: {}, source: '', progress: null, result: null, design: null, useDesign: true };
    function t(k, v) { var s = (TX[A.lang()] || TX.fr)[k] || TX.fr[k] || k; if (v) Object.keys(v).forEach(function (x) { s = s.replace('{' + x + '}', v[x]); }); return s; }
    var esc = A.esc, I = A.I;
    function money(v) { return v == null ? '—' : (Math.round(Number(v) * 1000) / 1000).toString().replace('.', ',') + ' DT'; }
    function count() { return Object.keys(st.sel).filter(function (k) { return st.sel[k]; }).length; }

    function pane() {
      var h = '<div class="im-top"><button class="ghost" id="im-back">' + I('back') + t('back') + '</button><h3>' + t('title') + '</h3></div>';
      if (st.result) {
        return h + '<div class="im-done">' + I('check') + '<p><b>' + t('done', { n: st.result.ok }) + '</b></p>' +
          (st.result.ko ? '<p class="hint">' + t('failed', { n: st.result.ko }) + '</p>' : '') + (st.result.ok ? '<p class="hint">' + t('doneHint') + '</p>' : '') +
          (st.result.design ? '<p><b>' + t('dsDone') + '</b></p><p class="hint">' + t('dsHint') + '</p><button class="primary wide" id="im-see">' + I('eye') + t('dsSee') + '</button>' : '') +
          '<button class="' + (st.result.design ? 'ghost' : 'primary') + ' wide" id="im-list">' + t('back') + '</button><button class="ghost wide" id="im-again">' + t('again') + '</button></div>';
      }
      if (!st.items) {
        return h + '<p class="hint">' + t('intro') + '</p><label class="fl"><span>' + t('url') + '</span><input id="im-url" type="url" inputmode="url" autocomplete="url" placeholder="' + t('ph') + '" value="' + esc(st.url) + '"></label>' +
          (st.err ? '<p class="im-err">' + esc(st.err) + '</p>' : '') +
          '<button class="primary wide" id="im-find"' + (st.busy ? ' disabled' : '') + '>' + (st.busy ? t('finding') : t('find')) + '</button>';
      }
      var d = st.design, n = count();
      var card = d ? '<div class="im-ds' + (st.useDesign ? ' on' : '') + '"><label class="im-dsh"><input type="checkbox" id="im-ds"' + (st.useDesign ? ' checked' : '') + (st.progress ? ' disabled' : '') + '><b>' + t('dsOn') + '</b></label>' +
        '<div class="im-dsp" style="--c:' + esc(d.color || '#0B1F3A') + ';--a:' + esc(d.accent || d.color || '#F26B21') + ';--r:' + Math.min(18, Number(d.radius) || 12) + 'px">' +
        '<div class="im-cv"' + (d.cover ? ' style="background-image:url(\'' + esc(d.cover) + '\')"' : '') + '><span class="im-lg"' + (d.logo ? ' style="background-image:url(\'' + esc(d.logo) + '\')"' : '') + '>' + (d.logo ? '' : esc((d.title || '?').slice(0, 1))) + '</span></div>' +
        '<div class="im-dsb"><b style="font-family:\'' + esc(d.hfont) + '\',serif">' + esc(d.title) + '</b><small>' + esc(d.tagline || '') + '</small>' +
        '<div class="im-sw"><i style="background:var(--c)"></i><i style="background:var(--a)"></i><em>' + t('dsFont') + ' : ' + esc(d.hfont) + (d.font !== d.hfont ? ' / ' + esc(d.font) : '') + '</em></div>' +
        '<span class="im-btn">' + esc(A.lang() === 'ar' ? 'كموندي' : 'Commander') + '</span></div></div>' +
        '<p class="hint small">' + t('dsS', { tpl: TPL_NAME(d.template, A.lang()) }) + '</p></div>' : '';
      if (!st.items.length && !d) return h + '<p class="im-err">' + t('none') + '</p><button class="ghost wide" id="im-again">' + t('again') + '</button>';
      var label = st.progress ? t('going', st.progress) : n && d && st.useDesign ? t('goBoth', { n: n }) : n ? t('go', { n: n }) : t('goDesign');
      var can = !st.progress && (n || (d && st.useDesign));
      if (!st.items.length) return h + card + '<p class="im-err">' + t('none') + '</p><div class="im-go"><button class="primary wide" id="im-go"' + (can ? '' : ' disabled') + '>' + label + '</button></div>';
      return h + card + '<p class="hint"><b>' + t('found', { n: st.items.length }) + '</b> · ' + esc(st.url) + '</p>' +
        '<div class="im-bar"><button class="ghost" id="im-all">' + t('all') + '</button><button class="ghost" id="im-none">' + t('noneSel') + '</button></div>' +
        '<div class="im-list">' + st.items.map(function (p, i) {
          var im = p.images[0];
          return '<label class="im-row' + (st.sel[i] ? ' on' : '') + '"><input type="checkbox" data-i="' + i + '"' + (st.sel[i] ? ' checked' : '') + (st.progress || !p.price ? ' disabled' : '') + '>' +
            '<span class="pr-im"' + (im ? ' style="background-image:url(\'' + esc(im) + '\')"' : '') + '>' + (im ? '' : I('image')) + '</span>' +
            '<span class="pr-tx"><b>' + esc(p.name) + '</b><small>' + (p.price ? money(p.price) + (p.old_price ? ' <s>' + money(p.old_price) + '</s>' : '') : '<em class="st-low">' + t('noPrice') + '</em>') +
            ' · ' + t('photos', { n: p.images.length }) + (p.variants.length ? ' · ' + p.variants.length + ' options' : '') + '</small></span></label>';
        }).join('') + '</div>' +
        (st.err ? '<p class="im-err">' + esc(st.err) + '</p>' : '') +
        '<div class="im-go"><button class="primary wide" id="im-go"' + (can ? '' : ' disabled') + '>' + label + '</button></div>';
    }

    function bind(el, onBack) {
      var q = function (s) { return el.querySelector(s); };
      q('#im-back').onclick = function () { if (!st.progress) onBack(false); };
      var l = q('#im-list'); if (l) l.onclick = function () { var changed = !!(st.result && st.result.ok); reset(); onBack(changed); };
      var ag = q('#im-again'); if (ag) ag.onclick = function () { reset(); A.redraw(); };
      var f = q('#im-find'); if (f) f.onclick = find;
      var u = q('#im-url'); if (u) { u.oninput = function () { st.url = u.value; }; u.onkeydown = function (e) { if (e.key === 'Enter') { e.preventDefault(); find(); } }; }
      var a = q('#im-all'); if (a) a.onclick = function () { st.items.forEach(function (p, i) { st.sel[i] = !!p.price; }); A.redraw(); };
      var nn = q('#im-none'); if (nn) nn.onclick = function () { st.sel = {}; A.redraw(); };
      Array.prototype.forEach.call(el.querySelectorAll('[data-i]'), function (c) { c.onchange = function () { st.sel[c.getAttribute('data-i')] = c.checked; A.redraw(); }; });
      var g = q('#im-go'); if (g) g.onclick = go;
      var ds = q('#im-ds'); if (ds) ds.onchange = function () { st.useDesign = ds.checked; A.redraw(); };
      var see = q('#im-see'); if (see) see.onclick = function () { location.href = location.pathname; };
    }
    function reset() { st.url = ''; st.busy = false; st.err = ''; st.items = null; st.sel = {}; st.progress = null; st.result = null; st.design = null; st.useDesign = true; }

    function find() {
      var url = (st.url || '').trim();
      if (url.length < 4) { st.err = t('url') + ' ?'; return A.redraw(); }
      st.busy = true; st.err = ''; A.redraw();
      var p = A.demo ? new Promise(function (r) { setTimeout(function () { r({ items: DEMO, source: 'demo', design: DEMO_DESIGN }); }, 700); }) : A.fn('mk-import-site', { action: 'scan', url: url });
      p.then(function (j) {
        st.busy = false; st.items = j.items || []; st.source = j.source || ''; st.design = j.design && (j.design.color || j.design.logo || j.design.cover) ? j.design : null; st.useDesign = !!st.design;
        st.sel = {}; st.items.forEach(function (p, i) { st.sel[i] = !!p.price; });
        A.redraw();
      }).catch(function (e) { st.busy = false; st.err = e.message; A.redraw(); });
    }

    function go() {
      var chosen = st.items.filter(function (_, i) { return st.sel[i]; });
      var withDesign = !!(st.design && st.useDesign);
      if (!chosen.length && !withDesign) return;
      if (A.demo) { st.result = { ok: chosen.length, ko: 0, design: withDesign }; A.toast(t('demo')); return A.redraw(); }
      var ok = 0, ko = 0, done = 0;
      st.progress = { d: 0, n: chosen.length + (withDesign ? 1 : 0) }; st.err = ''; A.redraw();
      var designDone = false;
      // Par paquets de 5 : les photos sont copiées dans LENA, chaque paquet prend quelques secondes
      var chunks = []; for (var i = 0; i < chosen.length; i += 5) chunks.push(chosen.slice(i, i + 5));
      chunks.reduce(function (prev, c) {
        return prev.then(function () {
          return A.fn('mk-import-site', { action: 'import', items: c }).then(function (j) {
            (j.done || []).forEach(function (d) { if (d.id) ok++; else ko++; });
          }).catch(function (e) { ko += c.length; st.err = e.message; })
            .then(function () { done += c.length; st.progress = { d: done, n: chosen.length }; A.redraw(); });
        });
      }, Promise.resolve()).then(function () {
        if (!withDesign) return;
        return A.fn('mk-import-site', { action: 'apply_design', design: st.design }).then(function () { designDone = true; })
          .catch(function (e) { st.err = e.message; });
      }).then(function () { st.progress = null; st.result = { ok: ok, ko: ko, design: designDone }; A.redraw(); });
    }

    return { label: function () { return t('btn'); }, pane: pane, bind: bind, busy: function () { return !!st.progress; } };
  };
})();
