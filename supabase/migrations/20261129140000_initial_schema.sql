-- Kanakupulla initial schema.
--
-- Money is signed integer paise (bigint). Every transaction has at least two
-- postings that sum to zero (double entry).
--
-- Everyone starts solo with a personal workspace. A "together" workspace only
-- exists after one person creates a pairing code and the other enters it
-- (join_with_code). Either person can leave at any time (leave_couple), which
-- closes the together workspace for both.

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

-- ------------------------------------------------------------------ types

create type public.account_kind as enum ('asset', 'liability', 'income', 'expense', 'equity');
create type public.visibility as enum ('private', 'shared', 'summary_only');
create type public.transaction_kind as enum ('expense', 'income', 'transfer');
create type public.record_status as enum ('provisional', 'verified', 'needs_review');
create type public.workspace_kind as enum ('personal', 'together');

-- ----------------------------------------------------------------- tables

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 80),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.couple_links (
  id uuid primary key default gen_random_uuid(),
  user_a uuid not null references public.profiles (id) on delete cascade,
  user_b uuid not null references public.profiles (id) on delete cascade,
  linked_at timestamptz not null default now(),
  ended_at timestamptz,
  ended_by uuid references public.profiles (id) on delete set null,
  check (user_a <> user_b)
);
create index couple_links_user_a_idx on public.couple_links (user_a);
create index couple_links_user_b_idx on public.couple_links (user_b);
create index couple_links_ended_by_idx on public.couple_links (ended_by);
create unique index couple_links_one_active_a on public.couple_links (user_a) where ended_at is null;
create unique index couple_links_one_active_b on public.couple_links (user_b) where ended_at is null;

