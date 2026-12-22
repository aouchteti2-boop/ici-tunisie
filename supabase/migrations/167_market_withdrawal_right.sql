-- LENA (nouvelle app) : droit de rétractation (loi 2000-83) avec les exceptions permises.
-- 10 jours ouvrables après la livraison, sans motif ; frais de livraison non remboursés ; catégories exclues (hygiène, denrées).

alter table mk.categories add column if not exists no_withdrawal boolean not null default false;
update mk.categories set no_withdrawal = true where slug in ('beauty', 'food') and not no_withdrawal;
alter table mk.orders add column if not exists return_kind text;
insert into mk.settings (key, value) values ('withdrawal', '{"working_days": 10}') on conflict (key) do nothing;

-- Ajoute n jours ouvrables (lundi → vendredi)
create or replace function mk.working_days_add(p_from timestamptz, p_days int) returns timestamptz
language plpgsql stable as $$
declare d timestamptz := p_from; n int := 0;
begin
  if p_from is null then return null; end if;
  while n < p_days loop
    d := d + interval '1 day';
    if extract(isodow from d at time zone 'Africa/Tunis') < 6 then n := n + 1; end if;
  end loop;
  return d;
end $$;

-- Commande rétractable ? (aucun article d'une catégorie exclue)
create or replace function mk.order_withdrawable(o mk.orders) returns boolean
language sql stable security definer set search_path = mk, public as $$
  select not exists (
    select 1 from jsonb_array_elements(coalesce(o.items, '[]')) it
      join mk.products p on p.id::text = it->>'product_id'
      join mk.categories c on c.id = p.category_id
     where c.no_withdrawal)
$$;

create or replace function mk.withdraw_until(o mk.orders) returns timestamptz
language sql stable security definer set search_path = mk, public as $$
  select mk.working_days_add((select max(created_at) from mk.order_events where order_id = o.id and status = 'delivered'),
                             coalesce(((select value from mk.settings where key = 'withdrawal')->>'working_days')::int, 10))
$$;

drop function if exists public.mk_return_request(uuid, text, text);
create or replace function public.mk_return_request(p_id uuid, p_reason text, p_proof text default null, p_kind text default null) returns void
language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; delivered_at timestamptz; k text := case when p_kind = 'withdrawal' then 'withdrawal' else 'defect' end; why text;
begin
  select * into o from mk.orders where id = p_id and client_id = auth.uid() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status <> 'delivered' then raise exception 'Le retour se demande après la livraison.'; end if;
  select max(created_at) into delivered_at from mk.order_events where order_id = p_id and status = 'delivered';
  if k = 'withdrawal' then
    if not mk.order_withdrawable(o) then
      raise exception 'Cette commande contient un produit sans droit de rétractation (hygiène, beauté, alimentation). Si le produit a un problème, choisissez « Le produit a un problème ».';
    end if;
    if now() > mk.withdraw_until(o) then
      raise exception 'Délai de rétractation dépassé (10 jours ouvrables). Vous pouvez ouvrir un litige si le produit a un problème.';
    end if;
    why := coalesce(nullif(btrim(coalesce(p_reason, '')), ''), 'Rétractation (sans motif)');
  else
    if delivered_at < now() - make_interval(days => mk.setting_num('protection', 'return_days', 3)::int) then
      raise exception 'Délai de retour dépassé (% jours). Vous pouvez ouvrir un litige.', mk.setting_num('protection', 'return_days', 3);
    end if;
    if char_length(btrim(coalesce(p_reason, ''))) < 5 then raise exception 'Expliquez la raison du retour.'; end if;
    why := btrim(p_reason);
  end if;
  if p_proof is not null and p_proof not like auth.uid()::text || '/%' then raise exception 'Photo invalide.'; end if;
  update mk.orders set status = 'return_requested', return_kind = k, reason = left(why, 300), proof_path = coalesce(p_proof, proof_path), updated_at = now() where id = p_id;
  perform mk.event(p_id, 'return_requested', 'client', case when k = 'withdrawal' then 'Rétractation : ' else '' end || why);
  perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'order_status',
    jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'return_requested', 'reason', why));
end $$;
revoke all on function public.mk_return_request(uuid, text, text, text) from public, anon;
grant execute on function public.mk_return_request(uuid, text, text, text) to authenticated;

