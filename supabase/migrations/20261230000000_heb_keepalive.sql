-- Store token keep-alive (#43): a lease so only one refresher runs, a refresh log
-- that measures the refresh-token lifetime, and the cron tick that drives it.

create extension if not exists pg_net;

alter table public.store_credentials
  add column chain_started_at timestamptz, -- when the Owner signed in
  add column last_refreshed_at timestamptz, -- when the current refresh token was issued
  add column next_refresh_at timestamptz,
  add column refresh_step int not null default 0, -- position in the growing-gap ladder
  add column refresh_lock_id uuid,
  add column refresh_locked_until timestamptz,
  add column dead_at timestamptz; -- the Store rejected the refresh token

create table public.store_refresh_log (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  store_id text not null,
  attempted_at timestamptz not null default now(),
  ok boolean not null,
  error text, -- a short code, never a response body
  chain_age interval,
  idle_gap interval -- how long the refresh token had gone unused
);
-- Backend only: RLS on, no policy, no grants to the client.
alter table public.store_refresh_log enable row level security;
revoke all on public.store_refresh_log from anon, authenticated;
grant select, insert on public.store_refresh_log to service_role;

create function public.save_store_connection(
  p_store_id text, p_credential text, p_expires_at timestamptz, p_next_refresh_at timestamptz
) returns void
language plpgsql security definer set search_path = '' as $$
declare hid uuid;
begin
  -- V1 has one Household; refuse to guess if that ever changes.
  select h.id into strict hid from public.households h where h.deleted_at is null;
  insert into public.store_credentials as c
    (household_id, store_id, credential, expires_at, chain_started_at, last_refreshed_at, next_refresh_at)
  values (hid, p_store_id, p_credential, p_expires_at, now(), now(), p_next_refresh_at)
  on conflict (household_id, store_id) do update set
    credential = excluded.credential, expires_at = excluded.expires_at,
    chain_started_at = excluded.chain_started_at, last_refreshed_at = excluded.last_refreshed_at,
    next_refresh_at = excluded.next_refresh_at, refresh_step = 0,
    refresh_lock_id = null, refresh_locked_until = null, dead_at = null, deleted_at = null;
end $$;

-- Takes the lease on a due credential. The lease outlives an Edge Function, so two
-- refreshes never overlap and break the token chain. A lease that expired unreleased
-- means an attempt died and may have spent the token, so that is logged.
create function public.claim_store_refresh(p_store_id text)
returns setof public.store_credentials
language plpgsql security definer set search_path = '' as $$
declare c public.store_credentials;
begin
  for c in select * from public.store_credentials
    where store_id = p_store_id and deleted_at is null and dead_at is null
      and next_refresh_at <= now()
      and (refresh_locked_until is null or refresh_locked_until < now())
    for update skip locked
  loop
    if c.refresh_lock_id is not null then
      insert into public.store_refresh_log (household_id, store_id, ok, error, chain_age, idle_gap)
      values (c.household_id, c.store_id, false, 'unfinished', now() - c.chain_started_at, now() - c.last_refreshed_at);
    end if;
    return query update public.store_credentials
      set refresh_lock_id = gen_random_uuid(), refresh_locked_until = now() + interval '10 minutes'
      where id = c.id
      returning *;
  end loop;
end $$;

-- Saves the outcome, logs it and releases the lease. False if the lease was lost.
create function public.finish_store_refresh(
  p_id uuid, p_lock_id uuid, p_ok boolean, p_credential text, p_expires_at timestamptz,
  p_next_refresh_at timestamptz, p_step int default null, p_error text default null,
  p_dead boolean default false
) returns boolean
language plpgsql security definer set search_path = '' as $$
declare c public.store_credentials;
begin
  select * into c from public.store_credentials where id = p_id and refresh_lock_id = p_lock_id for update;
  if not found then return false; end if;

  insert into public.store_refresh_log (household_id, store_id, ok, error, chain_age, idle_gap)
  values (c.household_id, c.store_id, p_ok, p_error, now() - c.chain_started_at, now() - c.last_refreshed_at);

  update public.store_credentials set
    credential = case when p_ok then p_credential else credential end,
    expires_at = case when p_ok then p_expires_at else expires_at end,
    last_refreshed_at = case when p_ok then now() else last_refreshed_at end,
    next_refresh_at = p_next_refresh_at,
    refresh_step = coalesce(p_step, refresh_step),
    dead_at = case when p_dead then now() end,
    refresh_lock_id = null, refresh_locked_until = null
  where id = p_id;
  return true;
end $$;

revoke execute on function
  public.save_store_connection(text, text, timestamptz, timestamptz),
  public.claim_store_refresh(text),
  public.finish_store_refresh(uuid, uuid, boolean, text, timestamptz, timestamptz, int, text, boolean)
  from public, anon, authenticated;
grant execute on function
  public.save_store_connection(text, text, timestamptz, timestamptz),
  public.claim_store_refresh(text),
  public.finish_store_refresh(uuid, uuid, boolean, text, timestamptz, timestamptz, int, text, boolean)
  to service_role;

-- Ticks every 30 minutes; the function decides whether a refresh is due. Does nothing
-- until both Vault secrets exist (docs/agents/heb-keepalive-runbook.md).
select cron.schedule('heb-keepalive', '*/30 * * * *', $cron$
  select net.http_post(
    url := u.decrypted_secret,
    headers := jsonb_build_object('content-type', 'application/json', 'x-cron-secret', s.decrypted_secret),
    body := '{}'::jsonb,
    timeout_milliseconds := 60000)
  from vault.decrypted_secrets u, vault.decrypted_secrets s
  where u.name = 'heb_keepalive_url' and s.name = 'cron_secret'
$cron$);
