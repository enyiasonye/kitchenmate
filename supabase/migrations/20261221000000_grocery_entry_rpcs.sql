-- Grocery List (#50): atomic add and resolve, both max-merging; removed-recipe mark for Remove unused.

alter table public.grocery_entry_sources add column recipe_removed boolean not null default false;

-- p_entries: [{item_id | text, count?, sources?: [{id?, kind, label?, amount_text?, external_ref?}]}]
-- One live entry per Item or unresolved text; the larger count wins. Safe to repeat. Never Sends.
create function public.add_grocery_entries(p_entries jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  hid uuid := public.my_household_id();
  wanted jsonb;
  v_item uuid;
  v_text text;
  v_count int;
  entry public.grocery_entries;
begin
  if hid is null then
    raise exception 'not a Household member' using errcode = '42501';
  end if;
  -- One writer at a time per Household, so two adds cannot both insert the same entry.
  perform pg_advisory_xact_lock(hashtextextended(hid::text, 0));

  for wanted in select * from jsonb_array_elements(p_entries) loop
    -- Every source already recorded: a retry, or a reminder taken before. Leave the list alone.
    continue when jsonb_array_length(coalesce(wanted->'sources', '[]')) > 0 and not exists (
      select 1 from jsonb_array_elements(wanted->'sources') s
      where not exists (
        select 1 from public.grocery_entry_sources g
        where g.household_id = hid and (g.id = (s->>'id')::uuid
          or (g.deleted_at is null and g.kind = (s->>'kind')::public.source_kind and g.external_ref = s->>'external_ref'))));

    v_item := (wanted->>'item_id')::uuid;
    v_text := case when v_item is null then nullif(btrim(wanted->>'text'), '') end;
    v_count := least(greatest(coalesce((wanted->>'count')::int, 1), 1), 20);
    if v_item is not null then
      if not exists (select 1 from public.items where id = v_item and household_id = hid and deleted_at is null) then
        raise exception 'Item not found' using errcode = 'P0002';
      end if;
      select * into entry from public.grocery_entries
        where household_id = hid and item_id = v_item and deleted_at is null for update;
    elsif v_text is not null then
      select * into entry from public.grocery_entries
        where household_id = hid and item_id is null and deleted_at is null
          and lower(btrim(unresolved_text)) = lower(v_text)
        limit 1 for update;
    else
      raise exception 'an entry needs an Item or text' using errcode = '22023';
    end if;

    if entry.id is null then
      insert into public.grocery_entries (household_id, item_id, unresolved_text, buy_count)
        values (hid, v_item, v_text, v_count) returning * into entry;
    else
      update public.grocery_entries set
        buy_count = greatest(entry.buy_count, v_count),
        -- A raised count has to be sent again; so does something wanted again after it was ticked off,
        -- or Done shopping would clear it.
        push_state = case when v_count > entry.buy_count or entry.ticked then 'pending' else entry.push_state end,
        ticked = false
        where id = entry.id;
    end if;

    insert into public.grocery_entry_sources (id, household_id, entry_id, kind, label, amount_text, external_ref)
      select coalesce((s->>'id')::uuid, gen_random_uuid()), hid, entry.id, (s->>'kind')::public.source_kind,
        s->>'label', s->>'amount_text', s->>'external_ref'
      from jsonb_array_elements(coalesce(wanted->'sources', '[]')) s
      on conflict do nothing;
  end loop;
end $$;

-- Owner-only, because folding into an existing entry deletes one.
create function public.resolve_grocery_entry(p_entry uuid, p_item uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  hid uuid := public.my_household_id();
  mine public.grocery_entries;
  same public.grocery_entries;
begin
  if hid is null or not public.is_owner(hid) then
    raise exception 'only the Owner can resolve an entry' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(hid::text, 0));
  select * into mine from public.grocery_entries where id = p_entry and household_id = hid for update;
  if mine.id is null or not exists (select 1 from public.items where id = p_item and household_id = hid and deleted_at is null) then
    raise exception 'not found' using errcode = 'P0002';
  end if;
  if mine.deleted_at is not null or mine.item_id = p_item then return; end if; -- a retry

  select * into same from public.grocery_entries
    where household_id = hid and item_id = p_item and deleted_at is null for update;
  if same.id is null then
    -- Anything sent before was some other Item's Product.
    update public.grocery_entries
      set item_id = p_item, unresolved_text = null, push_state = 'pending', quantity_last_sent = null
      where id = mine.id;
  else
    update public.grocery_entries set
      buy_count = greatest(same.buy_count, mine.buy_count),
      push_state = case when mine.buy_count > same.buy_count then 'pending' else same.push_state end,
      ticked = same.ticked and mine.ticked,
      one_time_product_id = coalesce(same.one_time_product_id, mine.one_time_product_id)
      where id = same.id;
    update public.grocery_entry_sources set entry_id = same.id where entry_id = mine.id;
    update public.grocery_entries set deleted_at = now() where id = mine.id;
  end if;
end $$;

revoke execute on function public.add_grocery_entries(jsonb), public.resolve_grocery_entry(uuid, uuid) from public, anon;
grant execute on function public.add_grocery_entries(jsonb), public.resolve_grocery_entry(uuid, uuid) to authenticated;
