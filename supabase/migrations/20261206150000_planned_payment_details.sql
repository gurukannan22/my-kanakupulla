alter table public.planner_items
  add column payment_details jsonb
  check (payment_details is null or
    (jsonb_typeof(payment_details) = 'object' and pg_column_size(payment_details) <= 1024));

grant update(payment_details) on public.planner_items to authenticated;

alter function public.get_personal_book(uuid) rename to get_personal_book_before_plans;

create function public.get_personal_book(p_workspace_id uuid)
returns jsonb language plpgsql security invoker set search_path = ''
as $$
declare
  book jsonb := public.get_personal_book_before_plans(p_workspace_id);
begin
  return jsonb_set(book, '{planner_items}', (
    select coalesce(jsonb_agg(payload || jsonb_build_object(
      'payment_details', plan.payment_details
    ) order by item.position), '[]'::jsonb)
    from jsonb_array_elements(book -> 'planner_items') with ordinality as item(payload, position)
    join public.planner_items plan on plan.workspace_id = p_workspace_id
      and coalesce(plan.local_id, plan.id::text) = item.payload ->> 'id'
  ));
end;
$$;

create function public.sync_personal_book_with_plans(p_workspace_id uuid, p_payload jsonb)
returns void language plpgsql security invoker set search_path = ''
as $$
begin
  perform public.sync_personal_book_with_savings(p_workspace_id, p_payload);

  update public.planner_items plan
  set payment_details = item.payload -> 'payment_details'
  from jsonb_array_elements(coalesce(p_payload -> 'planner_items', '[]'::jsonb)) as item(payload)
  where plan.workspace_id = p_workspace_id
    and plan.id = (item.payload ->> 'id')::uuid;
end;
$$;

revoke all on function public.get_personal_book_before_plans(uuid) from public, anon;
revoke all on function public.get_personal_book(uuid) from public, anon;
revoke all on function public.sync_personal_book_with_plans(uuid, jsonb) from public, anon;
grant execute on function public.get_personal_book(uuid) to authenticated;
grant execute on function public.sync_personal_book_with_plans(uuid, jsonb) to authenticated;
