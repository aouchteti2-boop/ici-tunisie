// Curseur visible dans les enregistrements (Playwright n'affiche pas la souris)
(function () {
  function init() {
    if (document.getElementById('__cur') || !document.body) return;
    var c = document.createElement('div'); c.id = '__cur';
    c.style.cssText = 'position:fixed;z-index:2147483647;left:-50px;top:-50px;width:26px;height:26px;pointer-events:none;transition:transform .08s;' +
      'background:url("data:image/svg+xml;utf8,<svg xmlns=%22http://www.w3.org/2000/svg%22 viewBox=%220 0 24 24%22><path d=%22M3 2l7 19 2.6-7.6L20 11z%22 fill=%22%23111%22 stroke=%22white%22 stroke-width=%221.6%22 stroke-linejoin=%22round%22/></svg>") no-repeat;background-size:contain;filter:drop-shadow(0 2px 3px #0006)';
    document.body.appendChild(c);
    document.addEventListener('mousemove', function (e) { c.style.left = e.clientX - 3 + 'px'; c.style.top = e.clientY - 2 + 'px'; c.style.display = 'block'; }, true);
    document.addEventListener('dragover', function (e) { c.style.left = e.clientX - 3 + 'px'; c.style.top = e.clientY - 2 + 'px'; c.style.display = 'block'; }, true);
    document.documentElement.addEventListener('mouseleave', function () { c.style.display = 'none'; });
    document.addEventListener('mousedown', function (e) {
      var r = document.createElement('div');
      r.style.cssText = 'position:fixed;z-index:2147483646;pointer-events:none;left:' + (e.clientX - 22) + 'px;top:' + (e.clientY - 22) + 'px;width:44px;height:44px;border-radius:50%;' +
        'background:#F26B2155;border:3px solid #F26B21;transform:scale(.4);opacity:1;transition:transform .45s ease-out,opacity .6s ease-out';
      document.body.appendChild(r);
      requestAnimationFrame(function () { r.style.transform = 'scale(1.5)'; r.style.opacity = '0'; });
      setTimeout(function () { r.remove(); }, 700);
      c.style.transform = 'scale(.85)';
    }, true);
    document.addEventListener('mouseup', function () { c.style.transform = ''; }, true);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
