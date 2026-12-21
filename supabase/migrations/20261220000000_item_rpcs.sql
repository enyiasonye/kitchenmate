-- Atomic Item actions (#49): merge and delete. Owner-only, like every other delete.

-- Everything that named or listed p_source now names p_target; p_source is soft-deleted.
create function public.merge_items(p_source uuid, p_target uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  hid uuid := public.my_household_id();
  src public.items;
  dst public.items;
  src_entry public.grocery_entries;
  dst_entry public.grocery_entries;
begin
  if hid is null or not public.is_owner(hid) then
    raise exception 'only the Owner can merge Items' using errcode = '42501';
  end if;
  if p_source = p_target then
    raise exception 'cannot merge an Item into itself' using errcode = '22023';
  end if;
  select * into src from public.items where id = p_source and household_id = hid for update;
  if src.deleted_at is not null then return; end if; -- a retry: already merged
  select * into dst from public.items where id = p_target and household_id = hid and deleted_at is null for update;
  if src.id is null or dst.id is null then
    raise exception 'Item not found' using errcode = 'P0002';
  end if;

  update public.aliases set item_id = p_target where item_id = p_source;

  -- The kept Item's own settings win; it only inherits a Product it lacks.
  if dst.product_id is null then
    update public.items
      set product_id = src.product_id, last_product_name = coalesce(dst.last_product_name, src.last_product_name)
      where id = p_target;
  end if;

  -- One live entry per Item: max-merge the two, keeping the kept Item's.
  select * into src_entry from public.grocery_entries where item_id = p_source and deleted_at is null for update;
  select * into dst_entry from public.grocery_entries where item_id = p_target and deleted_at is null for update;
  if src_entry.id is not null and dst_entry.id is not null then
    update public.grocery_entries set
      buy_count = greatest(dst_entry.buy_count, src_entry.buy_count),
      -- A raised count has to be sent again.
      push_state = case when src_entry.buy_count > dst_entry.buy_count then 'pending' else dst_entry.push_state end,
      ticked = dst_entry.ticked and src_entry.ticked,
      one_time_product_id = coalesce(dst_entry.one_time_product_id, src_entry.one_time_product_id),
      -- What was sent counts only if it was the same Product, so it is never added twice.
      quantity_last_sent = case
        when coalesce(src_entry.one_time_product_id, src.product_id)
             is not distinct from coalesce(dst_entry.one_time_product_id, dst.product_id, src.product_id)
        then greatest(dst_entry.quantity_last_sent, src_entry.quantity_last_sent)
        else dst_entry.quantity_last_sent end
      where id = dst_entry.id;
    update public.grocery_entry_sources set entry_id = dst_entry.id where entry_id = src_entry.id;
    update public.grocery_entries set deleted_at = now() where id = src_entry.id;
  end if;
  update public.grocery_entries set item_id = p_target where item_id = p_source;

  update public.items set deleted_at = now() where id = p_source;
end $$;

-- Deleting an Item returns its phrases to unresolved.
create function public.delete_item(p_item uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  hid uuid := public.my_household_id();
  item public.items;
  mine public.grocery_entries;
  same public.grocery_entries;
begin
  if hid is null or not public.is_owner(hid) then
    raise exception 'only the Owner can delete an Item' using errcode = '42501';
  end if;
  select * into item from public.items where id = p_item and household_id = hid for update;
  if item.id is null then
    raise exception 'Item not found' using errcode = 'P0002';
  end if;
  if item.deleted_at is not null then return; end if; -- a retry: already deleted

  update public.aliases set deleted_at = now() where item_id = p_item and deleted_at is null;
  -- One entry per unresolved text: max-merge into one already listed under this name.
  select * into mine from public.grocery_entries where item_id = p_item and deleted_at is null for update;
  select * into same from public.grocery_entries
    where household_id = hid and item_id is null and deleted_at is null
      and lower(unresolved_text) = lower(item.name)
    limit 1 for update;
  if mine.id is not null and same.id is not null then
    update public.grocery_entries set
      buy_count = greatest(same.buy_count, mine.buy_count),
      ticked = same.ticked and mine.ticked
      where id = same.id;
    update public.grocery_entry_sources set entry_id = same.id where entry_id = mine.id;
    update public.grocery_entries set deleted_at = now() where id = mine.id;
  end if;

  -- Deleted entries too: the 30-day purge nulls item_id, which needs unresolved_text to be set.
  update public.grocery_entries
    set item_id = null, unresolved_text = coalesce(unresolved_text, item.name)
    where item_id = p_item;
  update public.items set deleted_at = now() where id = p_item;
end $$;

revoke execute on function public.merge_items(uuid, uuid), public.delete_item(uuid) from public, anon;
grant execute on function public.merge_items(uuid, uuid), public.delete_item(uuid) to authenticated;