create table public.pairing_invites (
  code text primary key check (code ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$'),
  inviter_id uuid not null unique references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '10 minutes'
);

create table public.workspaces (
  id uuid primary key default gen_random_uuid(),
  kind public.workspace_kind not null,
  owner_id uuid unique references public.profiles (id) on delete cascade,
  couple_link_id uuid unique references public.couple_links (id) on delete cascade,
  created_at timestamptz not null default now(),
  check (
    (kind = 'personal' and owner_id is not null and couple_link_id is null)
    or (kind = 'together' and couple_link_id is not null and owner_id is null)
  )
);

create table public.accounts (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  owner_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  kind public.account_kind not null,
  visibility public.visibility not null default 'private',
  -- Signed: assets positive, liabilities negative.
  opening_paise bigint not null default 0,
  icon text not null default 'bank'
    check (icon in ('bank', 'cash', 'card', 'invest', 'loan', 'income', 'expense')),
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index accounts_workspace_id_idx on public.accounts (workspace_id);
create index accounts_owner_id_idx on public.accounts (owner_id);

create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  owner_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 120),
  occurred_on date not null default current_date,
  kind public.transaction_kind not null,
  category text not null default '' check (char_length(category) <= 40),
  account_label text not null default '' check (char_length(account_label) <= 120),
  status public.record_status not null default 'provisional',
  visibility public.visibility not null default 'private',
  -- Shared expenses: who paid, and the owner's share in basis points.
  paid_by uuid references public.profiles (id) on delete set null,
  owner_share_bps integer check (owner_share_bps between 0 and 10000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (paid_by is null or owner_share_bps is not null)
);
create index transactions_workspace_date_idx on public.transactions (workspace_id, occurred_on desc);
create index transactions_owner_id_idx on public.transactions (owner_id);
create index transactions_paid_by_idx on public.transactions (paid_by);

create table public.postings (
  id uuid primary key default gen_random_uuid(),
  transaction_id uuid not null references public.transactions (id) on delete cascade,
  account_id uuid not null references public.accounts (id) on delete restrict,
  amount_paise bigint not null check (amount_paise <> 0)
);
create index postings_transaction_id_idx on public.postings (transaction_id);
create index postings_account_id_idx on public.postings (account_id);

-- A repayment between linked partners. Not income or expense.
create table public.settlements (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  payer_id uuid not null references public.profiles (id) on delete cascade,
  payee_id uuid not null references public.profiles (id) on delete cascade,
  amount_paise bigint not null check (amount_paise > 0),
  settled_on date not null default current_date,
  note text not null default '' check (char_length(note) <= 120),
  created_by uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  check (payer_id <> payee_id)
);
create index settlements_workspace_id_idx on public.settlements (workspace_id);
create index settlements_payer_id_idx on public.settlements (payer_id);
create index settlements_payee_id_idx on public.settlements (payee_id);
create index settlements_created_by_idx on public.settlements (created_by);

create table public.goals (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  owner_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 80),
  saved_paise bigint not null default 0 check (saved_paise >= 0),
  target_paise bigint not null check (target_paise > 0),
  detail text not null default '' check (char_length(detail) <= 160),
  icon text not null default 'flag'
    check (icon in ('flag', 'shield', 'travel', 'home', 'laptop')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index goals_workspace_id_idx on public.goals (workspace_id);
create index goals_owner_id_idx on public.goals (owner_id);

-- ------------------------------------------- private helpers (RLS lookups)
-- SECURITY DEFINER so policies can look up membership without recursion.
-- Each one only answers questions about the calling user (auth.uid()).
-- The private schema is not exposed through the Data API.

create function private.my_workspace_ids()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select w.id
  from public.workspaces w
  where w.owner_id = (select auth.uid())
  union all
  select w.id
  from public.workspaces w
  join public.couple_links l on l.id = w.couple_link_id
  where l.ended_at is null
    and (select auth.uid()) in (l.user_a, l.user_b);
$$;

create function private.my_partner_ids()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select case when l.user_a = (select auth.uid()) then l.user_b else l.user_a end
  from public.couple_links l
  where l.ended_at is null
    and (select auth.uid()) in (l.user_a, l.user_b);
$$;

create function private.my_together_workspace_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select w.id
  from public.workspaces w
  join public.couple_links l on l.id = w.couple_link_id
  where l.ended_at is null
    and (select auth.uid()) in (l.user_a, l.user_b)
  limit 1;
$$;

revoke execute on function private.my_workspace_ids() from public, anon;
revoke execute on function private.my_partner_ids() from public, anon;
revoke execute on function private.my_together_workspace_id() from public, anon;
grant execute on function private.my_workspace_ids() to authenticated;
grant execute on function private.my_partner_ids() to authenticated;
grant execute on function private.my_together_workspace_id() to authenticated;

-- ------------------------------------------------------ balance checking

create function private.assert_balanced(p_transaction_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count bigint;
  v_sum numeric;
begin
  -- Deleted transactions take their postings with them.
  if not exists (select 1 from public.transactions where id = p_transaction_id) then
    return;
  end if;
  select count(*), coalesce(sum(amount_paise), 0)
    into v_count, v_sum
    from public.postings
   where transaction_id = p_transaction_id;
  if v_count < 2 or v_sum <> 0 then
    raise exception 'A transaction needs at least two postings that sum to zero'
      using errcode = '23514';
  end if;
end;
$$;

create function private.postings_balance_trigger()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    perform private.assert_balanced(old.transaction_id);
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    perform private.assert_balanced(new.transaction_id);
  end if;
  return null;
end;
$$;

create function private.transactions_balance_trigger()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_balanced(new.id);
  return null;
end;
$$;

-- Deferred to commit, so a transaction and its postings can be written together.
create constraint trigger postings_balanced
  after insert or update or delete on public.postings
  deferrable initially deferred
  for each row execute function private.postings_balance_trigger();

create constraint trigger transactions_balanced
  after insert on public.transactions
  deferrable initially deferred
  for each row execute function private.transactions_balance_trigger();

-- ------------------------------------------------------------ updated_at

create function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_updated_at before update on public.profiles
  for each row execute function private.set_updated_at();
create trigger accounts_updated_at before update on public.accounts
  for each row execute function private.set_updated_at();
create trigger transactions_updated_at before update on public.transactions
  for each row execute function private.set_updated_at();
create trigger goals_updated_at before update on public.goals
  for each row execute function private.set_updated_at();

revoke execute on function private.assert_balanced(uuid) from public, anon, authenticated;
revoke execute on function private.postings_balance_trigger() from public, anon, authenticated;
revoke execute on function private.transactions_balance_trigger() from public, anon, authenticated;
revoke execute on function private.set_updated_at() from public, anon, authenticated;

-- ------------------------------------------------- new user provisioning

create function private.provision_user(p_user_id uuid, p_display_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_workspace_id uuid;
begin
  insert into public.profiles (id, display_name)
  values (p_user_id, coalesce(left(p_display_name, 80), ''))
  on conflict (id) do nothing;

  insert into public.workspaces (kind, owner_id)
  values ('personal', p_user_id)
  on conflict do nothing
  returning id into v_workspace_id;

  -- Category accounts that income and expense postings balance against.
  if v_workspace_id is not null then
    insert into public.accounts (workspace_id, owner_id, name, kind, icon)
    values
      (v_workspace_id, p_user_id, 'Income', 'income', 'income'),
      (v_workspace_id, p_user_id, 'Expenses', 'expense', 'expense');
  end if;
end;
$$;

create function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.provision_user(
    new.id,
    coalesce(
      new.raw_user_meta_data ->> 'full_name',
      new.raw_user_meta_data ->> 'name',
      split_part(new.email, '@', 1),
      ''
    )
  );
  return new;
end;
$$;

revoke execute on function private.provision_user(uuid, text) from public, anon, authenticated;
revoke execute on function private.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

-- Users who signed in before this migration.
select private.provision_user(
  u.id,
  coalesce(
    u.raw_user_meta_data ->> 'full_name',
    u.raw_user_meta_data ->> 'name',
    split_part(u.email, '@', 1),
    ''
  )
)
from auth.users u;

-- ------------------------------------------------------- row level security

alter table public.profiles enable row level security;
alter table public.couple_links enable row level security;
alter table public.pairing_invites enable row level security;
alter table public.workspaces enable row level security;
alter table public.accounts enable row level security;
alter table public.transactions enable row level security;
alter table public.postings enable row level security;
alter table public.settlements enable row level security;
alter table public.goals enable row level security;

-- profiles: yourself and your current partner (for their name).
create policy "Read own and partner profile" on public.profiles
  for select to authenticated
  using (id = (select auth.uid()) or id in (select private.my_partner_ids()));
create policy "Update own profile" on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- couple_links: only the two people in the link. Changed through functions.
create policy "Read own couple links" on public.couple_links
  for select to authenticated
  using ((select auth.uid()) in (user_a, user_b));

-- pairing_invites: only the inviter. Created through create_pairing_invite().
create policy "Read own invite" on public.pairing_invites
  for select to authenticated
  using (inviter_id = (select auth.uid()));
create policy "Cancel own invite" on public.pairing_invites
  for delete to authenticated
  using (inviter_id = (select auth.uid()));

-- workspaces: your personal one, plus the together one while linked.
create policy "Read member workspaces" on public.workspaces
  for select to authenticated
  using (id in (select private.my_workspace_ids()));

-- accounts: yours, plus shared ones in a workspace you belong to.
create policy "Read own or shared accounts" on public.accounts
  for select to authenticated
  using (
    owner_id = (select auth.uid())
    or (visibility = 'shared' and workspace_id in (select private.my_workspace_ids()))
  );
create policy "Create own accounts" on public.accounts
  for insert to authenticated
  with check (
    owner_id = (select auth.uid())
    and workspace_id in (select private.my_workspace_ids())
  );
create policy "Update own accounts" on public.accounts
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (
    owner_id = (select auth.uid())
    and workspace_id in (select private.my_workspace_ids())
  );
create policy "Delete own accounts" on public.accounts
  for delete to authenticated
  using (owner_id = (select auth.uid()));

-- transactions: yours, plus shared ones in a workspace you belong to.
create policy "Read own or shared transactions" on public.transactions
  for select to authenticated
  using (
    owner_id = (select auth.uid())
    or (visibility = 'shared' and workspace_id in (select private.my_workspace_ids()))
  );
create policy "Create own transactions" on public.transactions
  for insert to authenticated
  with check (
    owner_id = (select auth.uid())
    and workspace_id in (select private.my_workspace_ids())
    and (
      paid_by is null
      or paid_by = (select auth.uid())
      or paid_by in (select private.my_partner_ids())
    )
  );
create policy "Update own transactions" on public.transactions
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (
    owner_id = (select auth.uid())
    and workspace_id in (select private.my_workspace_ids())
    and (
      paid_by is null
      or paid_by = (select auth.uid())
      or paid_by in (select private.my_partner_ids())
    )
  );
create policy "Delete own transactions" on public.transactions
  for delete to authenticated
  using (owner_id = (select auth.uid()));

-- postings: visible with their transaction; added only to your own
-- transaction, against an account you can see in the same workspace.
create policy "Read postings of visible transactions" on public.postings
  for select to authenticated
  using (exists (select 1 from public.transactions t where t.id = transaction_id));
create policy "Add postings to own transactions" on public.postings
  for insert to authenticated
  with check (
    exists (
      select 1
      from public.transactions t
      join public.accounts a on a.workspace_id = t.workspace_id
      where t.id = transaction_id
        and a.id = account_id
        and t.owner_id = (select auth.uid())
    )
  );

-- settlements: both partners see them; either can record one between them.
create policy "Read settlements in member workspaces" on public.settlements
  for select to authenticated
  using (workspace_id in (select private.my_workspace_ids()));
create policy "Record settlements with partner" on public.settlements
  for insert to authenticated
  with check (
    created_by = (select auth.uid())
    and workspace_id = (select private.my_together_workspace_id())
    and (
      (payer_id = (select auth.uid()) and payee_id in (select private.my_partner_ids()))
      or (payee_id = (select auth.uid()) and payer_id in (select private.my_partner_ids()))
    )
  );
create policy "Delete own settlements" on public.settlements
  for delete to authenticated
  using (created_by = (select auth.uid()));

-- goals: everything in a workspace you belong to; changed by their owner.
create policy "Read goals in member workspaces" on public.goals
  for select to authenticated
  using (
    owner_id = (select auth.uid())
    or workspace_id in (select private.my_workspace_ids())
  );
create policy "Create own goals" on public.goals
  for insert to authenticated
  with check (
    owner_id = (select auth.uid())
    and workspace_id in (select private.my_workspace_ids())
  );
create policy "Update own goals" on public.goals
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (
    owner_id = (select auth.uid())
    and workspace_id in (select private.my_workspace_ids())
  );
create policy "Delete own goals" on public.goals
  for delete to authenticated
  using (owner_id = (select auth.uid()));

-- ------------------------------------------------------------- privileges

revoke all on
  public.profiles, public.couple_links, public.pairing_invites, public.workspaces,
  public.accounts, public.transactions, public.postings, public.settlements, public.goals
from anon, authenticated;

grant select on public.profiles, public.couple_links, public.workspaces to authenticated;
grant update (display_name) on public.profiles to authenticated;
grant select, delete on public.pairing_invites to authenticated;
grant select, insert, update, delete on public.accounts, public.transactions, public.goals to authenticated;
grant select, insert on public.postings to authenticated;
grant select, insert, delete on public.settlements to authenticated;

-- ------------------------------------------------------------- app RPCs

-- Records a transaction and its postings in one call. Runs as the caller, so
-- every row passes the RLS policies above.
-- p_postings: [{"account_id": "<uuid>", "amount_paise": -25000}, ...]
create function public.record_transaction(
  p_workspace_id uuid,
  p_title text,
  p_kind public.transaction_kind,
  p_postings jsonb,
  p_occurred_on date default current_date,
  p_category text default '',
  p_account_label text default '',
  p_status public.record_status default 'provisional',
  p_visibility public.visibility default 'private',
  p_paid_by uuid default null,
  p_owner_share_bps integer default null
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if (select auth.uid()) is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;
  if jsonb_typeof(p_postings) is distinct from 'array' then
    raise exception 'p_postings must be a JSON array' using errcode = '22023';
  end if;

  insert into public.transactions (
    workspace_id, title, occurred_on, kind, category, account_label,
    status, visibility, paid_by, owner_share_bps
  )
  values (
    p_workspace_id, p_title, p_occurred_on, p_kind, p_category, p_account_label,
    p_status, p_visibility, p_paid_by, p_owner_share_bps
  )
  returning id into v_id;

  insert into public.postings (transaction_id, account_id, amount_paise)
  select v_id, (p ->> 'account_id')::uuid, (p ->> 'amount_paise')::bigint
  from jsonb_array_elements(p_postings) as p;

  return v_id;
end;
$$;

-- Creates (or replaces) the caller's 6-character pairing code, valid 10 minutes.
create function public.create_pairing_invite()
returns public.pairing_invites
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_bytes bytea;
  v_code text;
  v_row public.pairing_invites;
begin
  if v_uid is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.couple_links
    where ended_at is null and v_uid in (user_a, user_b)
  ) then
    raise exception 'You are already linked.' using errcode = 'P0001';
  end if;

  delete from public.pairing_invites
  where inviter_id = v_uid or expires_at <= now();

  for attempt in 1..5 loop
    -- gen_random_uuid() uses a strong random source; bytes 0-5 are fully random.
    v_bytes := uuid_send(gen_random_uuid());
    v_code := '';
    for i in 0..5 loop
      v_code := v_code || substr(v_alphabet, get_byte(v_bytes, i) % 31 + 1, 1);
    end loop;
    begin
      insert into public.pairing_invites (code, inviter_id)
      values (v_code, v_uid)
      returning * into v_row;
      return v_row;
    exception when unique_violation then
      null; -- code already in use; try another
    end;
  end loop;
  raise exception 'Could not create a code. Please try again.' using errcode = 'P0001';
end;
$$;

-- The partner enters the code; both people become linked and a together
-- workspace is created. Returns the new couple link id.
create function public.join_with_code(p_code text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_code text := upper(regexp_replace(coalesce(p_code, ''), '[[:space:]-]', '', 'g'));
  v_invite public.pairing_invites;
  v_link_id uuid;
  v_workspace_id uuid;
begin
  if v_uid is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;
  if v_code !~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$' then
    raise exception 'Codes are 6 letters or numbers, like ABC-234.' using errcode = '22023';
  end if;

  select * into v_invite
  from public.pairing_invites
  where code = v_code
  for update;

  if not found or v_invite.expires_at <= now() then
    raise exception 'That code has expired or does not exist.' using errcode = 'P0002';
  end if;
  if v_invite.inviter_id = v_uid then
    raise exception 'That is your own code. Your partner needs to enter it.' using errcode = 'P0001';
  end if;

  -- Serialise link creation for both people, in a fixed order.
  perform pg_advisory_xact_lock(hashtextextended(least(v_uid, v_invite.inviter_id)::text, 0));
  perform pg_advisory_xact_lock(hashtextextended(greatest(v_uid, v_invite.inviter_id)::text, 0));

  if exists (
    select 1 from public.couple_links
    where ended_at is null
      and (user_a in (v_uid, v_invite.inviter_id) or user_b in (v_uid, v_invite.inviter_id))
  ) then
    raise exception 'One of you is already linked.' using errcode = 'P0001';
  end if;

  insert into public.couple_links (user_a, user_b)
  values (v_invite.inviter_id, v_uid)
  returning id into v_link_id;

  insert into public.workspaces (kind, couple_link_id)
  values ('together', v_link_id)
  returning id into v_workspace_id;

  insert into public.accounts (workspace_id, owner_id, name, kind, visibility, icon)
  values
    (v_workspace_id, v_invite.inviter_id, 'Shared income', 'income', 'shared', 'income'),
    (v_workspace_id, v_invite.inviter_id, 'Shared expenses', 'expense', 'shared', 'expense');

  delete from public.pairing_invites where inviter_id in (v_uid, v_invite.inviter_id);

  return v_link_id;
end;
$$;

-- Either person can leave at any time; the together workspace closes for both.
create function public.leave_couple()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;
  update public.couple_links
     set ended_at = now(), ended_by = v_uid
   where ended_at is null
     and v_uid in (user_a, user_b);
end;
$$;

revoke execute on function public.record_transaction(
  uuid, text, public.transaction_kind, jsonb, date, text, text,
  public.record_status, public.visibility, uuid, integer
) from public, anon;
revoke execute on function public.create_pairing_invite() from public, anon;
revoke execute on function public.join_with_code(text) from public, anon;
revoke execute on function public.leave_couple() from public, anon;

grant execute on function public.record_transaction(
  uuid, text, public.transaction_kind, jsonb, date, text, text,
  public.record_status, public.visibility, uuid, integer
) to authenticated;
grant execute on function public.create_pairing_invite() to authenticated;
grant execute on function public.join_with_code(text) to authenticated;
grant execute on function public.leave_couple() to authenticated;

