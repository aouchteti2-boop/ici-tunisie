-- 151 : un vendeur particulier peut devenir commerçant (patente / registre), après vérification par LENA.
--       Ses produits, avis, commandes et historique restent ; les limites des particuliers sont levées à l'acceptation.

alter table mk.merchants add column if not exists upgrade_request jsonb;

create or replace function public.mk_individual_upgrade_request(p_rne text, p_tax text, p_doc_path text, p_name text default null)
returns void language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  select * into m from mk.merchants where owner_id = auth.uid();
  if m.id is null or m.kind <> 'individual' then raise exception 'Réservé aux vendeurs particuliers.'; end if;
  if char_length(btrim(coalesce(p_rne, ''))) < 3 and char_length(btrim(coalesce(p_tax, ''))) < 3 then raise exception 'Indiquez le registre de commerce ou le matricule fiscal.'; end if;
  if char_length(coalesce(p_doc_path, '')) < 5 then raise exception 'Ajoutez la photo de la patente ou du registre.'; end if;
  update mk.merchants set upgrade_request = jsonb_build_object('rne', left(btrim(coalesce(p_rne, '')), 60), 'tax_id', left(btrim(coalesce(p_tax, '')), 60),
      'doc_path', p_doc_path, 'name', nullif(left(btrim(coalesce(p_name, '')), 80), ''), 'at', now(), 'status', 'pending'), updated_at = now()
   where id = m.id;
  insert into mk.review_events (target, target_id, status, note, by_user) values ('merchant', m.id, 'upgrade_requested', null, auth.uid());
  perform mk.notify_admins('upgrade_requested', jsonb_build_object('merchant_id', m.id, 'name', m.name));
end $$;

create or replace function public.mk_admin_upgrade_decide(p_merchant uuid, p_accept boolean, p_note text default null)
returns void language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  perform mk.alog('upgrade_decide', 'admin', p_merchant::text, left(coalesce(p_accept::text, '') || ' ' || coalesce(p_note, ''), 300));
  if not mk.staff_can('moderation') then raise exception 'Réservé à l''administration.'; end if;
  select * into m from mk.merchants where id = p_merchant for update;
  if m.id is null or m.upgrade_request is null or m.upgrade_request->>'status' <> 'pending' then raise exception 'Demande introuvable.'; end if;
  if not coalesce(p_accept, false) and char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison.'; end if;
  if p_accept then
    update mk.merchants set kind = 'pro',
        name = coalesce(m.upgrade_request->>'name', name),
        legal = coalesce(legal, '{}') || jsonb_build_object('rne', m.upgrade_request->>'rne', 'tax_id', m.upgrade_request->>'tax_id', 'patente_path', m.upgrade_request->>'doc_path'),
        upgrade_request = upgrade_request || jsonb_build_object('status', 'accepted', 'decided_at', now()),
        terms_version = null, updated_at = now()
     where id = m.id;
  else
    update mk.merchants set upgrade_request = upgrade_request || jsonb_build_object('status', 'rejected', 'note', left(btrim(p_note), 300), 'decided_at', now()), updated_at = now()
     where id = m.id;
  end if;
  insert into mk.review_events (target, target_id, status, note, by_user)
  values ('merchant', m.id, case when p_accept then 'upgrade_accepted' else 'upgrade_rejected' end, nullif(btrim(coalesce(p_note, '')), ''), auth.uid());
  perform mk.notify(m.owner_id, 'upgrade_decided', jsonb_build_object('status', case when p_accept then 'accepted' else 'rejected' end, 'note', left(btrim(coalesce(p_note, '')), 120)));
end $$;

create or replace function public.mk_admin_upgrades() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.staff_can('moderation') then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'phone', m.phone, 'governorate', m.governorate,
            'delivered', m.delivered_count, 'request', m.upgrade_request) order by m.upgrade_request->>'at'), '[]')
    from mk.merchants m where m.upgrade_request->>'status' = 'pending');
end $$;

do $$ declare d text; begin
  d := pg_get_functiondef('public.mk_me()'::regprocedure);
  if position('''upgrade_request'', m.upgrade_request' in d) = 0 then
    if position('''kind'', m.kind' in d) = 0 then raise exception 'mk_me : motif introuvable'; end if;
    execute replace(d, '''kind'', m.kind', '''kind'', m.kind, ''upgrade_request'', m.upgrade_request - ''doc_path''');
  end if;
end $$;

revoke all on function public.mk_individual_upgrade_request(text, text, text, text) from public, anon;
revoke all on function public.mk_admin_upgrade_decide(uuid, boolean, text) from public, anon;
revoke all on function public.mk_admin_upgrades() from public, anon;
grant execute on function public.mk_individual_upgrade_request(text, text, text, text) to authenticated;
grant execute on function public.mk_admin_upgrade_decide(uuid, boolean, text) to authenticated;
grant execute on function public.mk_admin_upgrades() to authenticated;
