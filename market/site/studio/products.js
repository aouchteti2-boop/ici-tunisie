// LENA Studio — onglet « Produits » : le commerçant ajoute et modifie ses produits depuis le téléphone ou l'ordinateur.
// Utilise les mêmes fonctions que l'app : mk_merchant_products, mk_product_save, mk_product_quick, mk_product_delete, mk_home (catégories).
// S'enregistre auprès du Studio par window.LENA_STUDIO_PRODUCTS(api) ; le Studio fournit rpc, upload, shrink, t, I, esc, toast, reload.
(function () {
  'use strict';
  var TX = {
    fr: {
      products: 'Produits', addP: 'Ajouter un produit', search: 'Chercher un produit', none: 'Pas encore de produit. Ajoutez le premier : photo, nom, prix.',
      online: 'En ligne', offline: 'Hors ligne', stock: 'Stock', newP: 'Nouveau produit', editP: 'Modifier le produit',
      photos: 'Photos', photosHint: 'Jusqu\u2019à 8 photos. La première est la photo principale.', addPhoto: 'Ajouter', main: 'Principale',
      pname: 'Nom du produit', price: 'Prix (DT)', oldPrice: 'Ancien prix (promo, facultatif)', cat: 'Catégorie', chooseCat: 'Choisir…',
      desc: 'Description', variants: 'Options (taille, couleur…)', vLabel: 'Option', vPrice: 'Prix', vStock: 'Stock', addV: 'Ajouter une option',
      specs: 'Caractéristiques', specsHint: 'Une par ligne : Matière : cuir', show: 'Afficher sur mon site', saveP: 'Enregistrer', saveOff: 'Enregistrer hors ligne',
      del: 'Supprimer le produit', delQ: 'Supprimer ce produit ? Cette action est définitive.', saved: 'Produit enregistré', deleted: 'Produit supprimé',
      needName: 'Écrivez le nom du produit.', needPrice: 'Écrivez un prix valide.', incomplete: 'Fiche incomplète. Vous pouvez l\u2019enregistrer hors ligne et la compléter plus tard.',
      count: '{n} produits', lowStock: 'Bientôt épuisé', soldOut: 'Épuisé', aiDesc: 'Écrire la description avec LENA IA', demo: 'Exemple : rien n\u2019est enregistré.',
      left: '←', right: '→', remove: 'Retirer',
    },
    ar: {
      products: 'المنتوجات', addP: 'زيد منتوج', search: 'لوّج على منتوج', none: 'مازال ما فماش منتوجات. زيد الأوّل: تصويرة، اسم، سوم.',
      online: 'ظاهر', offline: 'مخبّي', stock: 'الستوك', newP: 'منتوج جديد', editP: 'بدّل المنتوج',
      photos: 'التصاور', photosHint: 'حتى 8 تصاور. الأولى هي التصويرة الرئيسية.', addPhoto: 'زيد', main: 'الرئيسية',
      pname: 'اسم المنتوج', price: 'السوم (دينار)', oldPrice: 'السوم القديم (برومو، اختياري)', cat: 'الصنف', chooseCat: 'اختار…',
      desc: 'الوصف', variants: 'الاختيارات (قياس، لون…)', vLabel: 'الاختيار', vPrice: 'السوم', vStock: 'الستوك', addV: 'زيد اختيار',
      specs: 'المميّزات', specsHint: 'وحدة في كل سطر: المادة : جلد', show: 'يبان في السيت متاعي', saveP: 'سجّل', saveOff: 'سجّل مخبّي',
      del: 'فسّخ المنتوج', delQ: 'تفسّخ المنتوج هذا؟ ما ترجعش فيها.', saved: 'المنتوج تسجّل', deleted: 'المنتوج تفسّخ',
      needName: 'اكتب اسم المنتوج.', needPrice: 'اكتب سوم صحيح.', incomplete: 'الفيشة ناقصة. تنجم تسجّلها مخبّية وتكمّلها بعد.',
      count: '{n} منتوج', lowStock: 'قريب يوفى', soldOut: 'وفى', aiDesc: 'اكتب الوصف مع LENA IA', demo: 'مثال: حتى شي ما يتسجّل.',
      left: '→', right: '←', remove: 'نحّي',
    },
  };
  var DEMO_LIST = [
    { id: 'd1', name: 'Montre classique cuir marron', price: 129, old_price: 159, stock: 8, active: true, images: ['/b/demo/montre.jpg'], description: 'Boîtier doré 40 mm, bracelet en cuir véritable.', variants: [], specs: [] },
    { id: 'd2', name: 'Parfum floral 100 ml', price: 89, stock: 12, active: true, images: ['/b/demo/parfum.jpg'], description: 'Notes de rose et de jasmin.', variants: [{ label: '50 ml', price: 59 }, { label: '100 ml', price: 89 }], specs: [] },
    { id: 'd3', name: 'Sac à main en cuir', price: 149, old_price: 189, stock: 3, active: true, images: ['/b/demo/sac.jpg'], description: '', variants: [], specs: [] },
    { id: 'd8', name: 'Rouge à lèvres mat', price: 35, stock: 0, active: false, images: ['/b/demo/rouge.jpg'], description: '', variants: [], specs: [] },
  ];

  window.LENA_STUDIO_PRODUCTS = function (A) {
    var st = { list: null, cats: null, q: '', edit: null, busy: false, err: '', imp: false };
    // Import depuis l'ancien site du commerçant (import.js)
    var IM = window.LENA_STUDIO_IMPORT ? window.LENA_STUDIO_IMPORT(A) : null;
    function t(k) { var L = A.lang(); return (TX[L] || TX.fr)[k] || TX.fr[k] || A.t(k); }
    var I = A.I, esc = A.esc;
    function money(v) { var n = Number(v || 0); return (Math.round(n * 1000) / 1000).toString().replace('.', ',') + ' DT'; }
    function load() {
      if (A.demo) { st.list = st.list || DEMO_LIST.slice(); st.cats = st.cats || []; return Promise.resolve(); }
      return Promise.all([
        A.rpc('mk_merchant_products').then(function (l) { st.list = l || []; }),
        st.cats ? null : A.rpc('mk_home').then(function (h) { st.cats = (h && h.categories) || []; }).catch(function () { st.cats = []; }),
      ]).catch(function (e) { st.list = st.list || []; A.toast(e.message, true); });
    }
    function catRow(id) { return (st.cats || []).filter(function (c) { return String(c.id) === String(id); })[0] || null; }
    function catName(c) { return c ? (A.lang() === 'ar' ? (c.name_ar || c.name) : (c.name_fr || c.name)) : ''; }

    // ---------------------------------------------------------------- Liste
    function paneList() {
      if (!st.list) { load().then(A.redraw); return '<div class="boot">…</div>'; }
      var q = st.q.toLowerCase(), l = st.list.filter(function (p) { return !q || String(p.name || '').toLowerCase().indexOf(q) >= 0; });
      return '<div class="pr-top"><button class="primary wide" id="pr-add">' + I('add') + t('addP') + '</button>' +
        (IM ? '<button class="ghost wide" id="pr-imp">' + I('download') + esc(IM.label()) + '</button>' : '') +
        '<label class="pr-search">' + I('list') + '<input id="pr-q" placeholder="' + t('search') + '" value="' + esc(st.q) + '"></label>' +
        '<p class="hint small">' + t('count').replace('{n}', st.list.length) + '</p></div>' +
        (st.list.length ? '<div class="pr-list">' + l.map(function (p) {
          var im = (p.images || [])[0], s = Number(p.stock || 0);
          return '<div class="pr-row' + (p.active === false ? ' off' : '') + '" data-pid="' + esc(p.id) + '"><span class="pr-im"' + (im ? ' style="background-image:url(\'' + esc(A.pub(im)) + '\')"' : '') + '>' + (im ? '' : I('image')) + '</span>' +
            '<span class="pr-tx"><b>' + esc(p.name) + '</b><small>' + money(p.price) + (p.old_price ? ' <s>' + money(p.old_price) + '</s>' : '') + ' · ' +
            (s <= 0 ? '<em class="st-bad">' + t('soldOut') + '</em>' : s <= 5 ? '<em class="st-low">' + t('lowStock') + ' (' + s + ')</em>' : t('stock') + ' ' + s) + '</small></span>' +
            '<button class="pr-vis" data-vis="' + esc(p.id) + '" title="' + (p.active === false ? t('offline') : t('online')) + '">' + I(p.active === false ? 'eyeOff' : 'eye') + '</button></div>';
        }).join('') + '</div>' : '<div class="pr-empty">' + I('bag') + '<p>' + t('none') + '</p></div>');
    }
    function bindList(el) {
      var im = el.querySelector('#pr-imp'); if (im) im.onclick = function () { st.imp = true; A.redraw(); };
      var a = el.querySelector('#pr-add'); if (a) a.onclick = function () { open({ id: null, name: '', price: '', old_price: '', stock: 1, active: true, images: [], description: '', variants: [], specs: [], category_id: null }); };
      var q = el.querySelector('#pr-q'); if (q) q.oninput = function () { st.q = q.value; var pos = q.selectionStart; A.redraw(); var n = document.getElementById('pr-q'); if (n) { n.focus(); n.setSelectionRange(pos, pos); } };
      Array.prototype.forEach.call(el.querySelectorAll('.pr-row'), function (r) {
        r.onclick = function (e) {
          var id = r.getAttribute('data-pid'), p = st.list.filter(function (x) { return String(x.id) === id; })[0];
          if (e.target.closest('[data-vis]')) return toggleVis(p);
          open(JSON.parse(JSON.stringify(p)));
        };
      });
    }
    function toggleVis(p) {
      var next = p.active === false;
      if (A.demo) { p.active = next; A.redraw(); return A.toast(t('demo')); }
      A.rpc('mk_product_save', payload(p, next)).then(function () { p.active = next; A.redraw(); A.reload(); A.toast(t('saved')); })
        .catch(function (e) { A.toast(/incompl/i.test(e.message) ? t('incomplete') : e.message, true); open(JSON.parse(JSON.stringify(p))); });
    }

    // ---------------------------------------------------------------- Fiche produit
    function open(p) {
      p.variants = Array.isArray(p.variants) ? p.variants : [];
      p.specs = Array.isArray(p.specs) ? p.specs : [];
      st.edit = p; st.err = ''; A.go('product');
    }
    function specFields() { var c = catRow(st.edit.category_id); return (c && Array.isArray(c.fields)) ? c.fields : []; }
    function specVal(f) { var s = st.edit.specs.filter(function (x) { return x && (x.id === f.k || String(x.k || '').toLowerCase() === String(f.fr || '').toLowerCase()); })[0]; return s ? s.v : ''; }
    function freeSpecs() {
      var ids = specFields().map(function (f) { return f.k; }), labels = specFields().map(function (f) { return String(f.fr || '').toLowerCase(); });
      return st.edit.specs.filter(function (x) { return x && ids.indexOf(x.id) < 0 && labels.indexOf(String(x.k || '').toLowerCase()) < 0 && (x.k || x.v); })
        .map(function (x) { return (x.k || x.label || '') + ' : ' + (x.v || x.value || ''); }).join('\n');
    }
    function paneEdit() {
      var p = st.edit, ims = p.images || [];
      return '<div class="ph"><button class="back" id="pe-back">' + I('back', 'flip') + t('back') + '</button><b>' + I('bag') + (p.id ? t('editP') : t('newP')) + '</b></div>' +
        '<h4>' + t('photos') + '</h4><div class="pe-ims">' + ims.map(function (u, i) {
          return '<div class="pe-im" style="background-image:url(\'' + esc(A.pub(u)) + '\')">' + (i === 0 ? '<em>' + t('main') + '</em>' : '') +
            '<div class="pe-imb">' + (i > 0 ? '<button data-mv="' + i + '" data-d="-1" title="' + t('left') + '">' + I('back', 'flip') + '</button>' : '') +
            '<button data-rmi="' + i + '" title="' + t('remove') + '">' + I('trash') + '</button></div></div>';
        }).join('') + (ims.length < 8 ? '<button class="pe-add" id="pe-pic">' + I('upload') + '<span>' + t('addPhoto') + '</span></button>' : '') + '</div>' +
        '<p class="hint small">' + t('photosHint') + '</p>' +
        '<label class="f"><span>' + t('pname') + '</span><input id="pe-name" maxlength="120" value="' + esc(p.name) + '"></label>' +
        '<div class="pe-2"><label class="f"><span>' + t('price') + '</span><input id="pe-price" inputmode="decimal" value="' + esc(p.price) + '"></label>' +
        '<label class="f"><span>' + t('stock') + '</span><input id="pe-stock" inputmode="numeric" value="' + esc(p.stock == null ? '' : p.stock) + '"></label></div>' +
        '<label class="f"><span>' + t('oldPrice') + '</span><input id="pe-old" inputmode="decimal" value="' + esc(p.old_price || '') + '"></label>' +
        ((st.cats || []).length ? '<label class="f"><span>' + t('cat') + '</span><select id="pe-cat"><option value="">' + t('chooseCat') + '</option>' + st.cats.map(function (c) {
          return '<option value="' + esc(c.id) + '"' + (String(c.id) === String(p.category_id) ? ' selected' : '') + '>' + esc(catName(c)) + '</option>'; }).join('') + '</select></label>' : '') +
        '<label class="f"><span>' + t('desc') + '</span><textarea id="pe-desc" rows="4" maxlength="3000">' + esc(p.description || '') + '</textarea></label>' +
        (A.demo ? '' : '<button class="link" id="pe-ai">' + I('sparkle') + ' ' + t('aiDesc') + '</button>') +
        (specFields().length ? '<h4>' + t('specs') + '</h4>' + specFields().map(function (f, i) {
          return '<label class="f"><span>' + esc(A.lang() === 'ar' ? (f.ar || f.fr) : f.fr) + (f.required ? ' *' : '') + '</span><input data-sf="' + i + '" value="' + esc(specVal(f)) + '"></label>'; }).join('') : '') +
        '<label class="f"><span>' + (specFields().length ? '+ ' : '') + t('specs') + '</span><textarea id="pe-specs" rows="3" placeholder="' + esc(t('specsHint')) + '">' + esc(freeSpecs()) + '</textarea></label>' +
        '<h4>' + t('variants') + '</h4><div class="pe-vars">' + p.variants.map(function (v, i) {
          return '<div class="pe-v"><input data-vl="' + i + '" placeholder="' + t('vLabel') + '" value="' + esc(v.label || '') + '"><input data-vp="' + i + '" inputmode="decimal" placeholder="' + t('vPrice') + '" value="' + esc(v.price == null ? '' : v.price) + '">' +
            '<input data-vs="' + i + '" inputmode="numeric" placeholder="' + t('vStock') + '" value="' + esc(v.stock == null ? '' : v.stock) + '"><button class="link danger" data-rv="' + i + '">' + I('trash') + '</button></div>';
        }).join('') + '<button class="ghost wide" id="pe-addv">' + I('add') + t('addV') + '</button></div>' +
        '<label class="sw" style="margin-top:12px"><input type="checkbox" id="pe-on"' + (p.active === false ? '' : ' checked') + '><span></span>' + t('show') + '</label>' +
        (st.err ? '<p class="warn">' + esc(st.err) + '</p>' : '') +
        '<div class="pe-act"><button class="primary wide" id="pe-save"' + (st.busy ? ' disabled' : '') + '>' + I('check') + (st.busy ? '…' : t('saveP')) + '</button>' +
        (st.err && /incompl|ناقصة/i.test(st.err) ? '<button class="ghost wide" id="pe-off">' + t('saveOff') + '</button>' : '') +
        (p.id ? '<button class="link danger" id="pe-del">' + I('trash') + ' ' + t('del') + '</button>' : '') + '</div>';
    }
    function collect() {
      var p = st.edit, g = function (id) { var e = document.getElementById(id); return e ? e.value : ''; };
      p.name = g('pe-name').trim(); p.price = g('pe-price').replace(',', '.').trim(); p.old_price = g('pe-old').replace(',', '.').trim();
      p.stock = g('pe-stock').trim(); p.description = g('pe-desc');
      var c = document.getElementById('pe-cat'); if (c) p.category_id = c.value ? Number(c.value) : null;
      var on = document.getElementById('pe-on'); if (on) p.active = on.checked;
      p.variants = p.variants.map(function (v, i) {
        var o = { label: g2('[data-vl="' + i + '"]').trim() }, pr = g2('[data-vp="' + i + '"]').replace(',', '.').trim(), sk = g2('[data-vs="' + i + '"]').trim();
        if (pr) o.price = Number(pr); if (sk) o.stock = Number(sk); if (v.image) o.image = v.image; return o;
      });
      var fs = specFields(), specs = [];
      fs.forEach(function (f, i) { var v = g2('[data-sf="' + i + '"]').trim(); if (v) specs.push({ id: f.k, k: f.fr, v: v }); });
      g('pe-specs').split('\n').forEach(function (line) { var k = line.indexOf(':'); if (k > 0) specs.push({ k: line.slice(0, k).trim(), v: line.slice(k + 1).trim() }); });
      p.specs = specs;
      function g2(sel) { var e = document.querySelector(sel); return e ? e.value : ''; }
    }
    function payload(p, active) {
      return { p_id: p.id || null, p_name: String(p.name || '').trim(), p_description: p.description || '', p_category: p.category_id == null || p.category_id === '' ? null : Number(p.category_id),
        p_price: Number(p.price), p_old_price: p.old_price ? Number(p.old_price) : null, p_stock: p.stock === '' || p.stock == null ? 0 : Math.max(0, parseInt(p.stock, 10) || 0),
        p_images: p.images || [], p_specs: p.specs || [], p_variants: (p.variants || []).filter(function (v) { return v.label; }), p_active: active == null ? p.active !== false : active };
    }
    function save(forceOff) {
      collect(); var p = st.edit;
      if (p.name.length < 2) { st.err = t('needName'); return A.redraw(); }
      if (!(Number(p.price) > 0)) { st.err = t('needPrice'); return A.redraw(); }
      if (forceOff) p.active = false;
      if (A.demo) { if (!p.id) { p.id = 'n' + Date.now(); st.list.unshift(p); } else st.list = st.list.map(function (x) { return String(x.id) === String(p.id) ? p : x; }); A.toast(t('demo')); st.edit = null; return A.go('products'); }
      st.busy = true; st.err = ''; A.redraw();
      A.rpc('mk_product_save', payload(p)).then(function (id) {
        st.busy = false; st.edit = null; st.list = null; A.toast(t('saved')); A.reload(); A.go('products');
      }).catch(function (e) { st.busy = false; st.err = /incompl/i.test(e.message) ? e.message + ' ' + t('incomplete') : e.message; A.redraw(); });
    }
    function bindEdit(el) {
      el.querySelector('#pe-back').onclick = function () { st.edit = null; A.go('products'); };
      var keep = function () { collect(); };
      var pic = el.querySelector('#pe-pic'); if (pic) pic.onclick = function () {
        keep();
        var i = document.createElement('input'); i.type = 'file'; i.accept = 'image/*'; i.multiple = true;
        i.onchange = function () {
          var files = Array.prototype.slice.call(i.files || [], 0, 8 - (st.edit.images || []).length);
          var chain = Promise.resolve();
          files.forEach(function (f) { chain = chain.then(function () {
            return A.shrink(f, 1600, false).then(function (sf) {
              if (A.demo) { st.edit.images.push(URL.createObjectURL(sf)); return; }
              return A.upload(sf).then(function (path) { if (path) st.edit.images.push(path); });
            }).then(A.redraw);
          }); });
        };
        i.click();
      };
      Array.prototype.forEach.call(el.querySelectorAll('[data-rmi]'), function (b) { b.onclick = function () { keep(); st.edit.images.splice(Number(b.getAttribute('data-rmi')), 1); A.redraw(); }; });
      Array.prototype.forEach.call(el.querySelectorAll('[data-mv]'), function (b) { b.onclick = function () { keep(); var i = Number(b.getAttribute('data-mv')), a = st.edit.images; var x = a[i]; a[i] = a[i - 1]; a[i - 1] = x; A.redraw(); }; });
      var av = el.querySelector('#pe-addv'); if (av) av.onclick = function () { keep(); st.edit.variants.push({ label: '' }); A.redraw(); };
      Array.prototype.forEach.call(el.querySelectorAll('[data-rv]'), function (b) { b.onclick = function () { keep(); st.edit.variants.splice(Number(b.getAttribute('data-rv')), 1); A.redraw(); }; });
      var cat = el.querySelector('#pe-cat'); if (cat) cat.onchange = function () { keep(); A.redraw(); };
      el.querySelector('#pe-save').onclick = function () { save(false); };
      var off = el.querySelector('#pe-off'); if (off) off.onclick = function () { save(true); };
      var del = el.querySelector('#pe-del'); if (del) del.onclick = function () {
        if (!window.confirm(t('delQ'))) return;
        if (A.demo) { st.list = st.list.filter(function (x) { return x.id !== st.edit.id; }); st.edit = null; A.toast(t('demo')); return A.go('products'); }
        A.rpc('mk_product_delete', { p_id: st.edit.id }).then(function () { st.edit = null; st.list = null; A.toast(t('deleted')); A.reload(); A.go('products'); }).catch(function (e) { A.toast(e.message, true); });
      };
      var ai = el.querySelector('#pe-ai'); if (ai) ai.onclick = function () {
        keep(); if (!st.edit.id) { st.err = t('needName'); return save(true); }
        ai.disabled = true; ai.textContent = '…';
        A.ai('product_description', st.edit.id).then(function (txt) { if (txt) { st.edit.description = txt; } A.redraw(); }).catch(function (e) { A.toast(e.message, true); A.redraw(); });
      };
    }
    return {
      label: function () { return t('products'); },
      pane: function () { return st.imp && IM ? IM.pane() : st.edit ? paneEdit() : paneList(); },
      bind: function (el) {
        if (st.imp && IM) return IM.bind(el, function (changed) { st.imp = false; if (changed) { st.list = null; A.reload(); } A.redraw(); });
        if (st.edit) bindEdit(el); else bindList(el);
      },
      editing: function () { return !!st.edit; },
      openNew: function () { open({ id: null, name: '', price: '', old_price: '', stock: 1, active: true, images: [], description: '', variants: [], specs: [], category_id: null }); },
    };
  };
})();
