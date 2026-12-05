-- PesaLog: choose which phone sends the customer SMS (app V9.15.1 + portal V9.12).
-- Run once in the Supabase SQL Editor (Pesalog project). Run it again, in full, even if you already ran the first
-- version: this one replaces the security rules so they work with one login per phone.
-- Safe to run twice. Nothing existing is changed.
begin;

-- Helpers. Phones have their OWN login (a different auth.uid()) but their rows carry the OWNER id, so the rules
-- must go through the same private.pl_owner_default() the other tables use.
grant usage on schema private to authenticated;

-- The devices the caller IS: a phone login -> its linked device; with one shared login (no linked phones) -> all
-- of that owner's devices. The owner/portal login of a locked-down account is no device, so it never sees SMS jobs.
create or replace function private.sms_my_devices() returns setof text
language sql stable security definer set search_path = public, pg_temp as $$
  select pa.device_id::text from public.phone_accounts pa
   where pa.user_id = auth.uid() and not pa.disabled
  union
  select ds.device_id::text from public.device_state ds
   where ds.owner = auth.uid()
     and not exists (select 1 from public.phone_accounts p2 where p2.owner = ds.owner and not p2.disabled)
$$;

-- All devices of the caller's owner (a job may only be addressed to one of them).
create or replace function private.sms_owner_devices() returns setof text
language sql stable security definer set search_path = public, pg_temp as $$
  select ds.device_id::text from public.device_state ds where ds.owner = private.pl_owner_default()
$$;

revoke all on function private.sms_my_devices(), private.sms_owner_devices() from public, anon;
grant execute on function private.sms_my_devices(), private.sms_owner_devices() to authenticated;

-- 1) The setting. One row per owner. The portal (owner login) and the phones write it, every phone reads it.
--    sender_device = '' means "each phone sends its own customer SMS" (the old behaviour).
create table if not exists public.sms_route (
  owner         uuid primary key default private.pl_owner_default(),
  sender_device text        not null default '',
  sender_name   text        not null default '',
  sim           int         not null default 0 check (sim in (0, 1, 2)),      -- 0 = that phone's own SIM setting
  offline_mode  text        not null default 'self' check (offline_mode in ('self', 'wait')),
  wait_min      int         not null default 2  check (wait_min between 1 and 60),
  expire_min    int         not null default 30 check (expire_min between 5 and 1440),
  updated_at    timestamptz not null default now()
);
alter table public.sms_route alter column owner set default private.pl_owner_default();

-- The server stamps the time, so a phone or browser with a wrong clock can never make a change look old.
create or replace function public.sms_route_stamp() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists sms_route_stamp_trg on public.sms_route;
create trigger sms_route_stamp_trg before insert or update on public.sms_route
  for each row execute function public.sms_route_stamp();

alter table public.sms_route enable row level security;
drop policy if exists "own sms_route" on public.sms_route;
create policy "own sms_route" on public.sms_route for all to authenticated
  using (owner = (select private.pl_owner_default()))
  with check (owner = (select private.pl_owner_default()));

-- 2) The hand-off queue: a phone that is not the chosen sender queues the SMS here, the chosen phone sends it.
create table if not exists public.sms_jobs (
  id          uuid        primary key default gen_random_uuid(),
  from_device text        not null,
  to_device   text        not null,
  phone       text        not null default '',
  body        text        not null default '',
  sim         int         not null default 0 check (sim in (0, 1, 2)),
  status      text        not null default 'queued'
              check (status in ('queued', 'running', 'sent', 'failed', 'fallback', 'expired')),
  result      text        not null default '',
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index if not exists sms_jobs_to_status   on public.sms_jobs (to_device, status);
create index if not exists sms_jobs_from_status on public.sms_jobs (from_device, status);

-- The customer number and text are erased by the database the moment a job stops being "queued"
-- (picked up, sent, failed, taken over or expired), whatever the app does.
create or replace function public.sms_jobs_erase() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  if new.status <> 'queued' then
    new.phone := '';
    new.body := '';
  end if;
  return new;
end $$;

drop trigger if exists sms_jobs_erase_trg on public.sms_jobs;
create trigger sms_jobs_erase_trg before update on public.sms_jobs
  for each row execute function public.sms_jobs_erase();

alter table public.sms_jobs enable row level security;

-- A phone sees only jobs that come from or go to ITS device. The portal login never sees them.
drop policy if exists "sms_jobs read" on public.sms_jobs;
create policy "sms_jobs read" on public.sms_jobs for select to authenticated using (
  from_device in (select private.sms_my_devices())
  or to_device in (select private.sms_my_devices())
);

drop policy if exists "sms_jobs insert" on public.sms_jobs;
create policy "sms_jobs insert" on public.sms_jobs for insert to authenticated with check (
  from_device in (select private.sms_my_devices())
  and to_device in (select private.sms_owner_devices())
);

drop policy if exists "sms_jobs update" on public.sms_jobs;
create policy "sms_jobs update" on public.sms_jobs for update to authenticated using (
  from_device in (select private.sms_my_devices())
  or to_device in (select private.sms_my_devices())
) with check (
  from_device in (select private.sms_my_devices())
  or to_device in (select private.sms_my_devices())
);

drop policy if exists "sms_jobs delete" on public.sms_jobs;
create policy "sms_jobs delete" on public.sms_jobs for delete to authenticated using (
  from_device in (select private.sms_my_devices())
);

revoke all on table public.sms_route, public.sms_jobs from anon;
grant select, insert, update, delete on table public.sms_route, public.sms_jobs to authenticated;

commit;
