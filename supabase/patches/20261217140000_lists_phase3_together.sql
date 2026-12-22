-- Phase 3 of KANA-21: allow either linked Together partner to update or
-- archive shared Together lists (previously restricted by owner_id = auth.uid()
-- in manage_lists WITH CHECK).

drop policy if exists manage_lists on public.lists;

create policy manage_lists on public.lists
  for all to authenticated
  using (
    (
      visibility = 'private'
      and owner_id = (select auth.uid())
      and workspace_id in (select private.my_workspace_ids())
    )
    or (
      visibility = 'together'
      and workspace_id = (select private.my_together_workspace_id())
    )
  )
  with check (
    (
      visibility = 'private'
      and owner_id = (select auth.uid())
      and workspace_id in (select private.my_workspace_ids())
    )
    or (
      visibility = 'together'
      and workspace_id = (select private.my_together_workspace_id())
    )
  );
