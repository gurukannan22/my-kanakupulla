-- Provider directory: banks, lenders, digital gold platforms and cards that
-- people add from "Other" so everyone can pick them. A suggestion stays
-- private to the person who sent it until the app owner approves it in the
-- dashboard (status = 'approved'); clients can only add pending rows.

create table public.provider_directory (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('bank', 'lender', 'digital-gold', 'card')),
  name text not null check (char_length(btrim(name)) between 2 and 80),
  category text check (category is null or char_length(category) <= 60),
  -- For a card, the bank that issues it.
  parent_name text check (parent_name is null or char_length(parent_name) <= 80),
  -- A bare domain such as example.in; the app shows its site icon.
  website text check (
    website is null
    or (char_length(website) <= 253 and website ~ '^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}$')
  ),
  logo_url text check (
    logo_url is null or (logo_url like 'https://%' and char_length(logo_url) <= 500)
  ),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  submitted_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  check (kind <> 'card' or parent_name is not null)
);

-- One approved entry per name, and one suggestion per name from each person.
create unique index provider_directory_approved_name
  on public.provider_directory (kind, lower(btrim(name)))
  where status = 'approved';
create unique index provider_directory_suggested_name
  on public.provider_directory (submitted_by, kind, lower(btrim(name)))
  where status = 'pending';
create index provider_directory_submitted_by
  on public.provider_directory (submitted_by);

alter table public.provider_directory enable row level security;

revoke all on public.provider_directory from anon, authenticated;
grant select (id, kind, name, category, parent_name, website, logo_url, status, submitted_by)
  on public.provider_directory to anon, authenticated;
grant insert (kind, name, category, parent_name, website, logo_url)
  on public.provider_directory to authenticated;

create policy "Anyone reads approved providers" on public.provider_directory
  for select to anon, authenticated
  using (status = 'approved');

create policy "People read their own suggestions" on public.provider_directory
  for select to authenticated
  using (submitted_by = (select auth.uid()));

create policy "Signed-in people suggest providers" on public.provider_directory
  for insert to authenticated
  with check (
    submitted_by = (select auth.uid())
    and status = 'pending'
    and reviewed_at is null
  );

-- No update or delete policies: only the dashboard (service role) reviews.

-- Keep one account from flooding the review queue.
create function public.limit_provider_suggestions()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if (
    select count(*)
    from public.provider_directory
    where submitted_by = new.submitted_by
      and created_at > now() - interval '1 day'
  ) >= 20 then
    raise exception 'Too many suggestions today. Try again tomorrow.'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function public.limit_provider_suggestions() from public, anon, authenticated;

create trigger provider_directory_limit
  before insert on public.provider_directory
  for each row execute function public.limit_provider_suggestions();
