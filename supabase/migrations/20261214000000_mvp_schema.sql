-- MVP schema: Household, members with roles, Items, Aliases, Products,
-- Grocery List, synced list runs, settings, device tokens, store credentials.
-- Only features that also exist in self-hosted Supabase (ADR 8).

create extension if not exists pg_cron;

-- ---------------------------------------------------------------- helpers
create type public.member_role as enum ('owner', 'assistant');
create type public.push_state as enum ('pending', 'sent', 'failed');
create type public.source_kind as enum ('recipe', 'reminder', 'cookidoo', 'assistant', 'manual');
create type public.run_status as enum ('running', 'succeeded', 'failed');

create function public.touch_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- ------------------------------------------------------------------ tables
create table public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null default 'Household',
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.household_members (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role public.member_role not null,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index household_members_user_uq on public.household_members (user_id) where deleted_at is null;
create unique index household_members_one_owner_uq on public.household_members (household_id) where role = 'owner' and deleted_at is null;

create function public.is_member(hid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.household_members m
    where m.household_id = hid and m.user_id = auth.uid() and m.deleted_at is null);
$$;

create function public.is_owner(hid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.household_members m
    where m.household_id = hid and m.user_id = auth.uid() and m.role = 'owner' and m.deleted_at is null);
$$;

create function public.my_household_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select m.household_id from public.household_members m
  where m.user_id = auth.uid() and m.deleted_at is null limit 1;
$$;

create table public.products (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  store_id text not null,
  external_id text not null,
  name text not null,
  size text,
  image_url text,
  link text,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index products_store_ext_uq on public.products (household_id, store_id, external_id) where deleted_at is null;

create table public.items (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  name text not null,
  usually_have boolean not null default false,
  product_id uuid references public.products (id) on delete set null,
  last_product_name text,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.aliases (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  item_id uuid not null references public.items (id) on delete cascade,
  phrase text not null, -- normalised: lowercase, trimmed, punctuation stripped, singularised
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index aliases_phrase_uq on public.aliases (household_id, phrase) where deleted_at is null;

create table public.grocery_entries (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  item_id uuid references public.items (id) on delete set null,
  unresolved_text text,
  buy_count int not null default 1 check (buy_count between 1 and 20),
  one_time_product_id uuid references public.products (id) on delete set null,
  unavailable boolean not null default false,
  push_state public.push_state not null default 'pending',
  quantity_last_sent int,
  ticked boolean not null default false,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  check (item_id is not null or unresolved_text is not null)
);
create unique index grocery_entries_item_uq on public.grocery_entries (household_id, item_id) where item_id is not null and deleted_at is null;

create table public.grocery_entry_sources (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  entry_id uuid not null references public.grocery_entries (id) on delete cascade,
  kind public.source_kind not null,
  recipe_id uuid, -- recipes arrive in a later phase
  label text,
  amount_text text,
  external_ref text, -- e.g. reminder calendarItemExternalIdentifier, for de-duplication
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index grocery_entry_sources_ref_uq on public.grocery_entry_sources (household_id, kind, external_ref) where external_ref is not null and deleted_at is null;

create table public.synced_list_runs (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  started_by uuid references auth.users (id) on delete set null,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  status public.run_status not null default 'running',
  taken int not null default 0,
  merged int not null default 0,
  unresolved int not null default 0,
  error text,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.settings (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null unique references public.households (id) on delete cascade,
  synced_list_name text,
  daily_sync_time time not null default '07:00',
  notify_groceries boolean not null default true,
  notify_picks boolean not null default true,
  default_store_id text,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  token text not null,
  environment text not null default 'production' check (environment in ('sandbox', 'production')),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index device_tokens_token_uq on public.device_tokens (token) where deleted_at is null;

-- Never readable by the client: RLS on, no policy, no grants.
create table public.store_credentials (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  store_id text not null,
  credential text not null, -- opaque blob
  expires_at timestamptz,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (household_id, store_id)
);

-- ------------------------------------------- triggers, RLS and privileges
-- Soft-deleting is an Owner action; plain client sessions of other roles are refused.
create function public.guard_soft_delete() returns trigger
language plpgsql security definer set search_path = '' as $$
declare hid uuid;
begin
  if old.deleted_at is null and new.deleted_at is not null and auth.uid() is not null then
    hid := case tg_table_name when 'households' then old.id else old.household_id end;
    if not public.is_owner(hid) then
      raise exception 'only the Owner can delete' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['households','household_members','products','items','aliases',
    'grocery_entries','grocery_entry_sources','synced_list_runs','settings','device_tokens','store_credentials']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create trigger touch_updated_at before update on public.%I for each row execute function public.touch_updated_at()', t);
    execute format('create trigger guard_soft_delete before update on public.%I for each row execute function public.guard_soft_delete()', t);
    execute format('create index %I on public.%I (updated_at)', t || '_updated_at_idx', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;

  foreach t in array array['products','items','aliases','grocery_entries','grocery_entry_sources',
    'synced_list_runs','settings','device_tokens']
  loop
    execute format('grant select, insert, update on public.%I to authenticated', t);
    execute format('create policy member_select on public.%I for select to authenticated using (public.is_member(household_id))', t);
    execute format('create policy member_insert on public.%I for insert to authenticated with check (public.is_member(household_id))', t);
    execute format('create policy member_update on public.%I for update to authenticated using (public.is_member(household_id)) with check (public.is_member(household_id))', t);
  end loop;
end $$;

grant select on public.households, public.household_members to authenticated;
grant update (name) on public.households to authenticated;
create policy member_select on public.households for select to authenticated using (public.is_member(id));
create policy owner_update on public.households for update to authenticated using (public.is_owner(id)) with check (public.is_owner(id));
create policy member_select on public.household_members for select to authenticated using (public.is_member(household_id));

-- ----------------------------------------------------------- functions
-- First sign-in creates the Household with the caller as Owner.
create function public.bootstrap_household(household_name text default 'Household') returns uuid
language plpgsql security definer set search_path = '' as $$
declare hid uuid;
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = '42501'; end if;
  hid := public.my_household_id();
  if hid is not null then return hid; end if;
  insert into public.households (name) values (household_name) returning id into hid;
  insert into public.household_members (household_id, user_id, role) values (hid, auth.uid(), 'owner');
  insert into public.settings (household_id) values (hid);
  return hid;
end $$;

-- Owner-only: connect or reconnect the Store account.
create function public.connect_store(p_store_id text, p_credential text, p_expires_at timestamptz default null) returns void
language plpgsql security definer set search_path = '' as $$
declare hid uuid := public.my_household_id();
begin
  if hid is null or not public.is_owner(hid) then
    raise exception 'only the Owner can connect the Store' using errcode = '42501';
  end if;
  insert into public.store_credentials (household_id, store_id, credential, expires_at)
  values (hid, p_store_id, p_credential, p_expires_at)
  on conflict (household_id, store_id)
  do update set credential = excluded.credential, expires_at = excluded.expires_at, deleted_at = null;
end $$;

-- Owner-only: Send. Returns the entries to place in the cart; the Edge Function does the cart work.
create function public.begin_send() returns setof public.grocery_entries
language plpgsql security definer set search_path = '' as $$
declare hid uuid := public.my_household_id();
begin
  if hid is null or not public.is_owner(hid) then
    raise exception 'only the Owner can Send' using errcode = '42501';
  end if;
  return query select * from public.grocery_entries e
    where e.household_id = hid and e.deleted_at is null and e.push_state in ('pending', 'failed') and e.item_id is not null;
end $$;

-- Owner-only: Done shopping clears ticked and sent entries (soft delete; the cart is untouched).
create function public.done_shopping() returns int
language plpgsql security definer set search_path = '' as $$
declare hid uuid := public.my_household_id(); n int;
begin
  if hid is null or not public.is_owner(hid) then
    raise exception 'only the Owner can finish a shop' using errcode = '42501';
  end if;
  update public.grocery_entries set deleted_at = now()
    where household_id = hid and deleted_at is null and (ticked or push_state = 'sent');
  get diagnostics n = row_count;
  return n;
end $$;

revoke execute on all functions in schema public from public, anon;
grant execute on function public.is_member(uuid), public.is_owner(uuid), public.my_household_id(),
  public.bootstrap_household(text), public.connect_store(text, text, timestamptz),
  public.begin_send(), public.done_shopping() to authenticated;

-- --------------------------------------------------- 30-day soft-delete purge
create function public.purge_soft_deleted() returns void
language plpgsql security definer set search_path = '' as $$
declare t text;
begin
  foreach t in array array['grocery_entry_sources','grocery_entries','aliases','items','products',
    'synced_list_runs','device_tokens','store_credentials','settings','household_members','households']
  loop
    execute format('delete from public.%I where deleted_at < now() - interval ''30 days''', t);
  end loop;
end $$;
revoke execute on function public.purge_soft_deleted() from public, anon, authenticated;

select cron.schedule('purge-soft-deleted', '17 3 * * *', 'select public.purge_soft_deleted()');
