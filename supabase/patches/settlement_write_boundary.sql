-- Staged SQL. Install as a new migration after hardening using the Supabase CLI;
-- verify with supabase/tests/shared_finance.sql on a disposable database first.
-- Keep the exposed API invoker-only and direct writes to settlements revoked.

create function private.record_shared_settlement(p_expected bigint, p_amount bigint)
returns void
language plpgsql
security definer set search_path = ''
as $$
declare
  me uuid := auth.uid();
  w uuid;
  partner uuid;
  balance numeric;
begin
  if me is null or p_amount is null or p_amount <= 0 then
    raise insufficient_privilege;
  end if;

  -- Hold the link row until commit so leaving the couple cannot invalidate
  -- the membership between this check and the insert.
  select ws.id, case when l.user_a = me then l.user_b else l.user_a end
    into w, partner
    from public.workspaces ws
    join public.couple_links l on l.id = ws.couple_link_id
    where ws.kind = 'together' and l.ended_at is null
      and me in (l.user_a, l.user_b)
    limit 1
    for share of l;
  if w is null or partner is null then
    raise insufficient_privilege;
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(w::text, 0));
  select coalesce(sum(case when paid_by = me then amount else 0 end -
    (case when owner_id = me then owner_amount else amount - owner_amount end)), 0) into balance
  from (
    select t.owner_id, t.paid_by, sum(p.amount_paise) amount,
      round(sum(p.amount_paise) * coalesce(t.owner_share_bps, 5000) / 10000) owner_amount
    from public.transactions t
    join public.postings p on p.transaction_id = t.id and p.amount_paise > 0
    where t.workspace_id = w and t.visibility = 'shared' and t.kind = 'expense'
      and t.owner_id in (me, partner) and t.paid_by in (me, partner)
    group by t.id
  ) expenses;
  select balance + coalesce(sum(case when payer_id = me then amount_paise else -amount_paise end), 0)
    into balance
    from public.settlements
    where workspace_id = w and payer_id in (me, partner) and payee_id in (me, partner);
  if p_expected is distinct from balance or p_amount > abs(balance) then
    raise exception 'Balance changed. Refresh and try again';
  end if;

  insert into public.settlements(workspace_id, payer_id, payee_id, amount_paise, created_by)
    values (w, case when balance < 0 then me else partner end,
      case when balance < 0 then partner else me end, p_amount, me);
end;
$$;

revoke all on function private.record_shared_settlement(bigint, bigint) from public, anon;
grant execute on function private.record_shared_settlement(bigint, bigint) to authenticated;

create or replace function public.settle_shared(p_expected bigint, p_amount bigint)
returns void
language sql
security invoker set search_path = ''
as $$
  select private.record_shared_settlement(p_expected, p_amount);
$$;

revoke all on function public.settle_shared(bigint, bigint) from public, anon;
grant execute on function public.settle_shared(bigint, bigint) to authenticated;
revoke insert on public.settlements from authenticated;
