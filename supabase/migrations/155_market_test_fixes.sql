-- 155 : corrections trouvées pendant le test dans le navigateur.
-- 1) Litiges ouverts avant la 147 : pas de délai ni d'historique → on les complète (sans rien supprimer).
-- 2) Livreur : un colis refusé/absent avec une offre du commerçant en attente reste dans « En cours ».

update mk.disputes set deadline = greatest(created_at + interval '48 hours', now() + interval '24 hours')
 where status = 'open' and stage in ('opened', 'mediation') and deadline is null;
update mk.disputes set stage = 'closed' where status in ('resolved', 'rejected') and stage <> 'closed' and legal_by is null;
insert into mk.dispute_events (dispute_id, stage, role, note, created_at)
select d.id, 'opened', d.role, d.reason || ' : ' || coalesce(d.details, ''), d.created_at
  from mk.disputes d where not exists (select 1 from mk.dispute_events e where e.dispute_id = d.id);

do $$ declare d text; old text := '(p_filter = ''current'' and o.status in (''assigned_driver'', ''picked_up'', ''in_transit'', ''out_for_delivery''))'; begin
  d := pg_get_functiondef('public.mk_driver_tasks(text)'::regprocedure);
  if position('rescue_offers' in d) = 0 then
    if position(old in d) = 0 then raise exception 'mk_driver_tasks : motif introuvable'; end if;
    execute replace(d, old, old || '
          or (p_filter = ''current'' and o.status in (''refused'', ''failed'')
              and exists (select 1 from mk.rescue_offers r where r.order_id = o.id and r.status = ''pending''))');
  end if;
end $$;
