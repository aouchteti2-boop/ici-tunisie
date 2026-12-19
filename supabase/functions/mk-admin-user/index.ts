// LENA : l'administration crée le compte du responsable d'une société de livraison.
// Réservé aux administrateurs (vérifié côté serveur). Le mot de passe est choisi par l'admin dans l'app
// et n'est jamais enregistré ailleurs que dans Supabase Auth.
import { createClient } from 'npm:@supabase/supabase-js@2';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    const url = Deno.env.get('SUPABASE_URL')!;
    const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
    const jwt = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
    const { data: who } = await admin.auth.getUser(jwt);
    const uid = who?.user?.id;
    if (!uid) return json({ error: 'Connectez-vous.' }, 401);
    const { data: prof } = await admin.from('profiles').select('role, is_active').eq('id', uid).maybeSingle();
    if (!prof || !prof.is_active || !['admin_main', 'admin_ops'].includes(String(prof.role))) return json({ error: 'Réservé à l\'administration.' }, 403);

    const b = await req.json().catch(() => ({}));
    // Comptes démo de l'aperçu : l'admin choisit lui-même le mot de passe
    if (b.action === 'demo_password') {
      const role = String(b.role ?? '');
      const pw = String(b.password ?? '');
      if (!['client', 'merchant', 'company', 'driver'].includes(role)) return json({ error: 'Rôle inconnu.' }, 400);
      if (pw.length < 8) return json({ error: 'Mot de passe : 8 caractères minimum.' }, 400);
      const ensure = async (r: string, password: string) => {
        const email = `test.${r}@lena.tn`;
        let { data: id } = await admin.rpc('mk_test_user_id', { p_email: email });
        if (!id) {
          const { data, error } = await admin.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: { full_name: `Test ${r} (aperçu)`, lena_test: true } });
          if (error) throw error;
          id = data.user!.id;
        } else {
          const { error } = await admin.auth.admin.updateUserById(id, { password });
          if (error) throw error;
        }
        const { error: e2 } = await admin.rpc('mk_test_setup', { p_user: id, p_role: r });
        if (e2) throw e2;
        return email;
      };
      if (role === 'driver' && !(await admin.rpc('mk_test_user_id', { p_email: 'test.company@lena.tn' })).data) {
        await ensure('company', crypto.randomUUID() + crypto.randomUUID());
      }
      return json({ email: await ensure(role, pw) });
    }
    const email = String(b.email ?? '').trim().toLowerCase();
    const password = String(b.password ?? '');
    const name = String(b.name ?? '').trim().slice(0, 80);
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return json({ error: 'E-mail invalide.' }, 400);
    if (password.length < 8) return json({ error: 'Mot de passe : 8 caractères minimum.' }, 400);

    const { data, error } = await admin.auth.admin.createUser({
      email, password, email_confirm: true, user_metadata: { full_name: name, created_by: 'lena_admin' },
    });
    if (error) {
      const msg = /already|registered|exists/i.test(error.message) ? 'Un compte existe déjà avec cet e-mail : laissez « Créer le compte » décoché.' : error.message;
      return json({ error: msg }, 400);
    }
    return json({ id: data.user?.id, email });
  } catch (e) {
    return json({ error: String((e as Error)?.message ?? e) }, 500);
  }
});
