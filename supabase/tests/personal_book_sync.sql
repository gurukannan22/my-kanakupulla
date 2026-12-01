-- Run only against a disposable migrated database. Uses synthetic users.
begin;
insert into auth.users (id, email, raw_user_meta_data)
values
  ('ab000000-0000-4000-8000-000000000001', 'sync-a@example.test', '{}'),
  ('ab000000-0000-4000-8000-000000000002', 'sync-b@example.test', '{}');
set local role authenticated;
select set_config('request.jwt.claim.sub', 'ab000000-0000-4000-8000-000000000001', true);
do $$
declare
  space uuid := (select id from public.workspaces where owner_id = auth.uid());
  saved jsonb;
  snapshot jsonb := '{
    "meta":{"visible":true},
    "accounts":[
      {"id":"ab100000-0000-4000-8000-000000000001","local_id":"cash","name":"Cash","kind":"asset","icon":"cash"},
      {"id":"ab100000-0000-4000-8000-000000000002","local_id":"expense","name":"Expenses","kind":"expense","icon":"expense"},
      {"id":"ab100000-0000-4000-8000-000000000003","local_id":"income","name":"Income","kind":"income","icon":"income"}],
    "transactions":[
      {"id":"ab200000-0000-4000-8000-000000000001","local_id":"first-expense","title":"Test lunch","occurred_on":"2026-12-01","kind":"expense","status":"verified","postings":[
        {"account_id":"ab100000-0000-4000-8000-000000000001","amount_paise":-12500},
        {"account_id":"ab100000-0000-4000-8000-000000000002","amount_paise":12500}]},
      {"id":"ab200000-0000-4000-8000-000000000002","local_id":"first-income","title":"Test salary","occurred_on":"2026-12-01","kind":"income","status":"verified","postings":[
        {"account_id":"ab100000-0000-4000-8000-000000000001","amount_paise":25000},
        {"account_id":"ab100000-0000-4000-8000-000000000003","amount_paise":-25000}]}]
  }';
begin
  perform public.sync_personal_book(space, snapshot);
  perform public.sync_personal_book(space, jsonb_set(snapshot, '{meta,visible}', 'false'));
  saved := public.get_personal_book(space);
  if saved->'meta'->>'visible' is distinct from 'false'
    or jsonb_array_length(saved->'accounts') <> 1
    or not (saved->'transactions' @> '[{"id":"first-expense","postings":[{"account_id":"cash","amount_paise":-12500}]},{"id":"first-income","postings":[{"account_id":"cash","amount_paise":25000}]}]')
  then
    raise exception 'Personal snapshot did not round-trip';
  end if;
  perform set_config('request.jwt.claim.sub', 'ab000000-0000-4000-8000-000000000002', true);
  if exists (select from public.personal_book_meta where workspace_id = space) then
    raise exception 'Another user saw personal ledger metadata';
  end if;
  begin
    perform public.get_personal_book(space);
    raise exception 'Another user opened the personal ledger';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.sync_personal_book(space, snapshot);
    raise exception 'Another user wrote the personal ledger';
  exception when insufficient_privilege then null;
  end;
end;
$$;
set constraints all immediate;
rollback;
