-- 148 : connexion par numéro de téléphone (vérifié) + règles LENA sur les litiges dans les conditions.

-- Essais de connexion par numéro (anti force brute : 5 échecs / 15 min par numéro)
create table if not exists mk.login_attempts (
  id bigserial primary key,
  phone8 text not null,
  ok boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists mk_login_attempts_p on mk.login_attempts (phone8, created_at desc);
alter table mk.login_attempts enable row level security;

-- Réservé au serveur (fonction mk-phone-login) : numéro vérifié → e-mail du compte
create or replace function public.mk_login_lookup(p_phone text) returns text language plpgsql security definer set search_path = mk, public as $$
declare p text := right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 8); n int; e text;
begin
  if p !~ '^[2-9][0-9]{7}$' then raise exception 'Numéro invalide.'; end if;
  select count(*) into n from mk.login_attempts where phone8 = p and not ok and created_at > now() - interval '15 minutes';
  if n >= 5 then raise exception 'Trop d''essais. Réessayez dans 15 minutes.'; end if;
  select u.email into e from mk.accounts a join auth.users u on u.id = a.user_id
   where a.phone8 = p and a.phone_verified_at is not null and a.deleted_at is null and a.blocked_at is null
   order by a.phone_verified_at desc limit 1;
  return e;
end $$;

create or replace function public.mk_login_attempt(p_phone text, p_ok boolean) returns void language sql security definer set search_path = mk, public as $$
  insert into mk.login_attempts (phone8, ok) values (right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 8), coalesce(p_ok, false));
  delete from mk.login_attempts where created_at < now() - interval '2 days';
$$;

revoke all on function public.mk_login_lookup(text) from public, anon, authenticated;
revoke all on function public.mk_login_attempt(text, boolean) from public, anon, authenticated;
grant execute on function public.mk_login_lookup(text) to service_role;
grant execute on function public.mk_login_attempt(text, boolean) to service_role;

-- Conditions : règles des litiges, frais juridiques, fonds d'indemnisation
update mk.settings set value = jsonb_set(jsonb_set(value, '{text}', to_jsonb(
  coalesce(value->>'text', '') || ' En cas de litige, le commerçant accepte la médiation de LENA et s''engage à respecter la solution acceptée. '
  || 'Si le commerçant est reconnu fautif, il paie les frais de LENA et tous les frais liés au litige (y compris l''indemnisation versée au client).')),
  '{version}', to_jsonb(coalesce((value->>'version')::int, 1) + 1))
 where key = 'merchant_terms' and position('médiation de LENA' in coalesce(value->>'text', '')) = 0;

update mk.settings set value = value || jsonb_build_object('disputes',
  'Le client et le commerçant s''engagent à respecter les règles de LENA. En cas de problème, LENA intervient : réponse, médiation, puis accord que les deux parties acceptent. '
  || 'Sans accord, l''équipe juridique de LENA peut engager les procédures légales. Si la réclamation du client n''est pas retenue, il peut saisir le comité juridique à ses frais. '
  || 'Si le commerçant est fautif, il paie les frais de LENA et tous les frais. Le fonds d''indemnisation LENA peut dédommager le client (argent, nouvel achat avec réduction, livraison gratuite ou promo).')
 where key = 'agreement_terms' and not (value ? 'disputes');
