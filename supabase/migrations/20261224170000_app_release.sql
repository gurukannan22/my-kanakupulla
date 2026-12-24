-- App version: one row that tells each phone which release is newest and which
-- is the oldest it may still use. The release workflow writes the newest one
-- through publish_app_release. The owner raises oldest_allowed_code by hand in
-- the dashboard, only when older apps must not be used any more.

create table public.app_release (
  id boolean primary key default true check (id),
  latest_code integer not null check (latest_code > 0),
  latest_name text not null check (latest_name ~ '^[0-9]+\.[0-9]+\.[0-9]+$'),
  oldest_allowed_code integer not null default 1 check (oldest_allowed_code > 0),
  notes text not null default '' check (char_length(notes) <= 2000),
  download_url text not null check (
    download_url like 'https://%' and char_length(download_url) <= 500
  ),
  released_at timestamptz not null default now(),
  -- Nobody can be asked for a version that does not exist yet.
  check (oldest_allowed_code <= latest_code)
);

alter table public.app_release enable row level security;
revoke all on public.app_release from anon, authenticated;
grant select on public.app_release to anon, authenticated;

-- Read before sign-in too, because an app that is too old may not sign in.
create policy "Anyone reads the app version" on public.app_release
  for select to anon, authenticated
  using (true);

-- SHA-256 of the release workflow's token. The token itself is only in GitHub,
-- so the workflow never holds a key that can read anyone's book.
create table private.app_release_key (
  id boolean primary key default true check (id),
  token_sha256 text not null check (token_sha256 ~ '^[0-9a-f]{64}$')
);

alter table private.app_release_key enable row level security;
revoke all on private.app_release_key from public, anon, authenticated;

create function public.publish_app_release(
  p_token text,
  p_code integer,
  p_name text,
  p_notes text,
  p_download_url text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from private.app_release_key
    where token_sha256 = encode(sha256(convert_to(p_token, 'UTF8')), 'hex')
  ) then
    raise exception 'Not allowed to publish a release.' using errcode = '42501';
  end if;

  insert into public.app_release as r (latest_code, latest_name, notes, download_url)
  values (p_code, p_name, p_notes, p_download_url)
  on conflict (id) do update
    set latest_code = excluded.latest_code,
        latest_name = excluded.latest_name,
        notes = excluded.notes,
        download_url = excluded.download_url,
        released_at = now()
    -- The same release may be sent again after a failed run, never an older one.
    where r.latest_code <= excluded.latest_code;

  if not found then
    raise exception 'A newer release is already published.' using errcode = 'P0001';
  end if;
end;
$$;

revoke all on function public.publish_app_release(text, integer, text, text, text)
  from public, anon, authenticated;
grant execute on function public.publish_app_release(text, integer, text, text, text)
  to anon;
