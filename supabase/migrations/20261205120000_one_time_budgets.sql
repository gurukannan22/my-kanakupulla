-- One-time budgets cover a single date range (both days included) and do not
-- repeat. Repeating budgets leave both dates null.
alter table public.budgets
  add column start_date date,
  add column end_date date,
  add constraint budgets_one_time_range check (
    (start_date is null and end_date is null)
    or (start_date is not null and end_date is not null and start_date <= end_date)
  );

grant insert(start_date, end_date), update(start_date, end_date)
  on public.budgets to authenticated;

-- Keep the existing, RLS-protected book operations and extend their payload.
alter function public.get_personal_book(uuid) rename to get_personal_book_goals;
alter function public.sync_personal_book(uuid, jsonb) rename to sync_personal_book_goals;

create function public.get_personal_book(p_workspace_id uuid)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  book jsonb := public.get_personal_book_goals(p_workspace_id);
begin
  return jsonb_set(book, '{budgets}', (
    select coalesce(jsonb_agg(payload || jsonb_build_object(
      'start_date', b.start_date, 'end_date', b.end_date
    ) order by item.position), '[]'::jsonb)
    from jsonb_array_elements(book -> 'budgets') with ordinality as item(payload, position)
    join public.budgets b on b.workspace_id = p_workspace_id
      and coalesce(b.local_id, b.id::text) = item.payload ->> 'id'
  ));
end;
$$;

create function public.sync_personal_book(p_workspace_id uuid, p_payload jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  perform public.sync_personal_book_goals(p_workspace_id, p_payload);

  update public.budgets b
  set start_date = (payload ->> 'start_date')::date,
      end_date = (payload ->> 'end_date')::date
  from jsonb_array_elements(coalesce(p_payload -> 'budgets', '[]'::jsonb)) as item(payload)
  where b.workspace_id = p_workspace_id
    and b.id = (payload ->> 'id')::uuid;
end;
$$;

revoke all on function public.get_personal_book_goals(uuid) from public, anon;
revoke all on function public.sync_personal_book_goals(uuid, jsonb) from public, anon;
revoke all on function public.get_personal_book(uuid) from public, anon;
revoke all on function public.sync_personal_book(uuid, jsonb) from public, anon;
grant execute on function public.get_personal_book(uuid) to authenticated;
grant execute on function public.sync_personal_book(uuid, jsonb) to authenticated;
