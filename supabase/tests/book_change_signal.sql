-- Run only against a disposable migrated database that has Realtime. Uses
-- synthetic users.
\set ON_ERROR_STOP on
begin;
insert into auth.users (id, email, raw_user_meta_data)
values
  ('ad000000-0000-4000-8000-000000000001', 'signal-a@example.test', '{}'),
  ('ad000000-0000-4000-8000-000000000002', 'signal-b@example.test', '{}');
set local role authenticated;
select set_config('request.jwt.claim.sub', 'ad000000-0000-4000-8000-000000000001', true);
do $$
declare
  space uuid := (select id from public.workspaces where owner_id = auth.uid() and kind = 'personal');
  topic text := 'book:' || auth.uid();
begin
  perform public.sync_personal_book_with_savings(space, '{"meta":{"visible":true,"savings_planning":{"exact_copy":{"mark":"a:1"}}}}');

  perform set_config('realtime.topic', topic, true);
  if (select count(*) from realtime.messages m where m.topic = 'book:' || auth.uid()) <> 1 then
    raise exception 'An upload did not send exactly one message to its owner';
  end if;
  if exists (select from realtime.messages m where m.payload - 'id' <> '{}' or not m.private) then
    raise exception 'The message holds more than a hint, or is not private';
  end if;

  begin
    insert into realtime.messages (topic, extension, event, payload, private)
    values (topic, 'broadcast', 'changed', '{}', true);
    raise exception 'A client sent a message';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub', 'ad000000-0000-4000-8000-000000000002', true);
  if exists (select from realtime.messages) then
    raise exception 'Another user heard about the change';
  end if;
end;
$$;
rollback;
