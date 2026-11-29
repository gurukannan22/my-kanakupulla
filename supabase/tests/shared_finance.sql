-- Run against a disposable migrated database with auth.users and auth.uid().
begin;
insert into auth.users(id,email,raw_user_meta_data) values
 ('aa000000-0000-4000-8000-000000000001','a@example.test','{}'),
 ('aa000000-0000-4000-8000-000000000002','b@example.test','{}'),
 ('aa000000-0000-4000-8000-000000000003','c@example.test','{}');
set local role authenticated;
select set_config('request.jwt.claim.sub','aa000000-0000-4000-8000-000000000001',true);
insert into public.personal_backups(ciphertext) values ('private example ciphertext');
select public.save_personal_sync(null,'encrypted sample') as original_rev \gset
select public.save_personal_sync(:'original_rev','updated sample');
select public.save_personal_sync(:'original_rev','stale sample') is null as rejected \gset
\if :rejected
\else
\quit 1
\endif
select code as invite from public.create_pairing_invite() \gset
select set_config('request.jwt.claim.sub','aa000000-0000-4000-8000-000000000003',true);
select public.join_couple_limited('XXXXXX') from generate_series(1,5);
select public.join_couple_limited(:'invite') is null as limited \gset
\if :limited
\else
\quit 1
\endif
select set_config('request.jwt.claim.sub','aa000000-0000-4000-8000-000000000002',true);
select public.join_couple_limited(:'invite');
do $$begin if exists(select from public.personal_backups) or exists(select from public.personal_sync) then raise exception 'Other user saw backup'; end if; end$$;
select private.my_together_workspace_id() as space \gset
insert into public.goals(workspace_id,title,target_paise) values (:'space','Holiday',10000) returning id as goal \gset
insert into public.shared_budgets(workspace_id,title,limit_paise) values (:'space','Household',50000);
select set_config('request.jwt.claim.sub','aa000000-0000-4000-8000-000000000001',true);
select public.contribute_shared_goal(:'goal',2500);
insert into public.accounts(workspace_id,name,kind,visibility) values (:'space','Test shared cash','asset','shared') returning id as cash \gset
select id as expense from public.accounts where workspace_id=:'space' and kind='expense' \gset
select public.record_transaction(:'space','Shared lunch','expense',jsonb_build_array(jsonb_build_object('account_id',:'cash','amount_paise',-501),jsonb_build_object('account_id',:'expense','amount_paise',501)),p_visibility=>'shared',p_paid_by=>auth.uid(),p_owner_share_bps=>5000);
do $$
begin
  if has_table_privilege('authenticated', 'public.settlements', 'INSERT') or
     has_function_privilege('anon', 'public.settle_shared(bigint,bigint)', 'EXECUTE') or
     has_function_privilege('anon', 'private.record_shared_settlement(bigint,bigint)', 'EXECUTE') then
    raise exception 'Unexpected settlement write privileges';
  end if;
end;
$$;
select public.settle_shared(250,100);
select public.settle_shared(150,150);
do $$
begin
  if (select count(*) from public.settlements) <> 2 or
     (select sum(amount_paise) from public.settlements) is distinct from 250 or
     exists (select 1 from public.settlements where created_by <> auth.uid() or payee_id <> auth.uid()) then
    raise exception 'Settlement mismatch';
  end if;
end;
$$;
insert into public.shared_month_totals(workspace_id,month_start,income_paise,expense_paise)
values(:'space','2026-11-01',50000,10000);
select public.leave_couple();
do $$begin if exists(select from public.shared_budgets) or exists(select from public.shared_month_totals) or exists(select from public.transactions where title='Shared lunch') then raise exception 'Closed space still accessible'; end if;end$$;
rollback;
