-- Run only against a disposable migrated database. Uses synthetic users.
\set ON_ERROR_STOP on
begin;
insert into auth.users (id, email, raw_user_meta_data)
values
  ('ac000000-0000-4000-8000-000000000001', 'lists-a@example.test', '{}'),
  ('ac000000-0000-4000-8000-000000000002', 'lists-b@example.test', '{}'),
  ('ac000000-0000-4000-8000-000000000003', 'lists-c@example.test', '{}');
set local role authenticated;
select set_config('request.jwt.claim.sub', 'ac000000-0000-4000-8000-000000000001', true);

-- Personal book: a save works with no lists, and a full split list survives
-- being saved twice.
do $$
declare
  space uuid := (
    select id from public.workspaces where owner_id = auth.uid() and kind = 'personal'
  );
  saved jsonb;
  book jsonb := '{
    "meta":{"visible":true},
    "accounts":[
      {"id":"ac100000-0000-4000-8000-000000000001","local_id":"cash","name":"Cash","kind":"asset","icon":"cash"},
      {"id":"ac100000-0000-4000-8000-000000000002","local_id":"lent","name":"Lent","kind":"asset","icon":"cash"}],
    "transactions":[
      {"id":"ac200000-0000-4000-8000-000000000001","local_id":"repaid","title":"Repaid","occurred_on":"2026-12-01","kind":"repayment","status":"verified",
       "settles_list_payment_id":"ac700000-0000-4000-8000-000000000001","linked_list_id":"ac300000-0000-4000-8000-000000000001",
       "postings":[
        {"account_id":"ac100000-0000-4000-8000-000000000001","amount_paise":500},
        {"account_id":"ac100000-0000-4000-8000-000000000002","amount_paise":-500}]}]}';
  lists jsonb := '{
    "lists":[{"id":"ac300000-0000-4000-8000-000000000001","local_id":"trip","name":"Trip","type":"split"}],
    "list_items":[{"id":"ac310000-0000-4000-8000-000000000001","list_id":"ac300000-0000-4000-8000-000000000001","local_id":"milk","name":"Milk"}],
    "list_members":[
      {"id":"ac400000-0000-4000-8000-000000000001","list_id":"ac300000-0000-4000-8000-000000000001","local_id":"me","name":"Me","is_me":true},
      {"id":"ac400000-0000-4000-8000-000000000002","list_id":"ac300000-0000-4000-8000-000000000001","local_id":"friend","name":"Friend"}],
    "list_entries":[{"id":"ac500000-0000-4000-8000-000000000001","list_id":"ac300000-0000-4000-8000-000000000001","local_id":"cab","title":"Cab","payer_member_id":"ac400000-0000-4000-8000-000000000001","original_minor":1000,"amount_paise":1000}],
    "list_entry_items":[{"id":"ac600000-0000-4000-8000-000000000001","entry_id":"ac500000-0000-4000-8000-000000000001","local_id":"fare","name":"Fare","amount_paise":1000}],
    "list_entry_shares":[{"entry_id":"ac500000-0000-4000-8000-000000000001","member_id":"ac400000-0000-4000-8000-000000000002","share_paise":500}],
    "list_payments":[{"id":"ac700000-0000-4000-8000-000000000001","list_id":"ac300000-0000-4000-8000-000000000001","local_id":"paid","from_member_id":"ac400000-0000-4000-8000-000000000002","to_member_id":"ac400000-0000-4000-8000-000000000001","amount_paise":500}]}';
begin
  perform public.sync_personal_book_with_lists_v2(space, '{"meta":{"visible":true}}');
  perform public.sync_personal_book_with_lists_v2(space, book || lists);
  perform public.sync_personal_book_with_lists_v2(space, book || lists);
  saved := public.get_personal_book(space);
  if jsonb_array_length(saved->'lists') <> 1
    or jsonb_array_length(saved->'list_items') <> 1
    or jsonb_array_length(saved->'list_members') <> 2
    or jsonb_array_length(saved->'list_entries') <> 1
    or jsonb_array_length(saved->'list_entry_items') <> 1
    or jsonb_array_length(saved->'list_entry_shares') <> 1
    or jsonb_array_length(saved->'list_payments') <> 1
    or not (saved->'transactions' @> '[{"id":"repaid","kind":"repayment","linked_list_id":"trip","settles_list_payment_id":"paid"}]')
  then
    raise exception 'Personal lists did not round-trip';
  end if;

  -- A list value the tables refuse must not stop the rest of the book, as
  -- long as the exact copy keeps the lists.
  lists := jsonb_set(lists, '{lists,0,name}', to_jsonb(repeat('G', 81)));
  book := jsonb_set(book, '{accounts,0,name}', '"Wallet"');
  begin
    perform public.sync_personal_book_with_lists_v2(space, book || lists);
    raise exception 'Lists were dropped without an exact copy';
  exception when check_violation then null;
  end;
  book := jsonb_set(book, '{meta,savings_planning}', '{"exact_copy":{"v":3,"data":"test"}}');
  perform public.sync_personal_book_with_lists_v2(space, book || lists);
  saved := public.get_personal_book(space);
  if not (saved->'accounts' @> '[{"id":"cash","name":"Wallet"}]')
    or saved #>> '{meta,savings_planning,exact_copy,data}' is distinct from 'test'
    or jsonb_array_length(saved->'transactions') <> 1
  then
    raise exception 'A refused list value stopped the rest of the book';
  end if;
