-- Phase 1 of KANA-21: unified Lists (`lists` and `list_items`) for personal
-- and Together workspaces, plus personal book sync/read RPC integration.

create table if not exists public.lists (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  owner_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  local_id text,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  type text not null check (type in ('shopping', 'split')),
  visibility text not null check (visibility in ('private', 'together')),
  currency text not null default 'INR' check (char_length(btrim(currency)) between 3 and 8),
  status text not null default 'active' check (status in ('active', 'settled', 'archived')),
  locked_at timestamptz,
  bill_total_paise bigint check (bill_total_paise is null or bill_total_paise >= 0),
  linked_transaction_ids jsonb not null default '[]'::jsonb
    check (jsonb_typeof(linked_transaction_ids) = 'array'),
  migrated_from text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists lists_workspace_id_idx on public.lists (workspace_id);
create index if not exists lists_owner_id_idx on public.lists (owner_id);
create unique index if not exists lists_workspace_migrated_from_idx
  on public.lists (workspace_id, migrated_from)
  where migrated_from is not null;

create table if not exists public.list_items (
  id uuid primary key default gen_random_uuid(),
  list_id uuid not null references public.lists(id) on delete cascade,
  local_id text,
  name text not null check (char_length(btrim(name)) between 1 and 120),
  quantity_milli bigint not null default 1000 check (quantity_milli > 0),
  unit text not null default '' check (char_length(unit) <= 24),
  estimated_paise bigint not null default 0 check (estimated_paise >= 0),
  actual_paise bigint check (actual_paise is null or actual_paise >= 0),
  state text not null default 'pending' check (state in ('pending', 'picked', 'notFound')),
  carried_from_list_id uuid references public.lists(id) on delete set null,
  sort_order integer not null default 0,
  updated_at timestamptz not null default now()
);

create index if not exists list_items_list_id_idx on public.list_items (list_id);
create index if not exists list_items_carried_from_idx
  on public.list_items (carried_from_list_id)
  where carried_from_list_id is not null;

create trigger lists_updated_at before update on public.lists
  for each row execute function private.set_updated_at();
create trigger list_items_updated_at before update on public.list_items
  for each row execute function private.set_updated_at();

alter table public.lists enable row level security;
alter table public.list_items enable row level security;

revoke all on public.lists, public.list_items from public, anon, authenticated;

-- Upserts set every column they send, including keys, so each insertable
-- column also needs UPDATE. RLS still limits which rows can be written.
grant select,
  insert (
    id, workspace_id, local_id, name, type, visibility, currency, status,
    locked_at, bill_total_paise, linked_transaction_ids, migrated_from,
    created_at, updated_at
  ),
  update (
    id, workspace_id, local_id, name, type, visibility, currency, status,
    locked_at, bill_total_paise, linked_transaction_ids, migrated_from,
    created_at, updated_at
  ),
  delete on public.lists to authenticated;

grant select,
  insert (
    id, list_id, local_id, name, quantity_milli, unit, estimated_paise,
    actual_paise, state, carried_from_list_id, sort_order, updated_at
  ),
  update (
    id, list_id, local_id, name, quantity_milli, unit, estimated_paise,
    actual_paise, state, carried_from_list_id, sort_order, updated_at
  ),
  delete on public.list_items to authenticated;

create policy active_lists_workspace on public.lists
  as restrictive for all to authenticated
  using (workspace_id in (select private.my_workspace_ids()))
  with check (workspace_id in (select private.my_workspace_ids()));

create policy manage_lists on public.lists
  for all to authenticated
  using (
    (
      visibility = 'private'
      and owner_id = (select auth.uid())
      and workspace_id in (select private.my_workspace_ids())
    )
    or (
      visibility = 'together'
      and workspace_id = (select private.my_together_workspace_id())
    )
  )
  with check (
    (
      visibility = 'private'
      and owner_id = (select auth.uid())
      and workspace_id in (select private.my_workspace_ids())
    )
    or (
      visibility = 'together'
      and owner_id = (select auth.uid())
      and workspace_id = (select private.my_together_workspace_id())
    )
  );

create policy manage_list_items on public.list_items
  for all to authenticated
  using (
    exists (
      select 1
      from public.lists l
      where l.id = list_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (
          l.visibility = 'together'
          or l.owner_id = (select auth.uid())
        )
    )
  )
  with check (
    exists (
      select 1
      from public.lists l
      where l.id = list_id
        and l.workspace_id in (select private.my_workspace_ids())
        and (
          l.visibility = 'together'
          or l.owner_id = (select auth.uid())
        )
    )
  );

alter function public.get_personal_book(uuid) rename to get_personal_book_before_lists;

create function public.get_personal_book(p_workspace_id uuid)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  book jsonb := public.get_personal_book_before_lists(p_workspace_id);
begin
  return book
    || jsonb_build_object(
      'lists', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', coalesce(l.local_id, l.id::text),
          'name', l.name,
          'type', l.type,
          'visibility', l.visibility,
          'currency', l.currency,
          'status', l.status,
          'locked_at', l.locked_at,
          'bill_total_paise', l.bill_total_paise,
          'linked_transaction_ids', l.linked_transaction_ids,
          'migrated_from', l.migrated_from,
          'created_at', l.created_at,
          'updated_at', l.updated_at
        ) order by l.updated_at desc), '[]'::jsonb)
        from public.lists l
        where l.workspace_id = p_workspace_id
          and l.visibility = 'private'
      ),
      'list_items', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', coalesce(li.local_id, li.id::text),
          'list_id', coalesce(l.local_id, l.id::text),
          'name', li.name,
          'quantity_milli', li.quantity_milli,
          'unit', li.unit,
          'estimated_paise', li.estimated_paise,
          'actual_paise', li.actual_paise,
          'state', li.state,
          'carried_from_list_id', (
            select coalesce(src.local_id, src.id::text)
            from public.lists src
            where src.id = li.carried_from_list_id
          ),
          'sort_order', li.sort_order,
          'updated_at', li.updated_at
        ) order by li.sort_order asc, li.updated_at asc), '[]'::jsonb)
        from public.list_items li
        join public.lists l on l.id = li.list_id
        where l.workspace_id = p_workspace_id
          and l.visibility = 'private'
      )
    );
