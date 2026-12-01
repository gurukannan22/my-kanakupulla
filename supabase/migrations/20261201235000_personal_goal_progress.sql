alter table public.goals
  add column paused boolean not null default false,
  add column reached_at timestamptz;

-- Keep the existing, RLS-protected book operations and extend their payload.
alter function public.get_personal_book(uuid) rename to get_personal_book_base;
alter function public.sync_personal_book(uuid, jsonb) rename to sync_personal_book_base;

create function public.get_personal_book(p_workspace_id uuid)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  book jsonb := public.get_personal_book_base(p_workspace_id);
begin
  return jsonb_set(book, '{goals}', (
    select coalesce(jsonb_agg(payload || jsonb_build_object(
      'paused', g.paused, 'reached_at', g.reached_at
    ) order by item.position), '[]'::jsonb)
    from jsonb_array_elements(book -> 'goals') with ordinality as item(payload, position)
    join public.goals g on g.workspace_id = p_workspace_id
      and coalesce(g.local_id, g.id::text) = item.payload ->> 'id'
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
  perform public.sync_personal_book_base(p_workspace_id, p_payload);

  update public.goals g
  set paused = coalesce((payload ->> 'paused')::boolean, g.paused),
      reached_at = case when payload ? 'reached_at'
        then (payload ->> 'reached_at')::timestamptz else g.reached_at end
  from jsonb_array_elements(coalesce(p_payload -> 'goals', '[]'::jsonb)) as item(payload)
  where g.workspace_id = p_workspace_id
    and g.id = (payload ->> 'id')::uuid
    and (payload ? 'paused' or payload ? 'reached_at');
end;
$$;

revoke all on function public.get_personal_book(uuid) from public, anon;
revoke all on function public.sync_personal_book(uuid, jsonb) from public, anon;
grant execute on function public.get_personal_book(uuid) to authenticated;
grant execute on function public.sync_personal_book(uuid, jsonb) to authenticated;
