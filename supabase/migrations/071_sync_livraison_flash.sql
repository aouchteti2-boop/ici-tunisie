-- 071 : corrections trouvées par le test de bout en bout (e2e_complet.sql)
-- 1) Livreur Houmti : la commande de la boutique suit la course
--    (colis récupéré → commande « récupérée », livré → commande « terminée » + points fidélité).
--    Avant : la commande restait « acceptée » et le commerçant ne pouvait plus la clôturer.
-- 2) Offre flash : les pièces d'une commande annulée ou refusée reviennent dans l'offre.

-- ───── 1. Synchronisation commande ↔ course ─────
create or replace function public.delivery_sync_order(p_job uuid, p_status text)
returns void language plpgsql security definer set search_path = public as $$
declare j delivery_jobs; o commerce_orders; me text := current_setting('request.jwt.claim.sub', true);
        claims text := current_setting('request.jwt.claims', true);
begin
  select * into j from delivery_jobs where id = p_job;
  if j.commerce_order_id is null then return; end if;
  select * into o from commerce_orders where id = j.commerce_order_id;
  if o.id is null or o.fulfillment <> 'delivery' or o.status in ('completed', 'cancelled', 'rejected') then return; end if;
  begin
    -- on agit au nom de la boutique (mêmes règles, mêmes notifications que si le commerçant cliquait)
    perform set_config('request.jwt.claim.sub', o.commerce_id::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', o.commerce_id, 'role', 'authenticated')::text, true);
    if o.status in ('accepted', 'preparing') then
      perform public.commerce_order_action(o.id, 'ready', null, null, null);
      o.status := 'ready';
    end if;
    if p_status = 'picked_up' and o.status = 'ready' then
      update commerce_orders set driver_name = coalesce(driver_name, 'Livreur Houmti') where id = o.id;
      perform public.commerce_order_action(o.id, 'picked_up', null, null, null);
    elsif p_status = 'delivered' and o.status in ('ready', 'picked_up', 'on_the_way') then
      perform public.commerce_order_action(o.id, 'complete', null, null, null);
    end if;
  exception when others then
    raise warning 'delivery_sync_order %: %', p_job, sqlerrm;   -- la course du livreur ne doit jamais échouer pour ça
  end;
  perform set_config('request.jwt.claim.sub', coalesce(me, ''), true);
  perform set_config('request.jwt.claims', coalesce(claims, ''), true);
end $$;
revoke all on function public.delivery_sync_order(uuid, text) from public, anon, authenticated;

create or replace function public.delivery_advance(p_job uuid, p_status text, p_code text default null, p_proof text default null)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs; pct numeric;
begin
  select * into j from delivery_jobs where id = p_job for update;
  if j.id is null or j.driver_id is distinct from me then raise exception 'Course introuvable.'; end if;
  if p_proof is not null and split_part(p_proof, '/', 1) <> p_job::text then raise exception 'Photo invalide.'; end if;
  if p_status = 'picked_up' and j.status = 'accepted' then
    update delivery_jobs set status = 'picked_up', picked_at = now() where id = p_job;
  elsif p_status = 'delivered' and j.status in ('accepted', 'picked_up') then
    if p_proof is null and j.delivery_code is not null then
      if j.code_attempts >= 5 then
        return 'locked';           -- trop d'essais : photo de remise obligatoire
      end if;
      if btrim(coalesce(p_code, '')) <> j.delivery_code then
        update delivery_jobs set code_attempts = code_attempts + 1 where id = p_job;
        return case when j.code_attempts + 1 >= 5 then 'locked' else 'bad_code' end;
      end if;
    end if;
    pct := coalesce((public.delivery_pricing()->>'commission_pct')::numeric, 0);
    update delivery_jobs set status = 'delivered', delivered_at = now(), picked_at = coalesce(picked_at, now()),
                             proof_path = coalesce(p_proof, proof_path),
                             commission = case when pct > 0 and price_offer is not null then round(price_offer * pct / 100, 3) end
     where id = p_job;
    update driver_profiles set done_count = done_count + 1 where user_id = me;
  else
    raise exception 'Changement impossible.';
  end if;
  perform public.notify(j.requester_id, 'delivery_status',
                        jsonb_build_object('job_id', p_job, 'status', p_status, 'with_photo', p_proof is not null));
  if j.commerce_order_id is not null then
    perform public.notify(o.client_id, 'delivery_status', jsonb_build_object('job_id', p_job, 'status', p_status))
      from commerce_orders o where o.id = j.commerce_order_id and o.client_id is not null;
    perform public.delivery_sync_order(p_job, p_status);
  end if;
  return p_status;
end $$;

-- ───── 2. Offre flash : rendre les pièces quand la commande est annulée / refusée ─────
create or replace function public.trg_flash_release()
returns trigger language plpgsql security definer set search_path = public as $$
declare it record;
begin
  if new.status in ('cancelled', 'rejected') and old.status not in ('cancelled', 'rejected') then
    for it in
      select (x->>'product_id')::uuid pid, (x->>'unit_price')::numeric price, (x->>'quantity')::int q
        from jsonb_array_elements(new.items) x
       where nullif(x->>'variant_id', '') is null
    loop
      update flash_offers f set sold = greatest(f.sold - it.q, 0)
       where f.id = (select f2.id from flash_offers f2
                      where f2.product_id = it.pid and f2.flash_price = it.price and f2.sold > 0
                      order by f2.created_at desc limit 1);
    end loop;
  end if;
  return new;
end $$;
revoke all on function public.trg_flash_release() from public, anon, authenticated;
drop trigger if exists commerce_orders_flash_release on public.commerce_orders;
create trigger commerce_orders_flash_release after update of status on public.commerce_orders
  for each row execute function public.trg_flash_release();
