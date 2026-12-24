// Cloudflare Worker : chaque boutique LENA à son adresse nom.lena.tn.
// nom.lena.tn/           → <ORIGIN>/b/nom
// nom.lena.tn/p/<id>     → <ORIGIN>/b/nom/p/<id>
// nom.lena.tn/b/site.js  → <ORIGIN>/b/site.js (fichiers du site, inchangés)
// Le visiteur garde l'adresse nom.lena.tn ; le site lit le nom de la boutique dans l'adresse (site.js).
//
// Installation (Cloudflare, gratuit) :
//   1. lena.tn géré par Cloudflare (serveurs de noms chez le registraire).
//   2. Enregistrement DNS :  *  (CNAME)  →  lena.tn  (ou n'importe quelle cible), proxy ORANGE activé.
//   3. Workers → Créer → coller ce fichier → variable ORIGIN = adresse de production de la nouvelle app LENA
//      (exemple : https://lena-app.web.app), puis Route : *.lena.tn/*  → ce Worker.
//   www.lena.tn, app.lena.tn et lena.tn ne passent pas par ce Worker (noms réservés ci-dessous).
const RESERVED = new Set(['www', 'app', 'site', 'admin', 'api', 'mail', 'b', 'p', 's', 'studio', 'decouvrir']);

export default {
  async fetch(request, env) {
    const origin = String(env.ORIGIN || '').replace(/\/+$/, '');
    if (!origin) return new Response('ORIGIN manquant', { status: 500 });
    const url = new URL(request.url);
    const sub = url.hostname.toLowerCase().split('.')[0];
    if (!/^[a-z0-9][a-z0-9-]{0,62}$/.test(sub) || RESERVED.has(sub)) return fetch(request);

    let path = url.pathname;
    const isAsset = path.startsWith('/b/') || /^\/(favicon\.png|icons\/|robots\.txt|manifest\.json)/.test(path);
    if (!isAsset) path = '/b/' + sub + (path === '/' ? '' : path);

    const target = new URL(origin + path + url.search);
    const res = await fetch(new Request(target, { method: request.method, headers: request.headers, body: request.body, redirect: 'manual' }));
    // Une redirection de l'hébergement vers /b/nom/... revient sur nom.lena.tn/...
    if (res.status >= 300 && res.status < 400 && res.headers.get('location')) {
      const loc = new URL(res.headers.get('location'), target);
      if (loc.origin === new URL(origin).origin) {
        const p = loc.pathname.startsWith('/b/' + sub) ? loc.pathname.slice(('/b/' + sub).length) || '/' : loc.pathname;
        const h = new Headers(res.headers); h.set('location', 'https://' + url.hostname + p + loc.search);
        return new Response(null, { status: res.status, headers: h });
      }
    }
    return res;
  },
};
