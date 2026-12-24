-- Phase 2 of KANA-21: Repayment transaction kind, transaction-level Split share
-- and linkage columns, Split list tables (`list_members`, `list_entries`,
-- `list_entry_items`, `list_entry_shares`, `list_payments`), and personal book
-- sync/read RPC v2.

alter type public.transaction_kind add value if not exists 'repayment';

alter table public.transactions
  add column if not exists paid_by_me boolean,
  add column if not exists owner_share_paise bigint
    check (owner_share_paise is null or owner_share_paise >= 0),
  add column if not exists settles_list_payment_id uuid,
  add column if not exists settles_debt_id uuid,
  add column if not exists linked_list_id uuid,
  add column if not exists linked_list_entry_id uuid;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'transactions_single_repayment_target'
      and conrelid = 'public.transactions'::regclass
  ) then
    alter table public.transactions
      add constraint transactions_single_repayment_target
      check (num_nonnulls(settles_list_payment_id, settles_debt_id) <= 1);
  end if;
end
$$;

create index if not exists transactions_settles_debt_idx
  on public.transactions (settles_debt_id)
  where settles_debt_id is not null;

create index if not exists transactions_settles_list_payment_idx
  on public.transactions (settles_list_payment_id)
  where settles_list_payment_id is not null;

create index if not exists transactions_linked_list_idx
  on public.transactions (linked_list_id)
  where linked_list_id is not null;

alter table public.personal_book_meta
  add column if not exists debt_repayments_migrated_v1 boolean not null default false,
  add column if not exists debt_migration_notice jsonb
    check (
      debt_migration_notice is null
      or (
        jsonb_typeof(debt_migration_notice) = 'object'
        and pg_column_size(debt_migration_notice) <= 512
      )
    );

grant
  insert (debt_repayments_migrated_v1, debt_migration_notice),
  update (debt_repayments_migrated_v1, debt_migration_notice)
  on public.personal_book_meta to authenticated;

create table if not exists public.list_members (
  id uuid primary key default gen_random_uuid(),
  list_id uuid not null references public.lists(id) on delete cascade,
  local_id text,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  upi_id text check (upi_id is null or char_length(btrim(upi_id)) <= 120),
  user_id uuid references public.profiles(id) on delete set null,
  is_me boolean not null default false,
  is_kitty boolean not null default false,
  couple_unit_id text check (couple_unit_id is null or char_length(couple_unit_id) <= 64),
  joined_at timestamptz not null default now(),
  left_at timestamptz,
  sort_order integer not null default 0,
  archived boolean not null default false,
  updated_at timestamptz not null default now(),
  check (left_at is null or left_at >= joined_at)
);

create index if not exists list_members_list_id_idx on public.list_members (list_id);
create index if not exists list_members_user_id_idx
  on public.list_members (user_id)
  where user_id is not null;

create table if not exists public.list_entries (
  id uuid primary key default gen_random_uuid(),
  list_id uuid not null references public.lists(id) on delete cascade,
  local_id text,
  title text not null check (char_length(btrim(title)) between 1 and 120),
  occurred_on date not null default current_date,
  category text not null default 'Other' check (char_length(category) <= 40),
  note text not null default '' check (char_length(note) <= 240),
  kind text not null default 'expense' check (kind in ('expense', 'refund')),
  refund_of_entry_id uuid references public.list_entries(id) on delete set null,
  payer_member_id uuid references public.list_members(id) on delete set null,
  original_minor bigint not null check (original_minor > 0),
  currency_code text not null default 'INR' check (char_length(btrim(currency_code)) between 3 and 8),
  rate_to_inr_micros bigint not null default 1000000 check (rate_to_inr_micros > 0),
  amount_paise bigint not null check (amount_paise > 0),
  split_mode text not null default 'equal'
    check (split_mode in ('equal', 'exact', 'percent', 'shares', 'item')),
  tax_paise bigint not null default 0 check (tax_paise >= 0),
  tip_paise bigint not null default 0 check (tip_paise >= 0),
  discount_paise bigint not null default 0 check (discount_paise >= 0),
  linked_transaction_id uuid,
  linked_planner_item_id uuid,
  occurrence_key text,
  updated_at timestamptz not null default now()
);

create index if not exists list_entries_list_id_idx on public.list_entries (list_id);
create index if not exists list_entries_payer_member_idx
  on public.list_entries (payer_member_id)
  where payer_member_id is not null;
