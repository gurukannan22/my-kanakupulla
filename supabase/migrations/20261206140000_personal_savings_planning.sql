-- Savings links are private book metadata and use stable local ledger IDs.
alter table public.personal_book_meta
  add column savings_planning jsonb not null default '{}'::jsonb
  check (jsonb_typeof(savings_planning) = 'object');

grant update(savings_planning) on public.personal_book_meta to authenticated;

-- The existing read RPC returns the whole RLS-protected meta row. A distinct
-- write RPC lets an older server report that savings sync is unavailable.
create function public.sync_personal_book_with_savings(p_workspace_id uuid, p_payload jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  perform public.sync_personal_book(p_workspace_id, p_payload);

  if jsonb_typeof(p_payload -> 'meta' -> 'savings_planning') = 'object' then
    update public.personal_book_meta
    set savings_planning = p_payload -> 'meta' -> 'savings_planning'
    where workspace_id = p_workspace_id;
  end if;
end;
$$;

revoke all on function public.sync_personal_book_with_savings(uuid, jsonb) from public, anon;
grant execute on function public.sync_personal_book_with_savings(uuid, jsonb) to authenticated;
