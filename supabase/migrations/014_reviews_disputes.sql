-- M09 : avis et notes, signalements, litiges. Peut être exécuté plusieurs fois.

create table if not exists public.reviews (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null unique references public.bookings(id),
  professional_id uuid not null references public.professional_profiles(user_id),
  client_id uuid not null references public.profiles(id),
  rating smallint not null check (rating between 1 and 5),
  comment text check (comment is null or char_length(comment) <= 1000),
  reply text check (reply is null or char_length(reply) <= 1000),
  replied_at timestamptz,
  is_hidden boolean not null default false,   -- modération : à passer à true depuis l'administration
  created_at timestamptz not null default now()
);
create index if not exists reviews_pro_idx on public.reviews (professional_id, created_at desc);

create sequence if not exists public.dispute_number_seq;
create table if not exists public.disputes (
  id uuid primary key default gen_random_uuid(),
  number text not null unique default ('L-' || lpad(nextval('public.dispute_number_seq')::text, 6, '0')),
  booking_id uuid not null references public.bookings(id),
  opened_by uuid not null references public.profiles(id),
  against uuid not null references public.profiles(id),
  reason text not null check (reason in ('not_done', 'late', 'poor_quality', 'price', 'payment', 'abuse', 'other')),
  description text not null check (char_length(trim(description)) between 10 and 2000),
  response text check (response is null or char_length(response) <= 2000),
  status text not null default 'open' check (status in ('open', 'in_review', 'resolved', 'closed')),
  resolution text,
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);
create unique index if not exists disputes_one_open_per_booking on public.disputes (booking_id) where status in ('open', 'in_review');

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('review', 'conversation', 'professional')),
  target_id uuid not null,
  reason text not null check (reason in ('abusive', 'spam', 'fraud', 'inappropriate', 'other')),
  details text check (details is null or char_length(details) <= 1000),
  status text not null default 'open' check (status in ('open', 'reviewed', 'closed')),
  created_at timestamptz not null default now()
);

alter table public.reviews enable row level security;
alter table public.disputes enable row level security;
alter table public.reports enable row level security;
drop policy if exists "avis: lecture" on public.reviews;
create policy "avis: lecture" on public.reviews
  for select to authenticated
  using ((not is_hidden and public.pro_is_public(professional_id)) or client_id = auth.uid() or professional_id = auth.uid());
drop policy if exists "litiges: lecture par les parties" on public.disputes;
create policy "litiges: lecture par les parties" on public.disputes
  for select to authenticated using (opened_by = auth.uid() or against = auth.uid());
drop policy if exists "signalements: lecture par l'auteur" on public.reports;
create policy "signalements: lecture par l'auteur" on public.reports
  for select to authenticated using (reporter_id = auth.uid());

-- Le client note une prestation terminée (une seule fois)
create or replace function public.submit_review(p_booking uuid, p_rating integer, p_comment text) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); b bookings%rowtype; rid uuid;
begin
  select * into b from bookings where id = p_booking;
  if not found or b.client_id <> uid then raise exception 'Réservation introuvable.'; end if;
  if b.status not in ('completed', 'payment_pending', 'paid') then
    raise exception 'Vous pourrez noter la prestation une fois terminée.';
  end if;
  if exists (select 1 from reviews where booking_id = p_booking) then raise exception 'Vous avez déjà noté cette prestation.'; end if;
  if p_rating is null or p_rating < 1 or p_rating > 5 then raise exception 'La note doit être entre 1 et 5.'; end if;
  insert into reviews (booking_id, professional_id, client_id, rating, comment)
  values (p_booking, b.professional_id, uid, p_rating, nullif(trim(p_comment), '')) returning id into rid;
  perform public.notify(b.professional_id, 'review_received', jsonb_build_object('review_id', rid));
  return rid;
end $$;