create index if not exists list_entries_refund_of_idx
  on public.list_entries (refund_of_entry_id)
  where refund_of_entry_id is not null;
create unique index if not exists list_entries_linked_tx_uidx
  on public.list_entries (linked_transaction_id)
  where linked_transaction_id is not null;
create unique index if not exists list_entries_planner_occurrence_uidx
  on public.list_entries (list_id, linked_planner_item_id, occurrence_key)
  where linked_planner_item_id is not null and occurrence_key is not null;

create table if not exists public.list_entry_items (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references public.list_entries(id) on delete cascade,
  local_id text,
  name text not null check (char_length(btrim(name)) between 1 and 120),
  amount_paise bigint not null check (amount_paise >= 0),
  participant_member_ids jsonb not null default '[]'::jsonb
    check (jsonb_typeof(participant_member_ids) = 'array'),
  sort_order integer not null default 0
);

create index if not exists list_entry_items_entry_id_idx on public.list_entry_items (entry_id);

create table if not exists public.list_entry_shares (
  entry_id uuid not null references public.list_entries(id) on delete cascade,
  member_id uuid not null references public.list_members(id) on delete cascade,
  share_paise bigint not null check (share_paise >= 0),
  input_value bigint not null default 0,
  included boolean not null default true,
  primary key (entry_id, member_id)
);

create index if not exists list_entry_shares_member_id_idx
  on public.list_entry_shares (member_id);

create table if not exists public.list_payments (
  id uuid primary key default gen_random_uuid(),
  list_id uuid not null references public.lists(id) on delete cascade,
  local_id text,
  from_member_id uuid not null references public.list_members(id) on delete cascade,
  to_member_id uuid not null references public.list_members(id) on delete cascade,
  amount_paise bigint not null check (amount_paise > 0),
  occurred_on date not null default current_date,
  note text not null default '' check (char_length(note) <= 160),
  linked_transaction_id uuid,
  updated_at timestamptz not null default now(),
  check (from_member_id <> to_member_id)
);

create index if not exists list_payments_list_id_idx on public.list_payments (list_id);
create index if not exists list_payments_from_member_idx on public.list_payments (from_member_id);
create index if not exists list_payments_to_member_idx on public.list_payments (to_member_id);
create unique index if not exists list_payments_linked_tx_uidx
  on public.list_payments (linked_transaction_id)
  where linked_transaction_id is not null;

create trigger list_members_updated_at before update on public.list_members
  for each row execute function private.set_updated_at();
create trigger list_entries_updated_at before update on public.list_entries
  for each row execute function private.set_updated_at();
create trigger list_payments_updated_at before update on public.list_payments
  for each row execute function private.set_updated_at();

alter table public.list_members enable row level security;
alter table public.list_entries enable row level security;
alter table public.list_entry_items enable row level security;
alter table public.list_entry_shares enable row level security;
alter table public.list_payments enable row level security;

revoke all on
  public.list_members,
  public.list_entries,
  public.list_entry_items,
  public.list_entry_shares,
  public.list_payments
from public, anon, authenticated;

-- Upserts set every column they send, including keys, so each insertable
-- column also needs UPDATE. RLS still limits which rows can be written.
grant select,
  insert (
    id, list_id, local_id, name, upi_id, user_id, is_me, is_kitty,
    couple_unit_id, joined_at, left_at, sort_order, archived, updated_at
  ),
  update (
    id, list_id, local_id, name, upi_id, user_id, is_me, is_kitty,
    couple_unit_id, joined_at, left_at, sort_order, archived, updated_at
  ),
  delete on public.list_members to authenticated;

grant select,
  insert (
    id, list_id, local_id, title, occurred_on, category, note, kind,
    refund_of_entry_id, payer_member_id, original_minor, currency_code,
    rate_to_inr_micros, amount_paise, split_mode, tax_paise, tip_paise,
    discount_paise, linked_transaction_id, linked_planner_item_id,
    occurrence_key, updated_at
  ),
  update (
    id, list_id, local_id, title, occurred_on, category, note, kind,
    refund_of_entry_id, payer_member_id, original_minor, currency_code,
    rate_to_inr_micros, amount_paise, split_mode, tax_paise, tip_paise,
    discount_paise, linked_transaction_id, linked_planner_item_id,
    occurrence_key, updated_at
  ),
  delete on public.list_entries to authenticated;