end;
$$;

create function public.sync_personal_book_with_lists(
  p_workspace_id uuid,
  p_payload jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_list_ids uuid[];
  v_item_ids uuid[];
begin
  perform public.sync_personal_book_with_plans(p_workspace_id, p_payload);

  select coalesce(array_agg((l ->> 'id')::uuid), '{}'::uuid[])
    into v_list_ids
    from jsonb_array_elements(coalesce(p_payload -> 'lists', '[]'::jsonb)) as l;

  delete from public.lists
  where workspace_id = p_workspace_id
    and visibility = 'private'
    and id <> all(v_list_ids);

  insert into public.lists (
    id, workspace_id, local_id, name, type, visibility, currency, status,
    locked_at, bill_total_paise, linked_transaction_ids, migrated_from,
    created_at, updated_at
  )
  select
    (l ->> 'id')::uuid,
    p_workspace_id,
    l ->> 'local_id',
    l ->> 'name',
    l ->> 'type',
    'private',
    coalesce(l ->> 'currency', 'INR'),
    coalesce(l ->> 'status', 'active'),
    (l ->> 'locked_at')::timestamptz,
    (l ->> 'bill_total_paise')::bigint,
    coalesce(l -> 'linked_transaction_ids', '[]'::jsonb),
    l ->> 'migrated_from',
    coalesce((l ->> 'created_at')::timestamptz, now()),
    coalesce((l ->> 'updated_at')::timestamptz, now())
  from jsonb_array_elements(coalesce(p_payload -> 'lists', '[]'::jsonb)) as l
  on conflict (id) do update set
    local_id = excluded.local_id,
    name = excluded.name,
    type = excluded.type,
    currency = excluded.currency,
    status = excluded.status,
    locked_at = excluded.locked_at,
    bill_total_paise = excluded.bill_total_paise,
    linked_transaction_ids = excluded.linked_transaction_ids,
    migrated_from = excluded.migrated_from,
    updated_at = excluded.updated_at;

  select coalesce(array_agg((li ->> 'id')::uuid), '{}'::uuid[])
    into v_item_ids
    from jsonb_array_elements(coalesce(p_payload -> 'list_items', '[]'::jsonb)) as li;

  delete from public.list_items li
  using public.lists l
  where l.id = li.list_id
    and l.workspace_id = p_workspace_id
    and l.visibility = 'private'
    and li.id <> all(v_item_ids);

  insert into public.list_items (
    id, list_id, local_id, name, quantity_milli, unit, estimated_paise,
    actual_paise, state, carried_from_list_id, sort_order, updated_at
  )
  select
    (li ->> 'id')::uuid,
    (li ->> 'list_id')::uuid,
    li ->> 'local_id',
    li ->> 'name',
    coalesce((li ->> 'quantity_milli')::bigint, 1000),
    coalesce(li ->> 'unit', ''),
    coalesce((li ->> 'estimated_paise')::bigint, 0),
    (li ->> 'actual_paise')::bigint,
    coalesce(li ->> 'state', 'pending'),
    nullif(li ->> 'carried_from_list_id', '')::uuid,
    coalesce((li ->> 'sort_order')::integer, 0),
    coalesce((li ->> 'updated_at')::timestamptz, now())
  from jsonb_array_elements(coalesce(p_payload -> 'list_items', '[]'::jsonb)) as li
  on conflict (id) do update set
    local_id = excluded.local_id,
    list_id = excluded.list_id,
    name = excluded.name,
    quantity_milli = excluded.quantity_milli,
    unit = excluded.unit,
    estimated_paise = excluded.estimated_paise,
    actual_paise = excluded.actual_paise,
    state = excluded.state,
    carried_from_list_id = excluded.carried_from_list_id,
    sort_order = excluded.sort_order,
    updated_at = excluded.updated_at;
end;
$$;

revoke all on function public.get_personal_book_before_lists(uuid) from public, anon;
revoke all on function public.get_personal_book(uuid) from public, anon;
revoke all on function public.sync_personal_book_with_lists(uuid, jsonb) from public, anon;
grant execute on function public.get_personal_book(uuid) to authenticated;
grant execute on function public.sync_personal_book_with_lists(uuid, jsonb) to authenticated;
