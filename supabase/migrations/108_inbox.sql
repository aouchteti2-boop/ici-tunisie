-- 108 : une seule boîte « Messages » : devis, boutiques, courses (livreur) et l'équipe Lena
create or replace function public.my_inbox() returns table (
  kind text, id uuid, other_name text, subtitle text, last_body text, last_photo boolean,
  last_at timestamptz, unread integer, closed boolean)
language sql stable security definer set search_path = public as $$
  select * from public.my_all_conversations()
  union all
  -- Courses : discussion avec le livreur (ou le client / la boutique)
  select 'delivery', j.id,
         coalesce(
           case when j.driver_id = auth.uid()
                then nullif(btrim(coalesce(pp.business_name, '')), '')
                end,
           nullif(btrim(coalesce(op.first_name, '') || ' ' || left(coalesce(op.last_name, ''), 1)), ''),
           ''),
         'course',
         coalesce(lm.body, ''), false, lm.created_at,
         (select count(*)::int from notifications n where n.user_id = auth.uid() and n.kind = 'delivery_message'
            and not n.is_read and n.data->>'job_id' = j.id::text),
         j.status in ('delivered', 'cancelled')
    from delivery_jobs j
    cross join lateral (select m.body, m.created_at from delivery_messages m where m.job_id = j.id order by m.id desc limit 1) lm
    left join profiles op on op.id = case when j.driver_id = auth.uid() then j.requester_id else j.driver_id end
    left join professional_profiles pp on pp.user_id = j.requester_id
   where (j.requester_id = auth.uid() or j.driver_id = auth.uid())
  union all
  -- L'équipe Lena
  select 'lena', auth.uid(), 'Lena', 'equipe',
         coalesce(lm.body, ''), false, lm.created_at,
         (select count(*)::int from lena_messages x where x.user_id = auth.uid() and x.from_admin and x.read_at is null),
         false
    from (select m.body, m.created_at from lena_messages m where m.user_id = auth.uid() order by m.created_at desc limit 1) lm
   order by 7 desc nulls last
$$;
revoke all on function public.my_inbox() from public, anon;
grant execute on function public.my_inbox() to authenticated;
