-- PesaLog Cloud V9.06, part 2: lock down.  RUN ONLY AFTER both phones are linked AND logged in with their own login.
-- Afterwards your OWNER login (the portal) can only READ the phone data and QUEUE commands. It can no longer write phone data,
-- so a stolen phone cannot give anyone portal powers, and a stolen owner login cannot change what the phones report.
begin;

do $$
begin
  if exists (select 1 from public.device_state ds where not exists (
        select 1 from public.phone_accounts pa where pa.owner = ds.owner and pa.device_id = ds.device_id and not pa.disabled)) then
    raise exception 'Not every phone is linked yet. Run private.link_phone for each phone first.';
  end if;
  if exists (select 1 from public.phone_accounts pa join auth.users u on u.id = pa.user_id
             where not pa.disabled and u.last_sign_in_at is null) then
    raise exception 'A linked phone login has never signed in. Log that phone in with its own email first.';
  end if;
end $$;

-- Remove the broad "owner may do everything" rules...
drop policy if exists "own txn_sync" on public.txn_sync;
drop policy if exists "own device_state" on public.device_state;
drop policy if exists "own plans_sync" on public.plans_sync;
drop policy if exists "own remote_jobs" on public.remote_jobs;
drop policy if exists "own commands" on public.commands;

-- ...and give the owner login only what the portal needs.
create policy "owner reads txn_sync" on public.txn_sync for select to authenticated using ((select auth.uid()) = owner);
create policy "owner reads device_state" on public.device_state for select to authenticated using ((select auth.uid()) = owner);
create policy "owner reads plans_sync" on public.plans_sync for select to authenticated using ((select auth.uid()) = owner);
create policy "owner reads remote_jobs" on public.remote_jobs for select to authenticated using ((select auth.uid()) = owner);
create policy "owner reads commands" on public.commands for select to authenticated using ((select auth.uid()) = owner);
create policy "owner queues commands" on public.commands for insert to authenticated with check ((select auth.uid()) = owner);

commit;
-- If a portal button stops working after this, run supabase_v9_06c_rollback.sql and tell me which button it was.
