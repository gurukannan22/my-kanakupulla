-- Run only against a disposable migrated database.
\set ON_ERROR_STOP on
begin;
insert into private.app_release_key (token_sha256)
values (encode(sha256(convert_to('test-token', 'UTF8')), 'hex'));

set local role anon;
do $$
declare
  site constant text := 'https://example.test';
begin
  perform public.publish_app_release('test-token', 101, '1.0.1', 'First', site);
  perform public.publish_app_release('test-token', 102, '1.0.2', 'Second', site);
  perform public.publish_app_release('test-token', 102, '1.0.2', 'Second again', site);
  if not exists (
    select 1 from public.app_release
    where latest_code = 102 and latest_name = '1.0.2'
      and oldest_allowed_code = 1 and notes = 'Second again'
  ) then
    raise exception 'The newest release was not saved';
  end if;

  begin
    perform public.publish_app_release('test-token', 101, '1.0.1', '', site);
    raise exception 'An older release replaced a newer one';
  exception when sqlstate 'P0001' then
    if sqlerrm <> 'A newer release is already published.' then raise; end if;
  end;

  begin
    perform public.publish_app_release('wrong', 103, '1.0.3', '', site);
    raise exception 'A wrong token was accepted';
  exception when insufficient_privilege then null;
  end;

  begin
    perform public.publish_app_release(null, 103, '1.0.3', '', site);
    raise exception 'A missing token was accepted';
  exception when insufficient_privilege then null;
  end;

  begin
    update public.app_release set oldest_allowed_code = 102;
    raise exception 'An app could force updates';
  exception when insufficient_privilege then null;
  end;

  begin
    perform 1 from private.app_release_key;
    raise exception 'The key hash was readable';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;

-- The owner's own edit: allowed up to the newest release, never past it. A new
-- release keeps it.
update public.app_release set oldest_allowed_code = 102;
do $$
begin
  begin
    update public.app_release set oldest_allowed_code = 103;
    raise exception 'A version that does not exist was required';
  exception when check_violation then null;
  end;
  perform public.publish_app_release('test-token', 104, '1.0.4', '', 'https://example.test');
  if (select oldest_allowed_code from public.app_release) <> 102 then
    raise exception 'A release changed the oldest allowed version';
  end if;
end;
$$;
rollback;
