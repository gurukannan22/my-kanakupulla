-- The hosted fix was recorded before the sync feature's migration version.
-- Fresh installs get the same grant when that migration creates the table.
do $$
begin
  if to_regclass('public.personal_book_meta') is not null then
    grant update (updated_at) on public.personal_book_meta to authenticated;
  end if;
end;
$$;
