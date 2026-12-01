-- Atomic personal-book sync and single-call retrieval RPCs, full SQLite parity
-- columns (`card_details`, `foreign_currency`, `foreign_minor`,
-- `destination_account`, `local_id`), and `personal_book_meta` table.

alter table public.accounts
  add column if not exists local_id text,
  add column if not exists card_details jsonb;

alter table public.transactions
  add column if not exists local_id text,
  add column if not exists foreign_currency text,
  add column if not exists foreign_minor bigint;

alter table public.goals
  add column if not exists local_id text;

alter table public.budgets
  add column if not exists local_id text;

alter table public.planner_items
  add column if not exists local_id text,
  add column if not exists destination_account text not null default '';

alter table public.debts
  add column if not exists local_id text;

grant insert(local_id) on public.budgets to authenticated;
grant update(local_id) on public.budgets to authenticated;

grant insert(local_id, destination_account) on public.planner_items to authenticated;
grant update(local_id, destination_account) on public.planner_items to authenticated;

grant insert(local_id) on public.debts to authenticated;
grant update(local_id) on public.debts to authenticated;

grant delete on public.postings to authenticated;

create policy "Delete postings of own transactions" on public.postings
  for delete to authenticated
  using (
    exists (
      select 1
      from public.transactions t
      where t.id = transaction_id
        and t.owner_id = (select auth.uid())
    )
  );

create table if not exists public.personal_book_meta (
  workspace_id uuid primary key references public.workspaces(id) on delete cascade,
  owner_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  visible boolean not null default true,
  lock_enabled boolean not null default false,
  auto_sms boolean not null default false,
  profile_name text not null default '',
  hidden_sections jsonb not null default '[]'::jsonb,
  matched_imports jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
create index if not exists personal_book_meta_owner_id_idx
  on public.personal_book_meta (owner_id);

alter table public.personal_book_meta enable row level security;
revoke all on public.personal_book_meta from public, anon, authenticated;
grant select,
  insert(workspace_id, visible, lock_enabled, auto_sms, profile_name, hidden_sections, matched_imports),
  update(visible, lock_enabled, auto_sms, profile_name, hidden_sections, matched_imports, updated_at),
  delete on public.personal_book_meta to authenticated;

create policy active_personal_meta_workspace on public.personal_book_meta
  as restrictive for all to authenticated
  using (workspace_id in (select private.my_workspace_ids()))
  with check (workspace_id in (select private.my_workspace_ids()));

create policy manage_personal_meta on public.personal_book_meta
  for all to authenticated
  using (owner_id = (select auth.uid()) and workspace_id in (select private.my_workspace_ids()))
  with check (owner_id = (select auth.uid()) and workspace_id in (select private.my_workspace_ids()));

-- Single-round-trip read RPC for retrieving the authenticated user's personal
-- book cleanly with one Postgres query instead of N+1 / multi-table selects.
create or replace function public.get_personal_book(p_workspace_id uuid)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null or not exists (
    select 1
    from public.workspaces w
    where w.id = p_workspace_id
      and w.kind = 'personal'
      and w.owner_id = v_uid
  ) then
    raise insufficient_privilege;
  end if;

  return jsonb_build_object(
    'meta', (
      select coalesce(to_jsonb(m), 'null'::jsonb)
      from public.personal_book_meta m
      where m.workspace_id = p_workspace_id
    ),
    'accounts', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', coalesce(a.local_id, a.id::text),
        'name', a.name,
        'kind', a.kind,
        'opening_paise', a.opening_paise,
        'icon', a.icon,
        'color_value', a.color_value,
        'card_details', a.card_details,
        'archived', a.archived_at is not null
      )), '[]'::jsonb)
      from public.accounts a
      where a.workspace_id = p_workspace_id
        and a.kind <> 'equity'
        and a.visibility = 'private'
        and coalesce(a.local_id, a.name) not in ('income', 'expense', 'equity')
    ),
    'transactions', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', coalesce(t.local_id, t.id::text),
        'title', t.title,
        'occurred_on', t.occurred_on,
        'kind', t.kind,
        'category', t.category,
        'account_label', t.account_label,
        'status', t.status,
        'refund_of', (
          select coalesce(r.local_id, r.id::text)
          from public.transactions r
          where r.id = t.refund_of
        ),
        'labels', t.labels,
        'foreign_currency', t.foreign_currency,
        'foreign_minor', t.foreign_minor,
        'postings', (
          select coalesce(jsonb_agg(jsonb_build_object(
            'account_id', coalesce(a.local_id, a.id::text),
            'amount_paise', p.amount_paise
          )), '[]'::jsonb)
          from public.postings p
          join public.accounts a on a.id = p.account_id
          where p.transaction_id = t.id
        )
      ) order by t.occurred_on desc), '[]'::jsonb)
      from public.transactions t
      where t.workspace_id = p_workspace_id
        and t.visibility = 'private'
    ),
    'goals', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', coalesce(g.local_id, g.id::text),
        'title', g.title,
        'saved_paise', g.saved_paise,
        'target_paise', g.target_paise,
        'target_date', g.target_date,
        'detail', g.detail,
        'icon', g.icon
      )), '[]'::jsonb)
      from public.goals g
      where g.workspace_id = p_workspace_id
    ),
    'budgets', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', coalesce(b.local_id, b.id::text),
        'title', b.title,
        'limit_paise', b.limit_paise,
        'period_months', b.period_months,
        'category', b.category
      )), '[]'::jsonb)
      from public.budgets b
      where b.workspace_id = p_workspace_id
    ),
    'planner_items', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', coalesce(i.local_id, i.id::text),
        'type', i.type,
        'title', i.title,
        'amount_paise', i.amount_paise,
        'due_date', i.due_date,
        'note', i.note,
        'account_id', coalesce((
          select coalesce(a.local_id, a.id::text)
          from public.accounts a
          where a.id = i.account_id
        ), ''),
        'destination_account', i.destination_account,
        'interval_months', i.interval_months,
        'anchor_day', i.anchor_day,
        'done', i.done,
        'auto_post', i.auto_post,
        'basis_paise', i.basis_paise,
        'attachment', i.attachment,
        'record_id', i.record_id,
        'cycle_start', i.cycle_start
      )), '[]'::jsonb)
      from public.planner_items i
      where i.workspace_id = p_workspace_id
    ),
    'debts', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', coalesce(d.local_id, d.id::text),
        'kind', d.kind,
        'person', d.person,
        'amount_paise', d.amount_paise,
        'repaid_paise', d.repaid_paise,
        'occurred_on', d.occurred_on,
        'due_date', d.due_date,
        'closed_on', d.closed_on,
        'note', d.note,
        'account_id', (
          select coalesce(a.local_id, a.id::text)
          from public.accounts a
          where a.id = d.account_id
        ),
        'status', d.status
      )), '[]'::jsonb)
      from public.debts d
      where d.workspace_id = p_workspace_id
    )
  );
