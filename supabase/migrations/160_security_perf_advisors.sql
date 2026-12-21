-- 160 · Conseiller Supabase (sécurité + performance), sans changer ce que voit chaque utilisateur.
-- 1. category-images : les images restent publiques par leur lien, mais la liste des fichiers est réservée à l'administration.
drop policy if exists "photos catégories: lecture" on storage.objects;
create policy "photos catégories: lecture" on storage.objects for select to authenticated
  using (bucket_id = 'category-images' and public.admin_can('catalog'));

-- 2. Minutes en ligne d'un livreur : plus lisibles sans compte
revoke execute on function public.driver_online_minutes(uuid, date) from anon, public;
grant execute on function public.driver_online_minutes(uuid, date) to authenticated;

-- 3. Règles RLS : auth.uid() calculé une seule fois par requête (même résultat, plus rapide)
do $$
declare p record; q text; w text; s text;
begin
  for p in select * from pg_policies where (schemaname, tablename, policyname) in (
      ('realtime', 'messages', 'houmti delivery live send'), ('public', 'commerce_counter_sales', 'counter_sales_read'),
      ('public', 'lena_messages', 'lena_messages_own'), ('public', 'delivery_offers', 'offres : lecture'),
      ('public', 'lena_calls', 'appels : lecture'), ('public', 'lena_call_signals', 'signaux : lecture'),
      ('public', 'lena_call_signals', 'signaux : envoi'), ('public', 'driver_online_sessions', 'sessions : lecture')) loop
    q := replace(p.qual, 'auth.uid()', '(select auth.uid())');
    w := replace(p.with_check, 'auth.uid()', '(select auth.uid())');
    s := format('alter policy %I on %I.%I', p.policyname, p.schemaname, p.tablename);
    if q is not null then s := s || ' using (' || q || ')'; end if;
    if w is not null then s := s || ' with check (' || w || ')'; end if;
    execute s;
  end loop;
end $$;