end;
$$;

-- Together: write the way the app's upserts do, which set every sent column.
select code as invite from public.create_pairing_invite() \gset
select set_config('request.jwt.claim.sub', 'ac000000-0000-4000-8000-000000000002', true);
select public.join_couple_limited(:'invite');

create function pg_temp.upsert(target text, conflict text, payload jsonb)
returns void language plpgsql as $$
declare
  cols text := (select string_agg(quote_ident(k), ', ') from jsonb_object_keys(payload) k);
  sets text := (
    select string_agg(format('%1$I = excluded.%1$I', k), ', ') from jsonb_object_keys(payload) k
  );
begin
  execute format(
    'insert into public.%1$I (%2$s) select %2$s from jsonb_populate_record(null::public.%1$I, $1)
     on conflict (%3$s) do update set %4$s', target, cols, conflict, sets) using payload;
end;
$$;

create function pg_temp.save_shared_list(title text)
returns void language plpgsql as $$
declare
  space uuid := (select id from public.workspaces where kind = 'together');
  list uuid := 'ad300000-0000-4000-8000-000000000001';
  me uuid := 'ad400000-0000-4000-8000-000000000001';
  partner uuid := 'ad400000-0000-4000-8000-000000000002';
  entry uuid := 'ad500000-0000-4000-8000-000000000001';
begin
  perform pg_temp.upsert('lists', 'id', jsonb_build_object(
    'id', list, 'workspace_id', space, 'local_id', 'shared', 'name', title, 'type', 'split',
    'visibility', 'together', 'currency', 'INR', 'status', 'active', 'locked_at', null,
    'bill_total_paise', null, 'linked_transaction_ids', '[]'::jsonb, 'migrated_from', null,
    'created_at', now(), 'updated_at', now()));
  perform pg_temp.upsert('list_items', 'id', jsonb_build_object(
    'id', 'ad310000-0000-4000-8000-000000000001', 'list_id', list, 'local_id', 'milk', 'name', 'Milk'));
  perform pg_temp.upsert('list_members', 'id', jsonb_build_object('id', me, 'list_id', list, 'local_id', 'me', 'name', 'Me'));
  perform pg_temp.upsert('list_members', 'id', jsonb_build_object('id', partner, 'list_id', list, 'local_id', 'p', 'name', 'Partner'));
  perform pg_temp.upsert('list_entries', 'id', jsonb_build_object(
    'id', entry, 'list_id', list, 'local_id', 'cab', 'title', 'Cab', 'payer_member_id', me,
    'original_minor', 1000, 'amount_paise', 1000));
  perform pg_temp.upsert('list_payments', 'id', jsonb_build_object(
    'id', 'ad700000-0000-4000-8000-000000000001', 'list_id', list, 'local_id', 'paid',
    'from_member_id', partner, 'to_member_id', me, 'amount_paise', 500));
  perform pg_temp.upsert('list_entry_items', 'id', jsonb_build_object(
    'id', 'ad600000-0000-4000-8000-000000000001', 'entry_id', entry, 'local_id', 'fare',
    'name', 'Fare', 'amount_paise', 1000));
  perform pg_temp.upsert('list_entry_shares', 'entry_id, member_id', jsonb_build_object(
    'entry_id', entry, 'member_id', partner, 'share_paise', 500));
end;
$$;

select pg_temp.save_shared_list('Shared trip');
-- The other partner can save the same list again.
select set_config('request.jwt.claim.sub', 'ac000000-0000-4000-8000-000000000001', true);
select pg_temp.save_shared_list('Shared trip renamed');
do $$
begin
  if (select name from public.lists where local_id = 'shared') is distinct from 'Shared trip renamed' then
    raise exception 'A partner could not update the shared list';
  end if;
  -- Updatable keys must not let a row move into someone else's workspace.
  begin
    update public.lists set workspace_id = gen_random_uuid() where local_id = 'shared';
    raise exception 'A list moved to an unknown workspace';
  exception when insufficient_privilege then null;
  end;
end;
$$;

-- Someone outside the couple sees neither the private nor the shared list.
select set_config('request.jwt.claim.sub', 'ac000000-0000-4000-8000-000000000003', true);
do $$
begin
  if exists (select from public.lists) or exists (select from public.list_items)
    or exists (select from public.list_members) or exists (select from public.list_entries)
    or exists (select from public.list_payments)
  then
    raise exception 'An outsider saw a list';
  end if;
  begin
    insert into public.list_items (list_id, name)
    values ('ad300000-0000-4000-8000-000000000001', 'Outsider');
    raise exception 'An outsider wrote to a shared list';
  exception when insufficient_privilege then null;
  end;
end;
$$;
rollback;