end;
$$;

-- Atomic single-round-trip sync RPC for saving personal book changes inside
-- one Postgres transaction (ensuring deferred double-entry balance triggers
-- succeed cleanly with zero N+1 posting queries).
create or replace function public.sync_personal_book(
  p_workspace_id uuid,
  p_payload jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_tx jsonb;
  v_acct_ids uuid[];
  v_tx_ids uuid[];
  v_goal_ids uuid[];
  v_budget_ids uuid[];
  v_item_ids uuid[];
  v_debt_ids uuid[];
begin
  if v_uid is null or not exists (
    select 1
    from public.workspaces w
    where w.id = p_workspace_id
      and w.kind = 'personal'
      and w.owner_id = v_uid
  ) then
    raise insufficient_privilege;
  end if;

  -- Upsert meta
  if p_payload ? 'meta' then
    insert into public.personal_book_meta (
      workspace_id, visible, lock_enabled, auto_sms,
      profile_name, hidden_sections, matched_imports
    )
    values (
      p_workspace_id,
      coalesce((p_payload -> 'meta' ->> 'visible')::boolean, true),
      coalesce((p_payload -> 'meta' ->> 'lock_enabled')::boolean, false),
      coalesce((p_payload -> 'meta' ->> 'auto_sms')::boolean, false),
      coalesce(p_payload -> 'meta' ->> 'profile_name', ''),
      coalesce(p_payload -> 'meta' -> 'hidden_sections', '[]'::jsonb),
      coalesce(p_payload -> 'meta' -> 'matched_imports', '{}'::jsonb)
    )
    on conflict (workspace_id) do update set
      visible = excluded.visible,
      lock_enabled = excluded.lock_enabled,
      auto_sms = excluded.auto_sms,
      profile_name = excluded.profile_name,
      hidden_sections = excluded.hidden_sections,
      matched_imports = excluded.matched_imports,
      updated_at = now();
  end if;

  -- Upsert accounts
  select coalesce(array_agg((a ->> 'id')::uuid), '{}'::uuid[])
  into v_acct_ids
  from jsonb_array_elements(coalesce(p_payload -> 'accounts', '[]'::jsonb)) as a;

  insert into public.accounts (
    id, workspace_id, local_id, name, kind, visibility,
    opening_paise, icon, color_value, card_details, archived_at
  )
  select
    (a ->> 'id')::uuid,
    p_workspace_id,
    a ->> 'local_id',
    a ->> 'name',
    (a ->> 'kind')::public.account_kind,
    'private',
    coalesce((a ->> 'opening_paise')::bigint, 0),
    coalesce(a ->> 'icon', 'bank'),
    (a ->> 'color_value')::bigint,
    a -> 'card_details',
    case when coalesce((a ->> 'archived')::boolean, false) then now() else null end
  from jsonb_array_elements(coalesce(p_payload -> 'accounts', '[]'::jsonb)) as a
  on conflict (id) do update set
    local_id = excluded.local_id,
    name = excluded.name,
    kind = excluded.kind,
    opening_paise = excluded.opening_paise,
    icon = excluded.icon,
    color_value = excluded.color_value,
    card_details = excluded.card_details,
    archived_at = excluded.archived_at;

  -- Upsert transactions and replace postings atomically
  select coalesce(array_agg((t ->> 'id')::uuid), '{}'::uuid[])
  into v_tx_ids
  from jsonb_array_elements(coalesce(p_payload -> 'transactions', '[]'::jsonb)) as t;

  delete from public.transactions
  where workspace_id = p_workspace_id
    and visibility = 'private'
    and id <> all(v_tx_ids);

  for v_tx in
    select * from jsonb_array_elements(coalesce(p_payload -> 'transactions', '[]'::jsonb))
  loop
    insert into public.transactions (
      id, workspace_id, local_id, title, occurred_on, kind, category,
      account_label, status, visibility, refund_of, labels,
      foreign_currency, foreign_minor
    )
    values (
      (v_tx ->> 'id')::uuid,
      p_workspace_id,
      v_tx ->> 'local_id',
      v_tx ->> 'title',
      (v_tx ->> 'occurred_on')::date,
      (v_tx ->> 'kind')::public.transaction_kind,
      coalesce(v_tx ->> 'category', ''),
      coalesce(v_tx ->> 'account_label', ''),
      (v_tx ->> 'status')::public.record_status,
      'private',
      nullif(v_tx ->> 'refund_of', '')::uuid,
      array(select jsonb_array_elements_text(coalesce(v_tx -> 'labels', '[]'::jsonb))),
      v_tx ->> 'foreign_currency',
      (v_tx ->> 'foreign_minor')::bigint
    )
    on conflict (id) do update set
      local_id = excluded.local_id,
      title = excluded.title,
      occurred_on = excluded.occurred_on,
      kind = excluded.kind,
      category = excluded.category,
      account_label = excluded.account_label,
      status = excluded.status,
      refund_of = excluded.refund_of,
      labels = excluded.labels,
      foreign_currency = excluded.foreign_currency,
      foreign_minor = excluded.foreign_minor;

    delete from public.postings where transaction_id = (v_tx ->> 'id')::uuid;
    insert into public.postings (transaction_id, account_id, amount_paise)
    select
      (v_tx ->> 'id')::uuid,
      (p ->> 'account_id')::uuid,
      (p ->> 'amount_paise')::bigint
    from jsonb_array_elements(coalesce(v_tx -> 'postings', '[]'::jsonb)) as p;
  end loop;

  -- Clean up removed accounts after deleted transactions' postings are gone
  delete from public.accounts
  where workspace_id = p_workspace_id
    and visibility = 'private'
    and id <> all(v_acct_ids);

  -- Sync goals
  select coalesce(array_agg((g ->> 'id')::uuid), '{}'::uuid[])
  into v_goal_ids
  from jsonb_array_elements(coalesce(p_payload -> 'goals', '[]'::jsonb)) as g;

  delete from public.goals
  where workspace_id = p_workspace_id and id <> all(v_goal_ids);

  insert into public.goals (
    id, workspace_id, local_id, title, saved_paise, target_paise,
    target_date, detail, icon
  )
  select
    (g ->> 'id')::uuid,
    p_workspace_id,
    g ->> 'local_id',
    g ->> 'title',
    (g ->> 'saved_paise')::bigint,
    (g ->> 'target_paise')::bigint,
    nullif(g ->> 'target_date', '')::date,
    coalesce(g ->> 'detail', ''),
    coalesce(g ->> 'icon', 'flag')
  from jsonb_array_elements(coalesce(p_payload -> 'goals', '[]'::jsonb)) as g
  on conflict (id) do update set
    local_id = excluded.local_id,
    title = excluded.title,
    saved_paise = excluded.saved_paise,
    target_paise = excluded.target_paise,
    target_date = excluded.target_date,
    detail = excluded.detail,
    icon = excluded.icon;

  -- Sync budgets
  select coalesce(array_agg((b ->> 'id')::uuid), '{}'::uuid[])
  into v_budget_ids
  from jsonb_array_elements(coalesce(p_payload -> 'budgets', '[]'::jsonb)) as b;

  delete from public.budgets
  where workspace_id = p_workspace_id and id <> all(v_budget_ids);

  insert into public.budgets (
    id, workspace_id, local_id, title, limit_paise, period_months, category
  )
  select
    (b ->> 'id')::uuid,
    p_workspace_id,
    b ->> 'local_id',
    b ->> 'title',
    (b ->> 'limit_paise')::bigint,
    (b ->> 'period_months')::int,
    b ->> 'category'
  from jsonb_array_elements(coalesce(p_payload -> 'budgets', '[]'::jsonb)) as b
  on conflict (id) do update set
    local_id = excluded.local_id,
    title = excluded.title,
    limit_paise = excluded.limit_paise,
    period_months = excluded.period_months,
    category = excluded.category;

  -- Sync planner_items
  select coalesce(array_agg((i ->> 'id')::uuid), '{}'::uuid[])
  into v_item_ids
  from jsonb_array_elements(coalesce(p_payload -> 'planner_items', '[]'::jsonb)) as i;

  delete from public.planner_items
  where workspace_id = p_workspace_id and id <> all(v_item_ids);

  insert into public.planner_items (
    id, workspace_id, local_id, type, title, amount_paise, due_date,
    note, account_id, destination_account, interval_months, anchor_day,
    done, auto_post, basis_paise, attachment, cycle_start
  )
  select
    (i ->> 'id')::uuid,
    p_workspace_id,
    i ->> 'local_id',
    i ->> 'type',
    i ->> 'title',
    coalesce((i ->> 'amount_paise')::bigint, 0),
    nullif(i ->> 'due_date', '')::date,
    coalesce(i ->> 'note', ''),
    nullif(i ->> 'account_id', '')::uuid,
    coalesce(i ->> 'destination_account', ''),
    coalesce((i ->> 'interval_months')::int, 0),
    coalesce((i ->> 'anchor_day')::int, 0),
    coalesce((i ->> 'done')::boolean, false),
    coalesce((i ->> 'auto_post')::boolean, false),
    coalesce((i ->> 'basis_paise')::bigint, 0),
    i ->> 'attachment',
    nullif(i ->> 'cycle_start', '')::date
  from jsonb_array_elements(coalesce(p_payload -> 'planner_items', '[]'::jsonb)) as i
  on conflict (id) do update set
    local_id = excluded.local_id,
    title = excluded.title,
    amount_paise = excluded.amount_paise,
    due_date = excluded.due_date,
    note = excluded.note,
    account_id = excluded.account_id,
    destination_account = excluded.destination_account,
    interval_months = excluded.interval_months,
    anchor_day = excluded.anchor_day,
    done = excluded.done,
    auto_post = excluded.auto_post,
    basis_paise = excluded.basis_paise,
    attachment = excluded.attachment,
    cycle_start = excluded.cycle_start;

  -- Sync debts
  select coalesce(array_agg((d ->> 'id')::uuid), '{}'::uuid[])
  into v_debt_ids
  from jsonb_array_elements(coalesce(p_payload -> 'debts', '[]'::jsonb)) as d;

  delete from public.debts
  where workspace_id = p_workspace_id and id <> all(v_debt_ids);

  insert into public.debts (
    id, workspace_id, local_id, kind, person, amount_paise, repaid_paise,
    occurred_on, due_date, closed_on, note, account_id, status
  )
  select
    (d ->> 'id')::uuid,
    p_workspace_id,
    d ->> 'local_id',
    d ->> 'kind',
    d ->> 'person',
    (d ->> 'amount_paise')::bigint,
    coalesce((d ->> 'repaid_paise')::bigint, 0),
    (d ->> 'occurred_on')::date,
    nullif(d ->> 'due_date', '')::date,
    nullif(d ->> 'closed_on', '')::date,
    coalesce(d ->> 'note', ''),
    nullif(d ->> 'account_id', '')::uuid,
    coalesce(d ->> 'status', 'active')
  from jsonb_array_elements(coalesce(p_payload -> 'debts', '[]'::jsonb)) as d
  on conflict (id) do update set
    local_id = excluded.local_id,
    person = excluded.person,
    amount_paise = excluded.amount_paise,
    repaid_paise = excluded.repaid_paise,
    due_date = excluded.due_date,
    closed_on = excluded.closed_on,
    note = excluded.note,
    account_id = excluded.account_id,
    status = excluded.status;
end;
$$;

revoke all on function public.get_personal_book(uuid) from public, anon;
grant execute on function public.get_personal_book(uuid) to authenticated;

revoke all on function public.sync_personal_book(uuid, jsonb) from public, anon;
grant execute on function public.sync_personal_book(uuid, jsonb) to authenticated;
