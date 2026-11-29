-- Normalized Supabase Postgres tables for personal & shared finances
-- (accounts extensions, transactions extensions, goals target_date,
--  budgets, planner_items, debts, audit_logs).

-- 1. Extend existing tables for full personal-book parity.
alter table public.accounts
  drop constraint if exists accounts_icon_check;
alter table public.accounts
  add constraint accounts_icon_check
  check (icon in ('bank', 'cash', 'card', 'invest', 'gold', 'loan', 'income', 'expense')),
  add column if not exists color_value bigint;

alter table public.transactions
  add column if not exists refund_of uuid references public.transactions(id) on delete set null,
  add column if not exists labels text[] not null default '{}';
create index if not exists transactions_refund_of_idx on public.transactions (refund_of);

alter table public.goals
  add column if not exists target_date date;

-- 2. Normalized budgets table (personal & shared).
create table if not exists public.budgets (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  owner_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 80),
  limit_paise bigint not null check (limit_paise > 0),
  period_months int not null default 1 check (period_months in (1, 3, 12)),
  category text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists budgets_workspace_id_idx on public.budgets (workspace_id);
create index if not exists budgets_owner_id_idx on public.budgets (owner_id);
alter table public.budgets enable row level security;
revoke all on public.budgets from public, anon, authenticated;
grant select, insert(id, workspace_id, title, limit_paise, period_months, category),
  update(title, limit_paise, period_months, category), delete on public.budgets to authenticated;
create policy active_budget_workspace on public.budgets as restrictive for all to authenticated
  using (workspace_id in (select private.my_workspace_ids()))
  with check (workspace_id in (select private.my_workspace_ids()));
create policy manage_budgets on public.budgets for all to authenticated
  using (workspace_id in (select private.my_workspace_ids()))
  with check (owner_id = (select auth.uid()) and workspace_id in (select private.my_workspace_ids()));

-- 3. Normalized planner_items table (bills, templates, rules, loans, cards, investments, warranties, shopping, receipts).
create table if not exists public.planner_items (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  owner_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  type text not null check (type in ('bill','shopping','warranty','investment','loan','card','template','rule','receipt')),
  title text not null check (char_length(btrim(title)) between 1 and 120),
  amount_paise bigint not null default 0 check (amount_paise >= 0),
  due_date date,
  note text not null default '',
  account_id uuid references public.accounts(id) on delete set null,
  interval_months int not null default 0 check (interval_months in (0, 1, 3, 12)),
  anchor_day int not null default 0,
  done boolean not null default false,
  auto_post boolean not null default false,
  basis_paise bigint not null default 0 check (basis_paise >= 0),
  attachment text,
  record_id uuid,
  cycle_start date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists planner_items_workspace_id_idx on public.planner_items (workspace_id);
create index if not exists planner_items_owner_id_idx on public.planner_items (owner_id);
alter table public.planner_items enable row level security;
revoke all on public.planner_items from public, anon, authenticated;
grant select,
  insert(id, workspace_id, type, title, amount_paise, due_date, note, account_id, interval_months, anchor_day, done, auto_post, basis_paise, attachment, record_id, cycle_start),
  update(title, amount_paise, due_date, note, account_id, interval_months, anchor_day, done, auto_post, basis_paise, attachment, record_id, cycle_start),
  delete on public.planner_items to authenticated;
create policy active_planner_workspace on public.planner_items as restrictive for all to authenticated
  using (workspace_id in (select private.my_workspace_ids()))
  with check (workspace_id in (select private.my_workspace_ids()));
create policy manage_planner_items on public.planner_items for all to authenticated
  using (owner_id = (select auth.uid()) and workspace_id in (select private.my_workspace_ids()))
  with check (owner_id = (select auth.uid()) and workspace_id in (select private.my_workspace_ids()));

-- 4. Normalized debts table (lent & borrowed).
create table if not exists public.debts (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  owner_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('lent', 'borrowed')),
  person text not null check (char_length(btrim(person)) between 1 and 80),
  amount_paise bigint not null check (amount_paise > 0),
  repaid_paise bigint not null default 0 check (repaid_paise >= 0 and repaid_paise <= amount_paise),
  occurred_on date not null default current_date,
  due_date date,
  closed_on date,
  note text not null default '',
  account_id uuid references public.accounts(id) on delete set null,
  status text not null default 'active' check (status in ('active', 'repaid', 'forgiven')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists debts_workspace_id_idx on public.debts (workspace_id);
create index if not exists debts_owner_id_idx on public.debts (owner_id);
alter table public.debts enable row level security;
revoke all on public.debts from public, anon, authenticated;
grant select,
  insert(id, workspace_id, kind, person, amount_paise, repaid_paise, occurred_on, due_date, closed_on, note, account_id, status),
  update(person, amount_paise, repaid_paise, due_date, closed_on, note, account_id, status),
  delete on public.debts to authenticated;
create policy active_debt_workspace on public.debts as restrictive for all to authenticated
  using (workspace_id in (select private.my_workspace_ids()))
  with check (workspace_id in (select private.my_workspace_ids()));
create policy manage_debts on public.debts for all to authenticated
  using (owner_id = (select auth.uid()) and workspace_id in (select private.my_workspace_ids()))
  with check (owner_id = (select auth.uid()) and workspace_id in (select private.my_workspace_ids()));

-- 5. Audit logs table.
create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  owner_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  action text not null,
  transaction_id text not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists audit_logs_workspace_id_idx on public.audit_logs (workspace_id);
create index if not exists audit_logs_owner_id_idx on public.audit_logs (owner_id);
alter table public.audit_logs enable row level security;
revoke all on public.audit_logs from public, anon, authenticated;
grant select, insert(workspace_id, action, transaction_id, payload) on public.audit_logs to authenticated;
create policy active_audit_workspace on public.audit_logs as restrictive for all to authenticated
  using (workspace_id in (select private.my_workspace_ids()))
  with check (workspace_id in (select private.my_workspace_ids()));
create policy manage_audit_logs on public.audit_logs for all to authenticated
  using (owner_id = (select auth.uid()) and workspace_id in (select private.my_workspace_ids()))
  with check (owner_id = (select auth.uid()) and workspace_id in (select private.my_workspace_ids()));