grant select,
  insert (id, entry_id, local_id, name, amount_paise, participant_member_ids, sort_order),
  update (id, entry_id, local_id, name, amount_paise, participant_member_ids, sort_order),
  delete on public.list_entry_items to authenticated;

grant select,
  insert (entry_id, member_id, share_paise, input_value, included),
  update (entry_id, member_id, share_paise, input_value, included),
  delete on public.list_entry_shares to authenticated;

grant select,
  insert (
    id, list_id, local_id, from_member_id, to_member_id, amount_paise,
    occurred_on, note, linked_transaction_id, updated_at
  ),
  update (
    id, list_id, local_id, from_member_id, to_member_id, amount_paise,
    occurred_on, note, linked_transaction_id, updated_at
  ),
  delete on public.list_payments to authenticated;

create policy manage_list_members on public.list_members
  for all to authenticated
  using (
    exists (
      select 1
      from public.lists l
      where l.id = list_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (l.visibility = 'together' or l.owner_id = (select auth.uid()))
    )
  )
  with check (
    exists (
      select 1
      from public.lists l
      where l.id = list_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (l.visibility = 'together' or l.owner_id = (select auth.uid()))
    )
  );

create policy manage_list_entries on public.list_entries
  for all to authenticated
  using (
    exists (
      select 1
      from public.lists l
      where l.id = list_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (l.visibility = 'together' or l.owner_id = (select auth.uid()))
    )
  )
  with check (
    exists (
      select 1
      from public.lists l
      where l.id = list_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (l.visibility = 'together' or l.owner_id = (select auth.uid()))
    )
  );

create policy manage_list_entry_items on public.list_entry_items
  for all to authenticated
  using (
    exists (
      select 1
      from public.list_entries e
      join public.lists l on l.id = e.list_id
      where e.id = entry_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (l.visibility = 'together' or l.owner_id = (select auth.uid()))
    )
  )
  with check (
    exists (
      select 1
      from public.list_entries e
      join public.lists l on l.id = e.list_id
      where e.id = entry_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (l.visibility = 'together' or l.owner_id = (select auth.uid()))
    )
  );

create policy manage_list_entry_shares on public.list_entry_shares
  for all to authenticated
  using (
    exists (
      select 1
      from public.list_entries e
      join public.lists l on l.id = e.list_id
      where e.id = entry_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (l.visibility = 'together' or l.owner_id = (select auth.uid()))
    )
  )
  with check (
    exists (
      select 1
      from public.list_entries e
      join public.lists l on l.id = e.list_id
      where e.id = entry_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (l.visibility = 'together' or l.owner_id = (select auth.uid()))
    )
  );

create policy manage_list_payments on public.list_payments
  for all to authenticated
  using (
    exists (
      select 1
      from public.lists l
      where l.id = list_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (l.visibility = 'together' or l.owner_id = (select auth.uid()))
    )
  )
  with check (
    exists (
      select 1
      from public.lists l
      where l.id = list_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (l.visibility = 'together' or l.owner_id = (select auth.uid()))
    )
  );

alter function public.get_personal_book(uuid) rename to get_personal_book_phase1;

