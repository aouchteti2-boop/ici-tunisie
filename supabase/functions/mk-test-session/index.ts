// Sessions des comptes de test pour les captures automatiques de l'aperçu.
// Aucune clé partagée : seul le workflow « LENA nouvelle app (aperçu) » de ce dépôt peut l'appeler,
// prouvé par le jeton signé de GitHub (OIDC). Connexion par lien à usage unique (aucun mot de passe touché) :
// seule la session (valable 1 h) est rendue.
import { createClient } from 'npm:@supabase/supabase-js@2';
import { createRemoteJWKSet, jwtVerify } from 'npm:jose@5';

const JWKS = createRemoteJWKSet(new URL('https://token.actions.githubusercontent.com/.well-known/jwks'));
const ROLES = ['client', 'merchant', 'company', 'driver'] as const;
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
  try {
    const gh = (req.headers.get('x-github-oidc') ?? '').trim();
    const { payload } = await jwtVerify(gh, JWKS, { issuer: 'https://token.actions.githubusercontent.com', audience: 'lena-market-test' });
    const ok = payload.repository === 'aouchteti2-boop/ici-tunisie'
      && String(payload.workflow_ref ?? '').startsWith('aouchteti2-boop/ici-tunisie/.github/workflows/market-preview.yml@')
      && ['refs/heads/feature/guest-social-orders', 'refs/heads/main'].includes(String(payload.ref))
      && ['push', 'workflow_dispatch'].includes(String(payload.event_name));
    if (!ok) return json({ error: 'refusé' }, 403);

    const { role } = await req.json().catch(() => ({}));
    if (!ROLES.includes(role)) return json({ error: 'rôle inconnu' }, 400);
    const url = Deno.env.get('SUPABASE_URL')!;
    const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });

    // Lien de connexion à usage unique : le mot de passe choisi par l'admin n'est jamais touché
    const ensure = async (r: string) => {
      const email = `test.${r}@lena.tn`;
      let { data: id } = await admin.rpc('mk_test_user_id', { p_email: email });
      if (!id) {
        const { data, error } = await admin.auth.admin.createUser({ email, password: crypto.randomUUID() + crypto.randomUUID(), email_confirm: true, user_metadata: { full_name: `Test ${r} (aperçu)`, lena_test: true } });
        if (error) throw error;
        id = data.user!.id;
      }
      const { error: e2 } = await admin.rpc('mk_test_setup', { p_user: id, p_role: r });
      if (e2) throw e2;
      return email;
    };
    if (role === 'driver') await ensure('company');
    const email = await ensure(role);
    const { data: link, error: e3 } = await admin.auth.admin.generateLink({ type: 'magiclink', email });
    if (e3) throw e3;
    const anon = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, { auth: { persistSession: false } });
    const { data, error } = await anon.auth.verifyOtp({ token_hash: link.properties.hashed_token, type: 'magiclink' });
    if (error || !data.session) throw error ?? new Error('session');
    return json({ session: data.session });
  } catch (e) {
    return json({ error: String((e as Error)?.message ?? e).slice(0, 200) }, 500);
  }
});
