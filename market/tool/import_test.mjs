// Test de l'import d'un ancien site (mk-import-site) avec le compte commerçant de test.
// 1) lit quelques sites publics (rien n'est enregistré) ; 2) importe 1 produit puis le supprime aussitôt.
// La connexion est prouvée par le jeton signé de GitHub (mk-test-session). Usage : node import_test.mjs
const sb = process.env.SUPABASE_URL, key = process.env.SUPABASE_ANON_KEY;
const u = process.env.ACTIONS_ID_TOKEN_REQUEST_URL, t = process.env.ACTIONS_ID_TOKEN_REQUEST_TOKEN;
const o = await (await fetch(`${u}&audience=lena-market-test`, { headers: { Authorization: `Bearer ${t}` } })).json();
const s = await (await fetch(`${sb}/functions/v1/mk-test-session`, {
  method: 'POST', headers: { 'Content-Type': 'application/json', apikey: key, 'x-github-oidc': o.value }, body: JSON.stringify({ role: 'merchant' }),
})).json();
if (!s.session) { console.log('IMPORT-TEST session impossible:', s.error); process.exit(0); }
const H = { 'Content-Type': 'application/json', apikey: key, Authorization: `Bearer ${s.session.access_token}` };
const call = async (body) => { const r = await fetch(`${sb}/functions/v1/mk-import-site`, { method: 'POST', headers: H, body: JSON.stringify(body) }); return [r.status, await r.json().catch(() => ({}))]; };

// Refus attendus : adresses internes
for (const bad of ['http://localhost/', 'http://169.254.169.254/latest/', 'http://10.0.0.1/', 'file:///etc/passwd']) {
  const [st, j] = await call({ action: 'scan', url: bad });
  console.log(`IMPORT-TEST refus ${bad}: http=${st} items=${(j.items || []).length} error=${j.error ?? ''}`);
}
let pick = null;
for (const site of (process.env.SITES || 'https://www.allbirds.com,https://www.gymshark.com,https://woocommerce.com,https://www.mytek.tn').split(',')) {
  const t0 = Date.now();
  const [st, j] = await call({ action: 'scan', url: site });
  const it = (j.items || [])[0];
  console.log(`IMPORT-TEST scan ${site}: http=${st} source=${j.source ?? '?'} items=${(j.items || []).length} ${Date.now() - t0}ms error=${j.error ?? ''}`);
  if (it) console.log(`IMPORT-TEST   ex: "${it.name.slice(0, 60)}" prix=${it.price} ancien=${it.old_price} photos=${it.images.length} options=${it.variants.length}`);
  const d = j.design;
  if (d) console.log(`IMPORT-TEST   design: titre="${d.title}" couleur=${d.color} accent=${d.accent} sombre=${d.dark} police=${d.hfont}/${d.font} arrondi=${d.radius} modele=${d.template} logo=${d.logo ? 'oui' : 'non'} banniere=${d.cover ? 'oui' : 'non'} polices_vues=${(d.fonts_seen || []).join('|')}`);
  if (!pick && it && it.price) pick = it;
}
if (pick) {
  const [st, j] = await call({ action: 'import', items: [pick] });
  const d = (j.done || [])[0] || {};
  console.log(`IMPORT-TEST import: http=${st} id=${d.id ?? '-'} error=${d.error ?? j.error ?? ''}`);
  if (d.id) {
    const l = await (await fetch(`${sb}/rest/v1/rpc/mk_merchant_products`, { method: 'POST', headers: H, body: '{}' })).json();
    const p = (l || []).find((x) => x.id === d.id);
    console.log(`IMPORT-TEST produit: actif=${p?.active} photos=${(p?.images || []).length} prix=${p?.price}`);
    const r = await fetch(`${sb}/rest/v1/rpc/mk_product_delete`, { method: 'POST', headers: H, body: JSON.stringify({ p_id: d.id }) });
    console.log(`IMPORT-TEST supprimé: http=${r.status}`);
  }
}
