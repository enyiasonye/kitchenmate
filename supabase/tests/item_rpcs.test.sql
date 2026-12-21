begin;
select plan(22);

insert into auth.users (id, instance_id, aud, role, email) values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'owner@a.test'),
  ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'asst@a.test'),
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'owner@b.test');
insert into public.households (id, name) values
  ('00000000-0000-0000-0000-00000000aaaa', 'A'), ('00000000-0000-0000-0000-00000000bbbb', 'B');
insert into public.household_members (household_id, user_id, role) values
  ('00000000-0000-0000-0000-00000000aaaa', '00000000-0000-0000-0000-0000000000a1', 'owner'),
  ('00000000-0000-0000-0000-00000000aaaa', '00000000-0000-0000-0000-0000000000a2', 'assistant'),
  ('00000000-0000-0000-0000-00000000bbbb', '00000000-0000-0000-0000-0000000000b1', 'owner');
insert into public.products (id, household_id, store_id, external_id, name) values
  ('00000000-0000-0000-0000-000000000901', '00000000-0000-0000-0000-00000000aaaa', 'heb', '1', 'HEB Milk');
insert into public.items (id, household_id, name, product_id) values
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000aaaa', 'Whole milk', '00000000-0000-0000-0000-000000000901'),
  ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000aaaa', 'Milk', null),
  ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-00000000aaaa', 'Eggs', null),
  ('00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-00000000aaaa', 'Large eggs', null);
insert into public.aliases (household_id, item_id, phrase) values
  ('00000000-0000-0000-0000-00000000aaaa', '00000000-0000-0000-0000-000000000001', 'whole milk'),
  ('00000000-0000-0000-0000-00000000aaaa', '00000000-0000-0000-0000-000000000002', 'milk');
-- Both milks are on the list (to be max-merged); only "Large eggs" of the eggs is.
insert into public.grocery_entries (id, household_id, item_id, buy_count, push_state, ticked) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-00000000aaaa', '00000000-0000-0000-0000-000000000001', 3, 'pending', false),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-00000000aaaa', '00000000-0000-0000-0000-000000000002', 1, 'sent', true),
  ('00000000-0000-0000-0000-0000000000e4', '00000000-0000-0000-0000-00000000aaaa', '00000000-0000-0000-0000-000000000004', 2, 'sent', false);
update public.grocery_entries set quantity_last_sent = 2 where id = '00000000-0000-0000-0000-0000000000e1';
update public.grocery_entries set quantity_last_sent = 1 where id = '00000000-0000-0000-0000-0000000000e2';
insert into public.grocery_entry_sources (household_id, entry_id, kind, label) values
  ('00000000-0000-0000-0000-00000000aaaa', '00000000-0000-0000-0000-0000000000e1', 'manual', 'from whole');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
select throws_ok($$select public.merge_items('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002')$$, '42501', null, 'assistant cannot merge');
select throws_ok($$select public.delete_item('00000000-0000-0000-0000-000000000001')$$, '42501', null, 'assistant cannot delete an Item');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
select throws_ok($$select public.merge_items('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002')$$, 'P0002', null, 'cannot merge another household''s Items');
select throws_ok($$select public.delete_item('00000000-0000-0000-0000-000000000001')$$, 'P0002', null, 'cannot delete another household''s Item');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select throws_ok($$select public.merge_items('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000002')$$, '22023', null, 'cannot merge an Item into itself');
select lives_ok($$select public.merge_items('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002')$$, 'owner merges');
select isnt((select deleted_at from public.items where id = '00000000-0000-0000-0000-000000000001'), null, 'merged Item is deleted');
select is((select count(*)::int from public.aliases where item_id = '00000000-0000-0000-0000-000000000002' and deleted_at is null), 2, 'aliases move to the kept Item');
select is((select product_id from public.items where id = '00000000-0000-0000-0000-000000000002'), '00000000-0000-0000-0000-000000000901'::uuid, 'kept Item without a Product takes the other''s');
select results_eq($$select id, buy_count, push_state::text, ticked from public.grocery_entries where item_id = '00000000-0000-0000-0000-000000000002' and deleted_at is null$$,
  $$values ('00000000-0000-0000-0000-0000000000e2'::uuid, 3, 'pending', false)$$, 'entries max-merge into one, pending again and unticked');
select is((select entry_id from public.grocery_entry_sources where label = 'from whole'), '00000000-0000-0000-0000-0000000000e2'::uuid, 'sources follow');

select is((select quantity_last_sent from public.grocery_entries where id = '00000000-0000-0000-0000-0000000000e2'), 2, 'what was already sent is remembered');
select lives_ok($$select public.merge_items('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002')$$, 'repeating a merge is harmless');

select lives_ok($$select public.merge_items('00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000003')$$, 'merge with one entry');
select results_eq($$select item_id, buy_count, push_state::text from public.grocery_entries where id = '00000000-0000-0000-0000-0000000000e4'$$,
  $$values ('00000000-0000-0000-0000-000000000003'::uuid, 2, 'sent')$$, 'the lone entry is repointed unchanged');

select lives_ok($$select public.delete_item('00000000-0000-0000-0000-000000000002')$$, 'owner deletes an Item');
select is((select count(*)::int from public.aliases where item_id = '00000000-0000-0000-0000-000000000002' and deleted_at is null), 0, 'its phrases are unresolved again');
select results_eq($$select item_id, unresolved_text from public.grocery_entries where id = '00000000-0000-0000-0000-0000000000e2'$$,
  $$values (null::uuid, 'Milk')$$, 'its entry becomes unresolved under its name');
select isnt((select deleted_at from public.items where id = '00000000-0000-0000-0000-000000000002'), null, 'the Item is deleted');

select lives_ok($$select public.delete_item('00000000-0000-0000-0000-000000000002')$$, 'repeating a delete is harmless');
insert into public.grocery_entries (household_id, unresolved_text, buy_count) values ('00000000-0000-0000-0000-00000000aaaa', 'eggs', 5);
select public.delete_item('00000000-0000-0000-0000-000000000003');
select results_eq($$select unresolved_text, buy_count from public.grocery_entries where lower(unresolved_text) = 'eggs' and deleted_at is null$$,
  $$values ('eggs', 5)$$, 'no second entry for the same unresolved text');

reset role;
select lives_ok($$delete from public.items where deleted_at is not null$$, 'the 30-day purge can remove deleted Items');

select * from finish();
rollback;
