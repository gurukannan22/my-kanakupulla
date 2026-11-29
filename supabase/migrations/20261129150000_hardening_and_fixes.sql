-- Hardening fixes for settle_shared, settlements RLS, postings visibility,
-- goals constraint, shared_budgets index, and shared_month_totals check.

create or replace function public.settle_shared(p_expected bigint, p_amount bigint) returns void
language plpgsql security invoker set search_path='' as $$
declare w uuid := private.my_together_workspace_id(); me uuid := auth.uid(); partner uuid; balance bigint;
begin
  if w is null or p_amount is null or p_amount <= 0 then
    raise insufficient_privilege;
  end if;
  perform pg_advisory_xact_lock(hashtextextended(w::text, 0));
  select * into partner from private.my_partner_ids();
  select coalesce(sum(case when paid_by = me then amount else 0 end -
    (case when owner_id = me then owner_amount else amount - owner_amount end)), 0) into balance
  from (
    select t.owner_id, t.paid_by, sum(p.amount_paise) amount,
      round(sum(p.amount_paise) * coalesce(t.owner_share_bps, 5000) / 10000) owner_amount
    from public.transactions t
    join public.postings p on p.transaction_id = t.id and p.amount_paise > 0
    where t.workspace_id = w and t.visibility = 'shared' and t.kind = 'expense' and t.paid_by is not null
    group by t.id
  ) expenses;
  select balance + coalesce(sum(case when payer_id = me then amount_paise else -amount_paise end), 0) into balance
  from public.settlements where workspace_id = w;
  if p_expected is distinct from balance or p_amount > abs(balance) then
    raise exception 'Balance changed. Refresh and try again';
  end if;
  insert into public.settlements(workspace_id, payer_id, payee_id, amount_paise)
  values(w, case when balance < 0 then me else partner end, case when balance < 0 then partner else me end, p_amount);
end $$;

-- All settlements must go through settle_shared; disallow direct inserts and closed-workspace deletes.
revoke insert on public.settlements from authenticated;
create policy active_settlement_workspace on public.settlements as restrictive for all to authenticated
using (workspace_id in (select private.my_workspace_ids()))
with check (workspace_id in (select private.my_workspace_ids()));

-- Enforce matching visibility between postings' transaction and account.
create policy matching_posting_visibility on public.postings as restrictive for insert to authenticated
with check (
  exists (
    select 1
    from public.transactions t
    join public.accounts a on a.id = account_id and a.workspace_id = t.workspace_id
    where t.id = transaction_id
      and (
        t.visibility = a.visibility
        or (t.visibility = 'summary_only' and a.visibility = 'private')
      )
  )
);

-- Prevent saved_paise from exceeding target_paise via direct updates.
alter table public.goals
  add constraint goals_saved_le_target check (saved_paise <= target_paise);

-- Missing index on shared_budgets(workspace_id) and non-negative check on shared_month_totals.
create index if not exists shared_budgets_workspace_id_idx on public.shared_budgets (workspace_id);
alter table public.shared_month_totals
  add constraint shared_month_totals_expense_nonneg check (expense_paise >= 0);
