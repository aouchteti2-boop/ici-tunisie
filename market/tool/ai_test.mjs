// Test de LENA IA (Gemini) avec le compte commerçant de test : une seule demande, affiche la source du texte.
// La connexion est prouvée par le jeton signé de GitHub (mk-test-session), sans mot de passe. Usage : node ai_test.mjs
const sb = process.env.SUPABASE_URL, key = process.env.SUPABASE_ANON_KEY;
const u = process.env.ACTIONS_ID_TOKEN_REQUEST_URL, t = process.env.ACTIONS_ID_TOKEN_REQUEST_TOKEN;
const o = await (await fetch(`${u}&audience=lena-market-test`, { headers: { Authorization: `Bearer ${t}` } })).json();
const s = await (await fetch(`${sb}/functions/v1/mk-test-session`, {
  method: 'POST', headers: { 'Content-Type': 'application/json', apikey: key, 'x-github-oidc': o.value }, body: JSON.stringify({ role: 'merchant' }),
})).json();
if (!s.session) { console.log('IA-TEST session impossible:', s.error); process.exit(0); }
const tk = s.session.access_token;
for (const task of ['site_texts']) {
  const r = await fetch(`${sb}/functions/v1/mk-ai`, {
    method: 'POST', headers: { 'Content-Type': 'application/json', apikey: key, Authorization: `Bearer ${tk}` }, body: JSON.stringify({ task, lang: 'fr' }),
  });
  const j = await r.json().catch(() => ({}));
  const sg = j.suggestion || {};
  console.log(`IA-TEST ${task}: http=${r.status} source=${sg.source ?? '?'} left=${j.left ?? '?'} error=${j.error ?? ''}`);
  if (sg.payload) console.log(`IA-TEST titre="${String(sg.payload.title || '').slice(0, 80)}"`);
  // La proposition de test est refusée tout de suite : rien ne change sur le site de test
  if (sg.id) await fetch(`${sb}/rest/v1/rpc/mk_ai_decide`, { method: 'POST', headers: { 'Content-Type': 'application/json', apikey: key, Authorization: `Bearer ${tk}` }, body: JSON.stringify({ p_id: sg.id, p_accept: false }) });
}
