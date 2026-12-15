begin;
select plan(13);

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
insert into public.items (id, household_id, name) values
  ('00000000-0000-0000-0000-0000000011a1', '00000000-0000-0000-0000-00000000aaaa', 'Milk'),
  ('00000000-0000-0000-0000-0000000011b1', '00000000-0000-0000-0000-00000000bbbb', 'Eggs');
insert into public.grocery_entries (household_id, item_id, ticked) values
  ('00000000-0000-0000-0000-00000000aaaa', '00000000-0000-0000-0000-0000000011a1', true);
insert into public.store_credentials (household_id, store_id, credential) values
  ('00000000-0000-0000-0000-00000000aaaa', 'heb', 'secret');

-- Other Household's owner sees nothing of A
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
select is((select count(*)::int from public.items where household_id = '00000000-0000-0000-0000-00000000aaaa'), 0, 'other household sees no items');
select is((select count(*)::int from public.grocery_entries), 0, 'other household sees no entries');
select is((select count(*)::int from public.households), 1, 'other household sees only its own household');
select throws_ok($$insert into public.items (household_id, name) values ('00000000-0000-0000-0000-00000000aaaa', 'x')$$, '42501', null, 'cannot insert into another household');
select throws_ok($$select * from public.store_credentials$$, '42501', null, 'client cannot read store credentials');

-- Assistant: reads, writes entries, refused Owner-only actions
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
select is((select count(*)::int from public.items), 1, 'assistant reads household rows');
select lives_ok($$insert into public.items (household_id, name) values ('00000000-0000-0000-0000-00000000aaaa', 'Bread')$$, 'assistant can add rows');
select throws_ok($$select public.begin_send()$$, '42501', null, 'assistant cannot Send');
select throws_ok($$select public.done_shopping()$$, '42501', null, 'assistant cannot finish a shop');
select throws_ok($$select public.connect_store('heb', 'x')$$, '42501', null, 'assistant cannot connect the Store');
select throws_ok($$update public.items set deleted_at = now() where name = 'Milk'$$, '42501', null, 'assistant cannot delete');

-- Owner can
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select is(public.done_shopping(), 1, 'owner can finish a shop');
select lives_ok($$update public.items set deleted_at = now() where name = 'Bread'$$, 'owner can delete');

select * from finish();
rollback;