-- Le commerçant ne peut refuser une rétractation que pour une raison sérieuse (produit utilisé, abîmé, incomplet)
do $$
declare d text := pg_get_functiondef('public.mk_merchant_return_decide(uuid,boolean,text)'::regprocedure);
  marker text := E'  if p_accept then\n';
  add text := $a$  if not p_accept and o.return_kind = 'withdrawal' and char_length(btrim(coalesce(p_note, ''))) < 15 then
    raise exception 'Une rétractation ne se refuse que si le produit est utilisé, abîmé ou incomplet : expliquez précisément (au moins 15 caractères).';
  end if;
$a$;
begin
  if position('return_kind' in d) > 0 then return; end if;
  if position(marker in d) = 0 then raise exception 'repère introuvable'; end if;
  execute regexp_replace(d, E'\n  if p_accept then\n', E'\n' || add || E'  if p_accept then\n');
end $$;

-- Montant à rembourser : rétractation = prix payé moins la livraison
create or replace function mk.trg_order_refund() returns trigger language plpgsql set search_path = mk, public as $$
begin
  if new.status = 'returned' and old.status in ('return_requested', 'returning') and new.cod_collected_at is not null
     and new.refund_due is null and coalesce(new.cod_collected, new.total, 0) > 0 then
    new.refund_amount := greatest(coalesce(new.cod_collected, new.total)
                         - case when new.return_kind = 'withdrawal' then coalesce(new.delivery_fee, 0) else 0 end, 0);
    new.refund_due := now() + make_interval(days => coalesce(((select value from mk.settings where key = 'refunds')->>'days')::int, 10));
  end if;
  return new;
end $$;

-- Écran de la commande : le client voit s'il peut se rétracter et jusqu'à quand
do $$
declare d text := pg_get_functiondef('public.mk_order_extras(uuid)'::regprocedure);
  old_txt text := $o$    'return_days', mk.setting_num('protection', 'return_days', 3),$o$;
  new_txt text := $n$    'return_days', mk.setting_num('protection', 'return_days', 3),
    'can_withdraw', role = 'client' and o.status = 'delivered' and mk.order_withdrawable(o) and now() <= mk.withdraw_until(o),
    'withdraw_until', case when o.status = 'delivered' then mk.withdraw_until(o) end,$n$;
begin
  if position('can_withdraw' in d) > 0 then return; end if;
  if position(old_txt in d) = 0 then raise exception 'repère introuvable dans mk_order_extras'; end if;
  execute replace(d, old_txt, new_txt);
end $$;

-- CGU : l'article sur la rétractation revient, avec les exceptions
do $$
declare c text := (select value->>'cgu' from mk.settings where key = 'legal_pages');
  art text := E'5. Droit de rétractation\nLe client peut renoncer à l''achat sans donner de motif dans un délai de 10 jours ouvrables à compter de la livraison, depuis la page de la commande. Le produit doit être rendu complet, non utilisé et dans son emballage d''origine. Les frais de livraison et de retour restent à la charge du client. Le commerçant rembourse le prix du produit dans les 10 jours suivant la réception du retour. Exceptions (loi n° 2000-83) : produits d''hygiène et de beauté, denrées alimentaires, produits personnalisés ou faits sur mesure, et produits descellés qui ne peuvent pas être rendus pour des raisons d''hygiène. Un produit défectueux suit la garantie (article 6), même hors de ce délai.\n\n';
begin
  if c is null or position('Droit de rétractation' in c) > 0 then return; end if;
  c := replace(c, E'\n9. Droit applicable', E'\n10. Droit applicable');
  c := replace(c, E'\n8. Données', E'\n9. Données');
  c := replace(c, E'\n7. Responsabilité', E'\n8. Responsabilité');
  c := replace(c, E'\n6. Produits', E'\n7. Produits');
  c := replace(c, E'\n5. Garantie', E'\n6. Garantie');
  c := replace(c, E'6. Garantie', art || E'6. Garantie');
  update mk.settings set value = value || jsonb_build_object('cgu', c, 'version', coalesce((value->>'version')::int, 1) + 1) where key = 'legal_pages';
end $$;