create function public.get_personal_book(p_workspace_id uuid)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  book jsonb := public.get_personal_book_phase1(p_workspace_id);
begin
  book := jsonb_set(book, '{transactions}', (
    select coalesce(jsonb_agg(item.payload || jsonb_build_object(
      'paid_by_me', tx.paid_by_me,
      'owner_share_bps', tx.owner_share_bps,
      'owner_share_paise', tx.owner_share_paise,
      'settles_list_payment_id', (
        select coalesce(lp.local_id, lp.id::text)
        from public.list_payments lp
        where lp.id = tx.settles_list_payment_id
      ),
      'settles_debt_id', (
        select coalesce(d.local_id, d.id::text)
        from public.debts d
        where d.id = tx.settles_debt_id
      ),
      'linked_list_id', (
        select coalesce(l.local_id, l.id::text)
        from public.lists l
        where l.id = tx.linked_list_id
      ),
      'linked_list_entry_id', (
        select coalesce(le.local_id, le.id::text)
        from public.list_entries le
        where le.id = tx.linked_list_entry_id
      )
    ) order by item.position), '[]'::jsonb)
    from jsonb_array_elements(book -> 'transactions') with ordinality as item(payload, position)
    join public.transactions tx on tx.workspace_id = p_workspace_id
      and tx.visibility = 'private'
      and coalesce(tx.local_id, tx.id::text) = item.payload ->> 'id'
  ));

  return book
    || jsonb_build_object(
      'list_members', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', coalesce(m.local_id, m.id::text),
          'list_id', coalesce(l.local_id, l.id::text),
          'name', m.name,
          'upi_id', m.upi_id,
          'user_id', m.user_id,
          'is_me', m.is_me,
          'is_kitty', m.is_kitty,
          'couple_unit_id', m.couple_unit_id,
          'joined_at', m.joined_at,
          'left_at', m.left_at,
          'sort_order', m.sort_order,
          'archived', m.archived
        ) order by m.sort_order asc, m.joined_at asc), '[]'::jsonb)
        from public.list_members m
        join public.lists l on l.id = m.list_id
        where l.workspace_id = p_workspace_id
          and l.visibility = 'private'
      ),
      'list_entries', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', coalesce(e.local_id, e.id::text),
          'list_id', coalesce(l.local_id, l.id::text),
          'title', e.title,
          'occurred_on', e.occurred_on,
          'category', e.category,
          'note', e.note,
          'kind', e.kind,
          'refund_of_entry_id', (
            select coalesce(ref.local_id, ref.id::text)
            from public.list_entries ref
            where ref.id = e.refund_of_entry_id
          ),
          'payer_member_id', (
            select coalesce(pm.local_id, pm.id::text)
            from public.list_members pm
            where pm.id = e.payer_member_id
          ),
          'original_minor', e.original_minor,
          'currency_code', e.currency_code,
          'rate_to_inr_micros', e.rate_to_inr_micros,
          'amount_paise', e.amount_paise,
          'split_mode', e.split_mode,
          'tax_paise', e.tax_paise,
          'tip_paise', e.tip_paise,
          'discount_paise', e.discount_paise,
          'linked_transaction_id', (
            select coalesce(tx.local_id, tx.id::text)
            from public.transactions tx
            where tx.id = e.linked_transaction_id
          ),
          'linked_planner_item_id', (
            select coalesce(pi.local_id, pi.id::text)
            from public.planner_items pi
            where pi.id = e.linked_planner_item_id
          ),
          'occurrence_key', e.occurrence_key,
          'updated_at', e.updated_at
        ) order by e.occurred_on desc, e.updated_at desc), '[]'::jsonb)
        from public.list_entries e
        join public.lists l on l.id = e.list_id
        where l.workspace_id = p_workspace_id
          and l.visibility = 'private'
      ),
      'list_entry_items', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', coalesce(ei.local_id, ei.id::text),
          'entry_id', coalesce(e.local_id, e.id::text),
          'name', ei.name,
          'amount_paise', ei.amount_paise,
          'participant_member_ids', (
            select coalesce(jsonb_agg(coalesce(pm.local_id, pm.id::text) order by pid.pos), '[]'::jsonb)
            from jsonb_array_elements_text(ei.participant_member_ids) with ordinality as pid(val, pos)
            join public.list_members pm on pm.id = pid.val::uuid
          ),
          'sort_order', ei.sort_order
        ) order by ei.sort_order asc), '[]'::jsonb)
        from public.list_entry_items ei
        join public.list_entries e on e.id = ei.entry_id
        join public.lists l on l.id = e.list_id
        where l.workspace_id = p_workspace_id
          and l.visibility = 'private'
      ),
      'list_entry_shares', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'entry_id', coalesce(e.local_id, e.id::text),
          'member_id', coalesce(m.local_id, m.id::text),
          'share_paise', es.share_paise,
          'input_value', es.input_value,
          'included', es.included
        )), '[]'::jsonb)
        from public.list_entry_shares es
        join public.list_entries e on e.id = es.entry_id
        join public.list_members m on m.id = es.member_id
        join public.lists l on l.id = e.list_id
        where l.workspace_id = p_workspace_id
          and l.visibility = 'private'
      ),
      'list_payments', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', coalesce(p.local_id, p.id::text),
          'list_id', coalesce(l.local_id, l.id::text),
          'from_member_id', coalesce(fm.local_id, fm.id::text),
          'to_member_id', coalesce(tm.local_id, tm.id::text),
          'amount_paise', p.amount_paise,
          'occurred_on', p.occurred_on,
          'note', p.note,
          'linked_transaction_id', (
            select coalesce(tx.local_id, tx.id::text)
            from public.transactions tx
            where tx.id = p.linked_transaction_id
          ),
          'updated_at', p.updated_at
        ) order by p.occurred_on desc, p.updated_at desc), '[]'::jsonb)
        from public.list_payments p
        join public.lists l on l.id = p.list_id
        join public.list_members fm on fm.id = p.from_member_id
        join public.list_members tm on tm.id = p.to_member_id
        where l.workspace_id = p_workspace_id
          and l.visibility = 'private'
      )
    );