-- Le professionnel répond une fois à un avis
create or replace function public.reply_review(p_review uuid, p_reply text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(trim(p_reply), '') = '' then raise exception 'Réponse vide.'; end if;
  update reviews set reply = left(trim(p_reply), 1000), replied_at = now()
   where id = p_review and professional_id = auth.uid() and reply is null;
  if not found then raise exception 'Réponse impossible.'; end if;
end $$;

-- Litige sur une réservation : le statut passe à « disputed » (les opérations de paiement sont suspendues)
create or replace function public.open_dispute(p_booking uuid, p_reason text, p_description text) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); b bookings%rowtype; did uuid; other uuid;
begin
  select * into b from bookings where id = p_booking for update;
  if not found or not (b.client_id = uid or b.professional_id = uid) then raise exception 'Réservation introuvable.'; end if;
  if b.status not in ('in_progress', 'awaiting_confirmation', 'completed', 'payment_pending', 'paid') then
    raise exception 'Un litige ne peut pas être ouvert à ce stade.';
  end if;
  if exists (select 1 from disputes where booking_id = p_booking and status in ('open', 'in_review')) then
    raise exception 'Un litige est déjà ouvert.';
  end if;
  other := case when uid = b.client_id then b.professional_id else b.client_id end;
  insert into disputes (booking_id, opened_by, against, reason, description)
  values (p_booking, uid, other, p_reason, trim(p_description)) returning id into did;
  update bookings set status = 'disputed' where id = p_booking;
  return did;
end $$;

create or replace function public.respond_dispute(p_dispute uuid, p_response text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(trim(p_response), '') = '' then raise exception 'Réponse vide.'; end if;
  update disputes set response = left(trim(p_response), 2000)
   where id = p_dispute and against = auth.uid() and response is null and status in ('open', 'in_review');
  if not found then raise exception 'Réponse impossible.'; end if;
end $$;

-- Signalement d'un avis, d'une conversation ou d'un professionnel
create or replace function public.report_content(p_type text, p_target uuid, p_reason text, p_details text) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); ok boolean := false;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if (select count(*) from reports where reporter_id = uid and created_at > now() - interval '24 hours') >= 20 then
    raise exception 'Trop de signalements aujourd''hui.';
  end if;
  if p_type = 'review' then
    ok := exists (select 1 from reviews where id = p_target and professional_id = uid);
  elsif p_type = 'conversation' then
    ok := public.conv_member(p_target);
  elsif p_type = 'professional' then
    ok := exists (select 1 from professional_profiles where user_id = p_target and user_id <> uid);
  end if;
  if not ok then raise exception 'Signalement impossible.'; end if;
  insert into reports (reporter_id, target_type, target_id, reason, details)
  values (uid, p_type, p_target, p_reason, nullif(trim(p_details), ''));
end $$;

