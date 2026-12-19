-- « Vu ailleurs ? » : commander via LENA un produit vu sur Facebook / Instagram / TikTok / un site.
-- La demande devient une vraie commande : produit, boutique, options, quantité, adresse, estimation.
alter table mk.product_requests add column if not exists network text;
alter table mk.product_requests add column if not exists shop_name text;
alter table mk.product_requests add column if not exists qty int not null default 1;
alter table mk.product_requests add column if not exists options text;
alter table mk.product_requests add column if not exists address_id uuid references mk.addresses(id) on delete set null;
alter table mk.product_requests add column if not exists customer_name text;
alter table mk.product_requests add column if not exists phone text;
alter table mk.product_requests add column if not exists address text;
alter table mk.product_requests add column if not exists city text;
alter table mk.product_requests add column if not exists delivery_fee numeric;
alter table mk.product_requests add column if not exists final_total numeric;
alter table mk.product_requests drop constraint if exists product_requests_status_check;
alter table mk.product_requests add constraint product_requests_status_check
  check (status in ('open', 'confirmed', 'on_the_way', 'delivered', 'found', 'closed', 'cancelled'));

create or replace function public.mk_social_order(p_link text, p_network text, p_shop text, p_item text, p_image text,
  p_price numeric, p_qty int, p_options text, p_note text, p_address_id uuid)
returns uuid language plpgsql security definer set search_path = mk, public as $$
declare v uuid; n int; a mk.addresses; acc mk.accounts; fee numeric;
begin
  if auth.uid() is null then raise exception 'Connectez-vous pour commander.'; end if;
  if char_length(btrim(coalesce(p_item, ''))) < 2 then raise exception 'Indiquez le produit.'; end if;
  if coalesce(p_qty, 0) not between 1 and 20 then raise exception 'Quantité de 1 à 20.'; end if;
  select * into a from mk.addresses where id = p_address_id and user_id = auth.uid();
  if a.id is null then raise exception 'Choisissez votre adresse de livraison.'; end if;
  select * into acc from mk.accounts where user_id = auth.uid();
  select count(*) into n from mk.product_requests where client_id = auth.uid() and created_at > now() - interval '1 day';
  if n >= 10 then raise exception 'Trop de demandes aujourd''hui, réessayez demain.'; end if;
  fee := mk.setting_num('platform', 'default_delivery_fee', 7);
  insert into mk.product_requests (client_id, link, network, shop_name, title, image, price, qty, options, note,
         address_id, customer_name, phone, address, city, governorate, delivery_fee)
  values (auth.uid(), left(nullif(btrim(p_link), ''), 1000), left(nullif(btrim(p_network), ''), 20), left(nullif(btrim(p_shop), ''), 120),
          left(btrim(p_item), 200), left(nullif(btrim(p_image), ''), 400), case when p_price > 0 then p_price end, p_qty,
          left(nullif(btrim(p_options), ''), 200), left(nullif(btrim(p_note), ''), 500),
          a.id, coalesce(acc.full_name, ''), coalesce(acc.phone, ''), a.address, a.city, a.governorate, fee)
  returning id into v;
  perform mk.notify_admins('product_request', jsonb_build_object('request_id', v, 'title', left(btrim(p_item), 80)));
  return v;
end $$;
revoke all on function public.mk_social_order(text, text, text, text, text, numeric, int, text, text, uuid) from public, anon;
grant execute on function public.mk_social_order(text, text, text, text, text, numeric, int, text, text, uuid) to authenticated;

create or replace function public.mk_social_cancel(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  update mk.product_requests set status = 'cancelled', updated_at = now()
   where id = p_id and client_id = auth.uid() and status in ('open', 'confirmed');
  if not found then raise exception 'Cette demande ne peut plus être annulée.'; end if;
  perform mk.notify_admins('request_cancelled', jsonb_build_object('request_id', p_id));
end $$;
revoke all on function public.mk_social_cancel(uuid) from public, anon;
grant execute on function public.mk_social_cancel(uuid) to authenticated;

-- Le client voit tout le détail de ses demandes
create or replace function public.mk_my_requests() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'link', r.link, 'network', r.network, 'shop', r.shop_name, 'title', r.title,
      'image', r.image, 'price', r.price, 'qty', r.qty, 'options', r.options, 'note', r.note, 'delivery_fee', r.delivery_fee,
      'final_total', r.final_total, 'address', r.address, 'city', r.city, 'governorate', r.governorate,
      'status', r.status, 'product_id', r.product_id, 'admin_note', r.admin_note, 'created_at', r.created_at, 'updated_at', r.updated_at)
      order by r.created_at desc), '[]')
    from mk.product_requests r where r.client_id = auth.uid()
$$;

-- Suivi par LENA : confirmé avec le vendeur (prix final), en route, livré, ou fermé
create or replace function public.mk_admin_request_status(p_id uuid, p_status text, p_total numeric, p_note text)
returns void language plpgsql security definer set search_path = mk, public as $$
declare r mk.product_requests;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if p_status not in ('confirmed', 'on_the_way', 'delivered', 'closed') then raise exception 'Statut invalide.'; end if;
  if p_status = 'confirmed' and coalesce(p_total, 0) <= 0 then raise exception 'Indiquez le total final à payer à la livraison.'; end if;
  if p_status = 'closed' and char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison pour le client.'; end if;
  update mk.product_requests set status = p_status, final_total = coalesce(p_total, final_total),
         admin_note = coalesce(left(nullif(btrim(p_note), ''), 500), admin_note), updated_at = now()
   where id = p_id returning * into r;
  if r.id is null then raise exception 'Demande introuvable.'; end if;
  perform mk.notify(r.client_id, 'request_' || p_status, jsonb_build_object('request_id', r.id, 'title', coalesce(r.title, 'Produit'),
    'total', r.final_total, 'note', r.admin_note));
end $$;
revoke all on function public.mk_admin_request_status(uuid, text, numeric, text) from public, anon;
grant execute on function public.mk_admin_request_status(uuid, text, numeric, text) to authenticated;
