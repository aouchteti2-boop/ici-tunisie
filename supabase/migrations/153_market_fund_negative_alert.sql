-- 153 : le fonds d'indemnisation peut passer sous zéro (le client est toujours indemnisé),
--       mais les admins sont alertés à chaque sortie qui le met en négatif.

create or replace function mk.trg_fund_alert() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare bal numeric;
begin
  if new.kind <> 'out' then return null; end if;
  select coalesce(sum(case when kind = 'in' then amount else -amount end), 0) into bal from mk.compensation_fund;
  if bal < 0 then
    perform mk.notify_admins('fund_negative', jsonb_build_object('balance', bal, 'amount', new.amount, 'note', left(coalesce(new.note, ''), 120)));
  end if;
  return null;
end $$;
drop trigger if exists mk_fund_alert on mk.compensation_fund;
create trigger mk_fund_alert after insert on mk.compensation_fund for each row execute function mk.trg_fund_alert();
revoke all on function mk.trg_fund_alert() from public, anon, authenticated;
