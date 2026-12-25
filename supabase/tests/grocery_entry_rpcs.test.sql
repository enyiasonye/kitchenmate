begin;
select plan(23);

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
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000aaaa', 'Milk'),
  ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000aaaa', 'Eggs'),
  ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-00000000aaaa', 'Butter');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select lives_ok($$select public.add_grocery_entries('[
  {"item_id":"00000000-0000-0000-0000-000000000001","count":3,"sources":[{"id":"00000000-0000-0000-0000-0000000000f1","kind":"cookidoo","amount_text":"1 l"}]},
  {"text":" Party hats ","sources":[{"kind":"reminder","external_ref":"r1"}]}]')$$, 'owner adds');
update public.grocery_entries set push_state = 'sent', ticked = true where item_id = '00000000-0000-0000-0000-000000000001';

select public.add_grocery_entries('[{"item_id":"00000000-0000-0000-0000-000000000001","count":2,"sources":[{"id":"00000000-0000-0000-0000-0000000000f1","kind":"cookidoo"}]}]');
select results_eq($$select push_state::text, ticked from public.grocery_entries where item_id = '00000000-0000-0000-0000-000000000001'$$,
  $$values ('sent', true)$$, 'a repeated call changes nothing');
select public.add_grocery_entries('[{"item_id":"00000000-0000-0000-0000-000000000001","count":2,"sources":[{"id":"00000000-0000-0000-0000-0000000000f1","kind":"cookidoo"},{"kind":"manual"}]}]');
select results_eq($$select buy_count, push_state::text, ticked from public.grocery_entries where item_id = '00000000-0000-0000-0000-000000000001'$$,
  $$values (3, 'pending', false)$$, 'one entry per Item: the larger count stays; wanted again after ticking');
select is((select count(*)::int from public.grocery_entry_sources where kind = 'cookidoo'), 1, 'a repeated source is recorded once');

update public.grocery_entries set push_state = 'sent' where item_id = '00000000-0000-0000-0000-000000000001';
select public.add_grocery_entries('[{"item_id":"00000000-0000-0000-0000-000000000001","count":5}]');
select results_eq($$select buy_count, push_state::text from public.grocery_entries where item_id = '00000000-0000-0000-0000-000000000001'$$,
  $$values (5, 'pending')$$, 'a raised count is pending again');

select public.add_grocery_entries('[{"text":"party HATS","count":99,"sources":[{"kind":"reminder","external_ref":"r1"},{"kind":"manual"}]}]');
select results_eq($$select unresolved_text, buy_count from public.grocery_entries where item_id is null$$,
  $$values ('Party hats', 20)$$, 'unresolved text max-merges ignoring case, count capped at 20');
select is((select count(*)::int from public.grocery_entry_sources where external_ref = 'r1'), 1, 'a reminder is recorded once');

select throws_ok($$select public.add_grocery_entries('[{"text":"  "}]')$$, '22023', null, 'blank text is refused');
select throws_ok($$select public.add_grocery_entries('[{"text":"ok"},{"item_id":"00000000-0000-0000-0000-000000000099"}]')$$, 'P0002', null, 'unknown Item is refused');
select is((select count(*)::int from public.grocery_entries where unresolved_text = 'ok'), 0, 'and nothing from that call is kept');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
select throws_ok($$select public.add_grocery_entries('[{"item_id":"00000000-0000-0000-0000-000000000001"}]')$$, 'P0002', null, 'cannot add another household''s Item');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
select lives_ok($$select public.add_grocery_entries('[{"text":"eggs","count":4,"sources":[{"kind":"assistant"}]}]')$$, 'assistant can add');
select throws_ok($$select public.resolve_grocery_entry((select id from public.grocery_entries where unresolved_text = 'eggs'), '00000000-0000-0000-0000-000000000002')$$,
  '42501', null, 'assistant cannot resolve');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select lives_ok($$select public.resolve_grocery_entry((select id from public.grocery_entries where unresolved_text = 'eggs'), '00000000-0000-0000-0000-000000000002')$$, 'owner resolves');
select results_eq($$select unresolved_text, buy_count, push_state::text from public.grocery_entries where item_id = '00000000-0000-0000-0000-000000000002'$$,
  $$values (null::text, 4, 'pending')$$, 'the entry now names the Item');

select public.add_grocery_entries('[{"text":"dairy","count":7,"sources":[{"kind":"manual","label":"typed"}]}]');
create temp table dairy as select id from public.grocery_entries where unresolved_text = 'dairy';
select lives_ok($$select public.resolve_grocery_entry((select id from dairy), '00000000-0000-0000-0000-000000000001')$$, 'resolving onto a listed Item');
select results_eq($$select buy_count from public.grocery_entries where item_id = '00000000-0000-0000-0000-000000000001' and deleted_at is null$$,
  $$values (7)$$, 'max-merges into its entry');
select is((select e.item_id from public.grocery_entry_sources s join public.grocery_entries e on e.id = s.entry_id where s.label = 'typed'),
  '00000000-0000-0000-0000-000000000001'::uuid, 'sources follow');
select isnt((select deleted_at from public.grocery_entries where id = (select id from dairy)), null, 'the unresolved entry is gone');
select lives_ok($$select public.resolve_grocery_entry((select id from dairy), '00000000-0000-0000-0000-000000000001')$$, 'repeating is harmless');

select public.done_shopping();
select is((select count(*)::int from public.grocery_entries where deleted_at is null and push_state = 'sent'), 0, 'done shopping clears sent entries');

-- Confirming a Cookidoo review (#51): max-merges into the listed entry and leaves the Store alone.
select public.add_grocery_entries('[{"item_id":"00000000-0000-0000-0000-000000000003","count":2}]');
update public.grocery_entries set push_state = 'sent', quantity_last_sent = 2
  where item_id = '00000000-0000-0000-0000-000000000003' and deleted_at is null;
select public.add_grocery_entries('[{"item_id":"00000000-0000-0000-0000-000000000003","count":1,"sources":[
  {"id":"00000000-0000-0000-0000-0000000000c1","kind":"cookidoo","amount_text":"2 large"},
  {"id":"00000000-0000-0000-0000-0000000000c2","kind":"cookidoo","amount_text":"1"}]}]');
select results_eq($$select e.buy_count, e.quantity_last_sent, e.push_state::text, count(s.id)::int
    from public.grocery_entries e join public.grocery_entry_sources s on s.entry_id = e.id and s.kind = 'cookidoo'
    where e.item_id = '00000000-0000-0000-0000-000000000003' and e.deleted_at is null group by e.id$$,
  $$values (2, 2, 'sent', 2)$$, 'a smaller Cookidoo count keeps the entry as sent and records each line');
select public.add_grocery_entries('[{"item_id":"00000000-0000-0000-0000-000000000003","count":4,"sources":[{"kind":"cookidoo"}]}]');
select results_eq($$select buy_count, quantity_last_sent, push_state::text from public.grocery_entries
    where item_id = '00000000-0000-0000-0000-000000000003' and deleted_at is null$$,
  $$values (4, 2, 'pending')$$, 'a larger one waits for Send; nothing is sent here');

select * from finish();
rollback;
