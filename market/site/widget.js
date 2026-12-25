/* LENA – panier flottant pour le site web du commerçant.
   À coller une seule fois sur son site (WordPress, Wix, Shopify, site maison…) :
     <script src="https://lena.tn/b/widget.js" data-shop="ma-boutique" async></script>
   Boutons « Ajouter au panier » (facultatif), sur n'importe quel élément :
     <button data-lena-add="ID_DU_PRODUIT">Ajouter au panier</button>
   Toute commande est passée et enregistrée dans LENA (protection d'achat, suivi, livraison). */
(function () {
  if (window.__lenaWidget) return; window.__lenaWidget = true;
  var me = document.currentScript || document.querySelector('script[src*="widget.js"][data-shop]');
  if (!me) return;
  var slug = (me.getAttribute('data-shop') || '').trim().toLowerCase();
  if (!/^[a-z0-9][a-z0-9-]{0,62}$/.test(slug)) { console.warn('LENA : data-shop manquant ou invalide'); return; }
  var ORIGIN = new URL(me.src, location.href).origin;
  var color = me.getAttribute('data-color') || '#0B1F3A';
  var side = me.getAttribute('data-position') === 'left' ? 'left' : 'right';
  var ar = (me.getAttribute('data-lang') || document.documentElement.lang || '').slice(0, 2) === 'ar';
  var L = ar ? { cart: 'السلة', close: 'سكّر', by: 'الطلب يتعدّى بـ LENA' } : { cart: 'Panier', close: 'Fermer', by: 'Commande sécurisée par LENA' };

  var css = '.lena-w-fab{position:fixed;' + side + ':18px;bottom:18px;z-index:2147483000;display:flex;align-items:center;gap:8px;border:0;border-radius:999px;padding:13px 18px;background:' + color + ';color:#fff;font:700 15px/1 system-ui,-apple-system,Segoe UI,Roboto,sans-serif;box-shadow:0 10px 30px rgba(11,31,58,.35);cursor:pointer;transition:transform .2s}' +
    '.lena-w-fab:hover{transform:translateY(-2px)}.lena-w-fab svg{width:21px;height:21px}.lena-w-fab b{min-width:22px;height:22px;border-radius:11px;background:#F2551D;display:grid;place-items:center;font-size:12px;padding:0 6px}' +
    '.lena-w-fab.bump{animation:lenaBump .5s}@keyframes lenaBump{30%{transform:scale(1.15)}60%{transform:scale(.95)}}' +
    '.lena-w-back{position:fixed;inset:0;z-index:2147483001;background:rgba(11,31,58,.45);opacity:0;pointer-events:none;transition:opacity .25s}' +
    '.lena-w-panel{position:fixed;top:0;bottom:0;' + side + ':0;width:min(440px,100vw);z-index:2147483002;background:#fff;box-shadow:0 0 40px rgba(0,0,0,.25);transform:translateX(' + (side === 'right' ? '' : '-') + '105%);transition:transform .3s cubic-bezier(.2,.9,.3,1);display:flex;flex-direction:column}' +
    '.lena-w-open .lena-w-back{opacity:1;pointer-events:auto}.lena-w-open .lena-w-panel{transform:none}' +
    '.lena-w-bar{display:flex;align-items:center;justify-content:space-between;padding:10px 14px;background:' + color + ';color:#fff;font:700 13px system-ui,sans-serif}' +
    '.lena-w-bar button{border:0;background:rgba(255,255,255,.16);color:#fff;width:34px;height:34px;border-radius:50%;font-size:18px;cursor:pointer}' +
    '.lena-w-panel iframe{flex:1;border:0;width:100%}' +
    '@media (prefers-reduced-motion:reduce){.lena-w-panel,.lena-w-back,.lena-w-fab{transition:none}.lena-w-fab.bump{animation:none}}';
  var st = document.createElement('style'); st.textContent = css; document.head.appendChild(st);

  var bag = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 7h12l-1 13H7L6 7z"/><path d="M9 7a3 3 0 0 1 6 0"/></svg>';
  var fab = document.createElement('button'); fab.type = 'button'; fab.className = 'lena-w-fab';
  fab.innerHTML = bag + '<span>' + L.cart + '</span><b>0</b>'; fab.setAttribute('aria-label', L.cart);
  var wrap = document.createElement('div');
  wrap.innerHTML = '<div class="lena-w-back"></div><div class="lena-w-panel" role="dialog" aria-modal="true" aria-label="' + L.cart + '"><div class="lena-w-bar"><span>🔒 ' + L.by + '</span><button type="button" aria-label="' + L.close + '">×</button></div></div>';
  document.body.appendChild(fab); document.body.appendChild(wrap);
  var panel = wrap.querySelector('.lena-w-panel'), frame = null, ready = false, queue = [];

  function load() {
    if (frame) return;
    frame = document.createElement('iframe');
    frame.title = 'LENA';
    frame.allow = 'clipboard-write';
    frame.src = ORIGIN + '/b/' + encodeURIComponent(slug) + '?w=1' + (ar ? '&lang=ar' : '') + (me.hasAttribute('data-demo') ? '&demo&nobadge' : '');
    panel.appendChild(frame);
  }
  function send(m) { if (ready && frame) frame.contentWindow.postMessage(m, ORIGIN); else queue.push(m); }
  function open() { load(); document.documentElement.classList.add('lena-w-open'); }
  function close() { document.documentElement.classList.remove('lena-w-open'); fab.focus(); }
  fab.onclick = function () { open(); send({ type: 'lena-w-cart' }); };
  wrap.querySelector('.lena-w-back').onclick = close;
  wrap.querySelector('.lena-w-bar button').onclick = close;
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') close(); });
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-lena-add]'); if (!b) return;
    e.preventDefault(); open(); send({ type: 'lena-w-add', id: b.getAttribute('data-lena-add') });
  });
  window.addEventListener('message', function (e) {
    if (e.origin !== ORIGIN || !frame || e.source !== frame.contentWindow) return;
    var m = e.data || {};
    if (m.type === 'lena-w-ready') { ready = true; queue.splice(0).forEach(send); }
    else if (m.type === 'lena-w-count') { fab.querySelector('b').textContent = m.n; fab.classList.remove('bump'); void fab.offsetWidth; fab.classList.add('bump'); }
  });
  // Le panier est préchargé discrètement pour afficher le nombre d'articles
  if ('requestIdleCallback' in window) requestIdleCallback(load); else setTimeout(load, 1500);
})();
