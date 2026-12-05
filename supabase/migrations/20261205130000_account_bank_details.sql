-- Optional bank details for Bank accounts (bank name, account type, holder,
-- account number, IFSC, branch, UPI ID, customer ID, CRN) so the owner can
-- share them. Stored as one small JSON object; null when not given.
alter table public.accounts
  add column bank_details jsonb,
  add constraint accounts_bank_details_shape check (
    bank_details is null
    or (jsonb_typeof(bank_details) = 'object' and pg_column_size(bank_details) <= 4096)
  );

-- Keep the existing, RLS-protected book operations and extend their payload.
alter function public.get_personal_book(uuid) rename to get_personal_book_budgets;
alter function public.sync_personal_book(uuid, jsonb) rename to sync_personal_book_budgets;

create function public.get_personal_book(p_workspace_id uuid)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  book jsonb := public.get_personal_book_budgets(p_workspace_id);
begin
  return jsonb_set(book, '{accounts}', (
    select coalesce(jsonb_agg(payload || jsonb_build_object(
      'bank_details', a.bank_details
    ) order by item.position), '[]'::jsonb)
    from jsonb_array_elements(book -> 'accounts') with ordinality as item(payload, position)
    join public.accounts a on a.workspace_id = p_workspace_id
      and coalesce(a.local_id, a.id::text) = item.payload ->> 'id'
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
  perform public.sync_personal_book_budgets(p_workspace_id, p_payload);

  update public.accounts a
  set bank_details = case
    when jsonb_typeof(payload -> 'bank_details') = 'object' then payload -> 'bank_details'
    else null
  end
  from jsonb_array_elements(coalesce(p_payload -> 'accounts', '[]'::jsonb)) as item(payload)
  where a.workspace_id = p_workspace_id
    and a.id = (payload ->> 'id')::uuid;
end;
$$;

revoke all on function public.get_personal_book_budgets(uuid) from public, anon;
revoke all on function public.sync_personal_book_budgets(uuid, jsonb) from public, anon;
revoke all on function public.get_personal_book(uuid) from public, anon;
revoke all on function public.sync_personal_book(uuid, jsonb) from public, anon;
grant execute on function public.get_personal_book(uuid) to authenticated;
grant execute on function public.sync_personal_book(uuid, jsonb) to authenticated;
