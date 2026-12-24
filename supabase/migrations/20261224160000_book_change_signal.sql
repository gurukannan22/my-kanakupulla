-- Tells an owner's open devices that their book changed, so they fetch it at
-- once. The message is empty and private: only the owner can receive it, and
-- no client can send one. Apps without it find changes at their next check.

create policy "Owner hears about own book changes" on realtime.messages
  for select to authenticated
  using (
    extension = 'broadcast'
    and (select realtime.topic()) = 'book:' || (select auth.uid())::text
  );

create function private.tell_devices_book_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform realtime.send('{}'::jsonb, 'changed', 'book:' || new.owner_id::text, true);
  return null;
exception when others then
  -- A save must never fail because the message could not be sent.
  return null;
end;
$$;

revoke all on function private.tell_devices_book_changed() from public, anon, authenticated;

-- Every upload writes this column last, once, in the same transaction.
create trigger tell_devices_book_changed
  after update of savings_planning on public.personal_book_meta
  for each row execute function private.tell_devices_book_changed();
