-- PesaLog Cloud V9.06 rollback: puts back the old "owner may do everything" rules (undoes part 2).
begin;
drop policy if exists "owner reads txn_sync" on public.txn_sync;
drop policy if exists "owner reads device_state" on public.device_state;
drop policy if exists "owner reads plans_sync" on public.plans_sync;
drop policy if exists "owner reads remote_jobs" on public.remote_jobs;
drop policy if exists "owner reads commands" on public.commands;
drop policy if exists "owner queues commands" on public.commands;
drop policy if exists "own txn_sync" on public.txn_sync;
create policy "own txn_sync" on public.txn_sync for all to authenticated using ((select auth.uid()) = owner) with check ((select auth.uid()) = owner);
drop policy if exists "own device_state" on public.device_state;
create policy "own device_state" on public.device_state for all to authenticated using ((select auth.uid()) = owner) with check ((select auth.uid()) = owner);
drop policy if exists "own plans_sync" on public.plans_sync;
create policy "own plans_sync" on public.plans_sync for all to authenticated using ((select auth.uid()) = owner) with check ((select auth.uid()) = owner);
drop policy if exists "own remote_jobs" on public.remote_jobs;
create policy "own remote_jobs" on public.remote_jobs for all to authenticated using ((select auth.uid()) = owner) with check ((select auth.uid()) = owner);
drop policy if exists "own commands" on public.commands;
create policy "own commands" on public.commands for all to authenticated using ((select auth.uid()) = owner) with check ((select auth.uid()) = owner);
commit;
