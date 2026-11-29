-- Encrypted personal snapshots. The sync revision prevents stale clients overwriting a newer copy.
create table public.personal_backups (
 owner_id uuid primary key default auth.uid() references public.profiles(id) on delete cascade,
 revision uuid not null default gen_random_uuid(),
 ciphertext text not null check (octet_length(ciphertext) between 1 and 16000000)
);
alter table public.personal_backups enable row level security;
revoke all on public.personal_backups from public, anon, authenticated;
grant select, insert(ciphertext), update(ciphertext,revision), delete on public.personal_backups to authenticated;
create policy own_backup on public.personal_backups for all to authenticated
using (owner_id=(select auth.uid())) with check (owner_id=(select auth.uid()));

create table private.pairing_attempts (
 user_id uuid primary key references public.profiles(id) on delete cascade,
 started_at timestamptz not null,
 attempts int not null
);
revoke all on private.pairing_attempts from public, anon, authenticated;
alter function public.join_with_code(text) set schema private;
revoke all on function private.join_with_code(text) from public, anon, authenticated;

-- Invalid attempts return null so the attempt counter commits even on a bad code.
create function public.join_with_code(p_code text) returns uuid
language plpgsql security definer set search_path='' as $$
declare tries int;
begin
 if auth.uid() is null then raise insufficient_privilege; end if;
 insert into private.pairing_attempts as p values(auth.uid(),now(),1)
 on conflict(user_id) do update set
 attempts=case when p.started_at <= now()-interval '10 minutes' then 1 else least(6,p.attempts+1) end,
 started_at=case when p.started_at <= now()-interval '10 minutes' then now() else p.started_at end
 returning attempts into tries;
 if tries>5 then return null; end if;
 begin
 return private.join_with_code(p_code);
 exception when invalid_parameter_value or no_data_found or raise_exception then return null;
 end;
end $$;
revoke all on function public.join_with_code(text) from public, anon;
grant execute on function public.join_with_code(text) to authenticated;

-- A signed-in client checks this RPC exists before using the rate-limited pairing flow.
create function public.join_couple_limited(p_code text) returns uuid
language sql security invoker set search_path='' as $$select public.join_with_code(p_code)$$;
revoke all on function public.join_couple_limited(text) from public, anon;
grant execute on function public.join_couple_limited(text) to authenticated;


create table public.shared_budgets (
 id uuid primary key default gen_random_uuid(),
 workspace_id uuid not null references public.workspaces(id) on delete cascade,
 title text not null check (length(trim(title)) between 1 and 80),
 limit_paise bigint not null check(limit_paise>0)
);
alter table public.shared_budgets enable row level security;
revoke all on public.shared_budgets from public, anon, authenticated;
grant select,insert(workspace_id,title,limit_paise),update(title,limit_paise),delete on public.shared_budgets to authenticated;
create policy active_members on public.shared_budgets for all to authenticated
using(workspace_id=(select private.my_together_workspace_id()))
with check(workspace_id=(select private.my_together_workspace_id()));

create function public.contribute_shared_goal(p_goal uuid,p_amount bigint) returns void
language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or p_amount<=0 then raise insufficient_privilege; end if;
 update public.goals set saved_paise=saved_paise+p_amount
 where id=p_goal and workspace_id=private.my_together_workspace_id()
 and p_amount<=target_paise-saved_paise;
 if not found then raise exception 'Contribution exceeds remaining target or workspace unavailable'; end if;
end $$;
revoke all on function public.contribute_shared_goal(uuid,bigint) from public,anon;
grant execute on function public.contribute_shared_goal(uuid,bigint) to authenticated;

