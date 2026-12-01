-- 063 : comme Facebook, l'actualité se renouvelle et l'ancien contenu ne reste pas pour toujours.
-- Chaque nuit (houmti-cleanup, 02:45) :
--   • publications Houmti Live de plus de 30 jours (avec leurs commentaires et j'aime) ;
--   • ventes flash terminées depuis plus de 3 jours ;
--   • promos terminées depuis plus de 7 jours ;
--   • questions « Qui a ce produit ? » expirées depuis plus de 7 jours (avec les réponses) ;
--   • favoris qui pointent vers quelque chose qui n'existe plus ;
--   • jours d'activité de plus de 400 jours ;
--   • photos que plus rien n'utilise (plus vieilles que 2 jours) et la sauvegarde du nettoyage du 1er décembre
--     (après 30 jours) : effacées du Storage par la fonction storage-cleanup.
-- Les commandes, réservations, factures, paiements, avis et messages ne sont JAMAIS effacés (historique / comptabilité).

-- Photos du Storage que plus aucune colonne « …path » de la base n'utilise
create or replace function public.storage_orphans(p_limit integer default 300)
returns table (bucket text, name text)
language plpgsql stable security definer set search_path = public as $$
declare
  refs_sql text;
begin
  select string_agg(format('select %I::text as p from public.%I where %I is not null', c.column_name, c.table_name, c.column_name), ' union all ')
    into refs_sql
    from information_schema.columns c
    join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name and t.table_type = 'BASE TABLE'
   where c.table_schema = 'public' and c.data_type = 'text' and c.column_name ~ 'path$';
  return query execute format($q$
    with refs as (%s)
    select o.bucket_id::text, o.name::text
      from storage.objects o
     where o.bucket_id in ('pro-portfolio', 'pro-documents', 'request-files', 'chat-files', 'category-images')
       and o.created_at < now() - interval '2 days'
       and not exists (select 1 from refs r where r.p = o.name or r.p like '%%' || o.name)
    union all
    select o.bucket_id::text, o.name::text
      from storage.objects o
     where o.bucket_id = 'orphans-backup-20261201' and o.created_at < now() - interval '30 days'
     limit %s
  $q$, refs_sql, greatest(1, least(p_limit, 1000)));
end $$;
revoke execute on function public.storage_orphans(integer) from public, anon, authenticated;

create or replace function public.houmti_cleanup() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  n_posts integer; n_flash integer; n_promos integer; n_asks integer; n_saves integer; n_days integer;
  files jsonb; c push_config%rowtype;
begin
  with d as (delete from community_posts where created_at < now() - interval '30 days' returning 1) select count(*) into n_posts from d;
  with d as (delete from flash_offers where ends_at < now() - interval '3 days' returning 1) select count(*) into n_flash from d;
  with d as (delete from promotions where ends_at < public.tn_today() - 7 returning 1) select count(*) into n_promos from d;
  with d as (delete from product_asks where expires_at < now() - interval '7 days' returning 1) select count(*) into n_asks from d;
  with d as (
    delete from client_saves s
     where (s.kind = 'promotion' and not exists (select 1 from promotions x where x.id = s.ref_id))
        or (s.kind = 'flash' and not exists (select 1 from flash_offers x where x.id = s.ref_id))
        or (s.kind = 'product' and not exists (select 1 from commerce_products x where x.id = s.ref_id))
        or (s.kind = 'post' and not exists (select 1 from community_posts x where x.id = s.ref_id))
    returning 1) select count(*) into n_saves from d;
  with d as (delete from user_activity_days where day < current_date - 400 returning 1) select count(*) into n_days from d;

  -- Photos plus utilisées : effacées du Storage par la fonction storage-cleanup (même secret que les notifications)
  select coalesce(jsonb_agg(jsonb_build_object('bucket', o.bucket, 'name', o.name)), '[]'::jsonb) into files
    from public.storage_orphans(300) o;
  if jsonb_array_length(files) > 0 then
    select * into c from push_config where id = 1;
    if c.function_url is not null and c.secret is not null then
      perform net.http_post(
        url := regexp_replace(c.function_url, '/push/?$', '/storage-cleanup'),
        headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', c.secret),
        body := jsonb_build_object('items', files),
        timeout_milliseconds := 60000);
    end if;
  end if;

  return jsonb_build_object('posts', n_posts, 'flash', n_flash, 'promos', n_promos, 'asks', n_asks,
                            'saves', n_saves, 'activity_days', n_days, 'files', jsonb_array_length(files));
end $$;
revoke execute on function public.houmti_cleanup() from public, anon, authenticated;

do $$ begin
  perform cron.unschedule('houmti-cleanup');
exception when others then null; end $$;
do $$ begin
  perform cron.schedule('houmti-cleanup', '45 2 * * *', 'select public.houmti_cleanup()');
exception when others then raise notice 'pg_cron indisponible'; end $$;