-- Recherche : ajout de la note moyenne et du filtre « note minimale »
drop function if exists public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer);
create or replace function public.search_professionals(
  p_ids uuid[] default null, p_q text default null, p_category uuid default null, p_subcategory uuid default null,
  p_governorate smallint default null, p_delegation integer default null,
  p_min_price numeric default null, p_max_price numeric default null, p_weekday smallint default null,
  p_limit integer default 20, p_offset integer default 0, p_min_rating numeric default null
) returns table (
  user_id uuid, business_name text, description text, photo_path text,
  governorate_id smallint, delegation_id integer, min_price numeric, services_count integer,
  rating_avg numeric, rating_count integer
)
language sql stable security definer set search_path = public as $$
  select x.user_id, x.business_name, x.description, x.photo_path, x.governorate_id, x.delegation_id,
         x.min_price, x.services_count, x.rating_avg, x.rating_count
    from (
      select p.user_id, p.business_name, p.description, p.photo_path, p.governorate_id, p.delegation_id,
             (select min(s.price) from services s
               where s.user_id = p.user_id and s.is_active and s.price is not null
                 and (p_category is null or s.category_id = p_category)) as min_price,
             (select count(*)::integer from services s where s.user_id = p.user_id and s.is_active) as services_count,
             (select round(avg(r.rating)::numeric, 1) from reviews r where r.professional_id = p.user_id and not r.is_hidden) as rating_avg,
             (select count(*)::integer from reviews r where r.professional_id = p.user_id and not r.is_hidden) as rating_count
        from professional_profiles p
       where public.pro_is_public(p.user_id)
         and (p_ids is null or p.user_id = any(p_ids))
         and (p_category is null or exists (select 1 from professional_categories c
                where c.user_id = p.user_id and c.category_id = p_category))
         and (p_subcategory is null or exists (select 1 from services s
                where s.user_id = p.user_id and s.is_active and s.subcategory_id = p_subcategory))
         and (p_governorate is null or exists (select 1 from professional_areas a
                where a.user_id = p.user_id and a.governorate_id = p_governorate
                  and (a.delegation_id is null or p_delegation is null or a.delegation_id = p_delegation)))
         and (p_weekday is null or exists (select 1 from availability_rules r
                where r.user_id = p.user_id and r.weekday = p_weekday))
         and ((p_min_price is null and p_max_price is null) or exists (select 1 from services s
                where s.user_id = p.user_id and s.is_active and s.price is not null
                  and (p_category is null or s.category_id = p_category)
                  and (p_min_price is null or s.price >= p_min_price)
                  and (p_max_price is null or s.price <= p_max_price)))
         and (coalesce(p_q, '') = ''
              or p.business_name ilike '%' || p_q || '%'
              or coalesce(p.description, '') ilike '%' || p_q || '%'
              or exists (select 1 from services s
                          where s.user_id = p.user_id and s.is_active and s.title ilike '%' || p_q || '%'))
    ) x
   where p_min_rating is null or coalesce(x.rating_avg, 0) >= p_min_rating
   order by x.business_name
   limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0)
$$;

-- Aide pour l'administration (SQL Editor) : résoudre un litige
create or replace function public.admin_resolve_dispute(p_number text, p_resolution text, p_booking_status text default 'completed') returns text
language plpgsql security definer set search_path = public as $$
declare d disputes%rowtype;
begin
  if p_booking_status not in ('completed', 'paid', 'cancelled', 'refunded') then
    return 'Statut invalide (completed, paid, cancelled ou refunded).';
  end if;
  select * into d from disputes where number = p_number and status in ('open', 'in_review');
  if not found then return 'Litige introuvable ou déjà résolu : ' || p_number; end if;
  update disputes set status = 'resolved', resolution = p_resolution, resolved_at = now() where id = d.id;
  update bookings set status = p_booking_status where id = d.booking_id and status = 'disputed';
  perform public.notify(d.opened_by, 'dispute_resolved', jsonb_build_object('booking_id', d.booking_id));
  perform public.notify(d.against, 'dispute_resolved', jsonb_build_object('booking_id', d.booking_id));
  return 'Litige résolu : ' || p_number;
end $$;
revoke execute on function public.admin_resolve_dispute(text, text, text) from public, anon, authenticated;

revoke execute on function public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric) from public, anon;
revoke execute on function public.submit_review(uuid, integer, text) from public, anon;
revoke execute on function public.reply_review(uuid, text) from public, anon;
revoke execute on function public.open_dispute(uuid, text, text) from public, anon;
revoke execute on function public.respond_dispute(uuid, text) from public, anon;
revoke execute on function public.report_content(text, uuid, text, text) from public, anon;
grant execute on function public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric) to authenticated;
grant execute on function public.submit_review(uuid, integer, text) to authenticated;
grant execute on function public.reply_review(uuid, text) to authenticated;
grant execute on function public.open_dispute(uuid, text, text) to authenticated;
grant execute on function public.respond_dispute(uuid, text) to authenticated;
grant execute on function public.report_content(text, uuid, text, text) to authenticated;