create function public.settle_shared(p_expected bigint,p_amount bigint) returns void
language plpgsql security invoker set search_path='' as $$
declare w uuid:=private.my_together_workspace_id(); me uuid:=auth.uid(); partner uuid; balance bigint;
begin
 if w is null or p_amount<=0 then raise insufficient_privilege; end if;
 perform pg_advisory_xact_lock(hashtextextended(w::text,0));
 select * into partner from private.my_partner_ids();
 select coalesce(sum(case when paid_by=me then amount else 0 end -
 (case when owner_id=me then owner_amount else amount-owner_amount end)),0) into balance
 from (select t.owner_id,t.paid_by,sum(p.amount_paise) amount,
 round(sum(p.amount_paise)*coalesce(t.owner_share_bps,5000)/10000) owner_amount
 from public.transactions t join public.postings p on p.transaction_id=t.id and p.amount_paise>0
 where t.workspace_id=w and t.visibility='shared' and t.kind='expense' and t.paid_by is not null group by t.id) expenses;
 select balance+coalesce(sum(case when payer_id=me then amount_paise else -amount_paise end),0) into balance
 from public.settlements where workspace_id=w;
 if p_expected<>balance or p_amount>abs(balance) then raise exception 'Balance changed. Refresh and try again'; end if;
 insert into public.settlements(workspace_id,payer_id,payee_id,amount_paise)
 values(w,case when balance<0 then me else partner end,case when balance<0 then partner else me end,p_amount);
end $$;
revoke all on function public.settle_shared(bigint,bigint) from public,anon;
grant execute on function public.settle_shared(bigint,bigint) to authenticated;

create table public.personal_sync (like public.personal_backups including all);
alter table public.personal_sync add foreign key(owner_id) references public.profiles(id) on delete cascade;
alter table public.personal_sync enable row level security;
revoke all on public.personal_sync from public,anon,authenticated;
grant select,insert(ciphertext),update(ciphertext,revision),delete on public.personal_sync to authenticated;
create policy own_sync on public.personal_sync for all to authenticated
using(owner_id=(select auth.uid())) with check(owner_id=(select auth.uid()));

create function public.save_personal_sync(p_expected uuid,p_ciphertext text) returns uuid
language plpgsql security invoker set search_path='' as $$
declare result uuid;
begin
 if p_expected is null then
 insert into public.personal_sync(ciphertext) values(p_ciphertext) on conflict(owner_id) do nothing returning revision into result;
 else
 update public.personal_sync set ciphertext=p_ciphertext,revision=gen_random_uuid()
 where owner_id=auth.uid() and revision=p_expected returning revision into result;
 end if;
 return result;
end $$;
revoke all on function public.save_personal_sync(uuid,text) from public,anon;
grant execute on function public.save_personal_sync(uuid,text) to authenticated;

-- Membership is necessary even for the author once a couple space has closed.
create policy active_account_workspace on public.accounts as restrictive for all to authenticated
using(workspace_id in (select private.my_workspace_ids())) with check(workspace_id in (select private.my_workspace_ids()));
create policy active_transaction_workspace on public.transactions as restrictive for all to authenticated
using(workspace_id in (select private.my_workspace_ids())) with check(workspace_id in (select private.my_workspace_ids()));
create policy active_goal_workspace on public.goals as restrictive for all to authenticated
using(workspace_id in (select private.my_workspace_ids())) with check(workspace_id in (select private.my_workspace_ids()));

create table public.shared_month_totals (
 workspace_id uuid not null references public.workspaces(id) on delete cascade,
 owner_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
 month_start date not null check(extract(day from month_start)=1),
 income_paise bigint not null check(income_paise>=0),
 expense_paise bigint not null,
 primary key(workspace_id,owner_id,month_start)
);
alter table public.shared_month_totals enable row level security;
revoke all on public.shared_month_totals from public,anon,authenticated;
grant select,insert,update(income_paise,expense_paise),delete on public.shared_month_totals to authenticated;
create policy read_shared_totals on public.shared_month_totals for select to authenticated
using(workspace_id=(select private.my_together_workspace_id()));
create policy manage_own_totals on public.shared_month_totals for all to authenticated
using(owner_id=(select auth.uid()) and workspace_id=(select private.my_together_workspace_id()))
with check(owner_id=(select auth.uid()) and workspace_id=(select private.my_together_workspace_id()));