end;
$$;

create function public.sync_personal_book_with_lists_v2(
  p_workspace_id uuid,
  p_payload jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_member_ids uuid[];
  v_entry_ids uuid[];
  v_entry_item_ids uuid[];
  v_payment_ids uuid[];
begin
  perform public.sync_personal_book_with_lists(p_workspace_id, p_payload);

  if p_payload ? 'meta' then
    update public.personal_book_meta
    set
      debt_repayments_migrated_v1 = coalesce(
        (p_payload -> 'meta' ->> 'debt_repayments_migrated_v1')::boolean,
        false
      ),
      debt_migration_notice = case
        when jsonb_typeof(p_payload -> 'meta' -> 'debt_migration_notice') = 'object'
          then p_payload -> 'meta' -> 'debt_migration_notice'
        else null
      end
    where workspace_id = p_workspace_id;
  end if;

  select coalesce(array_agg((p ->> 'id')::uuid), '{}'::uuid[])
    into v_payment_ids
    from jsonb_array_elements(coalesce(p_payload -> 'list_payments', '[]'::jsonb)) as p;

  delete from public.list_payments p
  using public.lists l
  where l.id = p.list_id
    and l.workspace_id = p_workspace_id
    and l.visibility = 'private'
    and p.id <> all(v_payment_ids);

  delete from public.list_entry_shares es
  using public.list_entries e
  join public.lists l on l.id = e.list_id
  where e.id = es.entry_id
    and l.workspace_id = p_workspace_id
    and l.visibility = 'private';

  select coalesce(array_agg((ei ->> 'id')::uuid), '{}'::uuid[])
    into v_entry_item_ids
    from jsonb_array_elements(coalesce(p_payload -> 'list_entry_items', '[]'::jsonb)) as ei;

  delete from public.list_entry_items ei
  using public.list_entries e
  join public.lists l on l.id = e.list_id
  where e.id = ei.entry_id
    and l.workspace_id = p_workspace_id
    and l.visibility = 'private'
    and ei.id <> all(v_entry_item_ids);

  select coalesce(array_agg((e ->> 'id')::uuid), '{}'::uuid[])
    into v_entry_ids
    from jsonb_array_elements(coalesce(p_payload -> 'list_entries', '[]'::jsonb)) as e;

  delete from public.list_entries e
  using public.lists l
  where l.id = e.list_id
    and l.workspace_id = p_workspace_id
    and l.visibility = 'private'
    and e.id <> all(v_entry_ids);

  select coalesce(array_agg((m ->> 'id')::uuid), '{}'::uuid[])
    into v_member_ids
    from jsonb_array_elements(coalesce(p_payload -> 'list_members', '[]'::jsonb)) as m;

  delete from public.list_members m
  using public.lists l
  where l.id = m.list_id
    and l.workspace_id = p_workspace_id
    and l.visibility = 'private'
    and m.id <> all(v_member_ids);

  insert into public.list_members (
    id, list_id, local_id, name, upi_id, user_id, is_me, is_kitty,
    couple_unit_id, joined_at, left_at, sort_order, archived
  )
  select
    (m ->> 'id')::uuid,
    (m ->> 'list_id')::uuid,
    m ->> 'local_id',
    m ->> 'name',
    m ->> 'upi_id',
    case
      when coalesce(m ->> 'user_id', '') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        then (m ->> 'user_id')::uuid
      else null
    end,
    coalesce((m ->> 'is_me')::boolean, false),
    coalesce((m ->> 'is_kitty')::boolean, false),
    m ->> 'couple_unit_id',
    coalesce((m ->> 'joined_at')::timestamptz, now()),
    nullif(m ->> 'left_at', '')::timestamptz,
    coalesce((m ->> 'sort_order')::integer, 0),
    coalesce((m ->> 'archived')::boolean, false)
  from jsonb_array_elements(coalesce(p_payload -> 'list_members', '[]'::jsonb)) as m
  on conflict (id) do update set
    local_id = excluded.local_id,
    list_id = excluded.list_id,
    name = excluded.name,
    upi_id = excluded.upi_id,
    user_id = excluded.user_id,
    is_me = excluded.is_me,
    is_kitty = excluded.is_kitty,
    couple_unit_id = excluded.couple_unit_id,
    joined_at = excluded.joined_at,
    left_at = excluded.left_at,
    sort_order = excluded.sort_order,
    archived = excluded.archived;

  update public.list_entries e
  set linked_transaction_id = null
  from public.lists l
  where l.id = e.list_id
    and l.workspace_id = p_workspace_id
    and l.visibility = 'private'
    and e.linked_transaction_id is not null;

  insert into public.list_entries (
    id, list_id, local_id, title, occurred_on, category, note, kind,
    refund_of_entry_id, payer_member_id, original_minor, currency_code,
    rate_to_inr_micros, amount_paise, split_mode, tax_paise, tip_paise,
    discount_paise, linked_transaction_id, linked_planner_item_id,
    occurrence_key, updated_at
  )
  select
    (e ->> 'id')::uuid,
    (e ->> 'list_id')::uuid,
    e ->> 'local_id',
    e ->> 'title',
    coalesce((e ->> 'occurred_on')::date, current_date),
    coalesce(e ->> 'category', 'Other'),
    coalesce(e ->> 'note', ''),
    coalesce(e ->> 'kind', 'expense'),
    null,
    nullif(e ->> 'payer_member_id', '')::uuid,
    (e ->> 'original_minor')::bigint,
    coalesce(e ->> 'currency_code', 'INR'),
    coalesce((e ->> 'rate_to_inr_micros')::bigint, 1000000),
    (e ->> 'amount_paise')::bigint,
    coalesce(e ->> 'split_mode', 'equal'),
    coalesce((e ->> 'tax_paise')::bigint, 0),
    coalesce((e ->> 'tip_paise')::bigint, 0),
    coalesce((e ->> 'discount_paise')::bigint, 0),
    nullif(e ->> 'linked_transaction_id', '')::uuid,
    nullif(e ->> 'linked_planner_item_id', '')::uuid,
    e ->> 'occurrence_key',
    coalesce((e ->> 'updated_at')::timestamptz, now())
  from jsonb_array_elements(coalesce(p_payload -> 'list_entries', '[]'::jsonb)) as e
  on conflict (id) do update set
    local_id = excluded.local_id,
    list_id = excluded.list_id,
    title = excluded.title,
    occurred_on = excluded.occurred_on,
    category = excluded.category,
    note = excluded.note,
    kind = excluded.kind,
    payer_member_id = excluded.payer_member_id,
    original_minor = excluded.original_minor,
    currency_code = excluded.currency_code,
    rate_to_inr_micros = excluded.rate_to_inr_micros,
    amount_paise = excluded.amount_paise,
    split_mode = excluded.split_mode,
    tax_paise = excluded.tax_paise,
    tip_paise = excluded.tip_paise,
    discount_paise = excluded.discount_paise,
    linked_transaction_id = excluded.linked_transaction_id,
    linked_planner_item_id = excluded.linked_planner_item_id,
    occurrence_key = excluded.occurrence_key,
    updated_at = excluded.updated_at;

  update public.list_entries e
  set refund_of_entry_id = nullif(item.payload ->> 'refund_of_entry_id', '')::uuid
  from jsonb_array_elements(coalesce(p_payload -> 'list_entries', '[]'::jsonb)) as item(payload)
  where e.id = (item.payload ->> 'id')::uuid;

  insert into public.list_entry_items (
    id, entry_id, local_id, name, amount_paise, participant_member_ids, sort_order
  )
  select
    (ei ->> 'id')::uuid,
    (ei ->> 'entry_id')::uuid,
    ei ->> 'local_id',
    ei ->> 'name',
    coalesce((ei ->> 'amount_paise')::bigint, 0),
    coalesce(ei -> 'participant_member_ids', '[]'::jsonb),
    coalesce((ei ->> 'sort_order')::integer, 0)
  from jsonb_array_elements(coalesce(p_payload -> 'list_entry_items', '[]'::jsonb)) as ei
  on conflict (id) do update set
    local_id = excluded.local_id,
    entry_id = excluded.entry_id,
    name = excluded.name,
    amount_paise = excluded.amount_paise,
    participant_member_ids = excluded.participant_member_ids,
    sort_order = excluded.sort_order;

  insert into public.list_entry_shares (
    entry_id, member_id, share_paise, input_value, included
  )
  select
    (es ->> 'entry_id')::uuid,
    (es ->> 'member_id')::uuid,
    coalesce((es ->> 'share_paise')::bigint, 0),
    coalesce((es ->> 'input_value')::bigint, 0),
    coalesce((es ->> 'included')::boolean, true)
  from jsonb_array_elements(coalesce(p_payload -> 'list_entry_shares', '[]'::jsonb)) as es
  on conflict (entry_id, member_id) do update set
    share_paise = excluded.share_paise,
    input_value = excluded.input_value,
    included = excluded.included;

  update public.list_payments p
  set linked_transaction_id = null
  from public.lists l
  where l.id = p.list_id
    and l.workspace_id = p_workspace_id
    and l.visibility = 'private'
    and p.linked_transaction_id is not null;

  insert into public.list_payments (
    id, list_id, local_id, from_member_id, to_member_id, amount_paise,
    occurred_on, note, linked_transaction_id, updated_at
  )
  select
    (p ->> 'id')::uuid,
    (p ->> 'list_id')::uuid,
    p ->> 'local_id',
    (p ->> 'from_member_id')::uuid,
    (p ->> 'to_member_id')::uuid,
    (p ->> 'amount_paise')::bigint,
    coalesce((p ->> 'occurred_on')::date, current_date),
    coalesce(p ->> 'note', ''),
    nullif(p ->> 'linked_transaction_id', '')::uuid,
    coalesce((p ->> 'updated_at')::timestamptz, now())
  from jsonb_array_elements(coalesce(p_payload -> 'list_payments', '[]'::jsonb)) as p
  on conflict (id) do update set
    local_id = excluded.local_id,
    list_id = excluded.list_id,
    from_member_id = excluded.from_member_id,
    to_member_id = excluded.to_member_id,
    amount_paise = excluded.amount_paise,
    occurred_on = excluded.occurred_on,
    note = excluded.note,
    linked_transaction_id = excluded.linked_transaction_id,
    updated_at = excluded.updated_at;

  update public.transactions tx
  set
    paid_by_me = (item.payload ->> 'paid_by_me')::boolean,
    owner_share_bps = (item.payload ->> 'owner_share_bps')::integer,
    owner_share_paise = (item.payload ->> 'owner_share_paise')::bigint,
    settles_list_payment_id = nullif(item.payload ->> 'settles_list_payment_id', '')::uuid,
    settles_debt_id = nullif(item.payload ->> 'settles_debt_id', '')::uuid,
    linked_list_id = nullif(item.payload ->> 'linked_list_id', '')::uuid,
    linked_list_entry_id = nullif(item.payload ->> 'linked_list_entry_id', '')::uuid
  from jsonb_array_elements(coalesce(p_payload -> 'transactions', '[]'::jsonb)) as item(payload)
  where tx.workspace_id = p_workspace_id
    and tx.visibility = 'private'
    and tx.id = (item.payload ->> 'id')::uuid;
-- One refused list value, such as a very long name, must not stop the rest of
-- the book. The exact copy still holds the lists, so save the other rows.
-- Without an exact copy the lists would be lost, so the save fails instead.
exception
  when integrity_constraint_violation or data_exception then
    if (p_payload #> '{meta,savings_planning,exact_copy}') is null then
      raise;
    end if;
    perform public.sync_personal_book_with_plans(p_workspace_id, p_payload);
end;
$$;

revoke all on function public.get_personal_book_phase1(uuid) from public, anon;
revoke all on function public.get_personal_book(uuid) from public, anon;
revoke all on function public.sync_personal_book_with_lists_v2(uuid, jsonb) from public, anon;
grant execute on function public.get_personal_book(uuid) to authenticated;
grant execute on function public.sync_personal_book_with_lists_v2(uuid, jsonb) to authenticated;
