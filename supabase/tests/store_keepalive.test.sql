begin;
select plan(22);

-- save_store_connection needs exactly one Household.
delete from public.households;
insert into public.households (id, name) values ('00000000-0000-0000-0000-00000000aaaa', 'A');
insert into auth.users (id, instance_id, aud, role, email) values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'owner@a.test');
insert into public.household_members (household_id, user_id, role) values
  ('00000000-0000-0000-0000-00000000aaaa', '00000000-0000-0000-0000-0000000000a1', 'owner');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select throws_ok($$select public.save_store_connection('heb', 'blob', null, now())$$, '42501', null, 'the client cannot save a connection');
select throws_ok($$select * from public.claim_store_refresh('heb')$$, '42501', null, 'the client cannot claim a refresh');
select throws_ok($$select public.finish_store_refresh(gen_random_uuid(), gen_random_uuid(), true, 'x', null, now())$$, '42501', null, 'the client cannot finish a refresh');
select throws_ok($$select * from public.store_refresh_log$$, '42501', null, 'the client cannot read the refresh log');

set local role service_role;
select lives_ok($$select public.save_store_connection('heb', 'blob-1', null, now() + interval '12 hours')$$, 'a connection is saved');
select lives_ok($$select * from public.claim_store_refresh('heb')$$, 'the backend can claim');
reset role;
select is((select count(*)::int from public.claim_store_refresh('heb')), 0, 'nothing to claim before it is due');

update public.store_credentials set next_refresh_at = now() - interval '1 minute',
  chain_started_at = now() - interval '30 hours', last_refreshed_at = now() - interval '12 hours';
create temp table claimed as select * from public.claim_store_refresh('heb');
select is((select credential from claimed), 'blob-1', 'a due credential is claimed');
select is((select count(*)::int from public.claim_store_refresh('heb')), 0, 'a second refresher is locked out');

select is((select public.finish_store_refresh(id, gen_random_uuid(), true, 'stolen', null, now()) from claimed), false, 'the wrong lock saves nothing');
select is((select public.finish_store_refresh(id, refresh_lock_id, true, 'blob-2', null, now() + interval '18 hours', 1) from claimed), true, 'the lock holder saves');
select results_eq($$select credential, refresh_step, refresh_lock_id is null from public.store_credentials$$,
  $$values ('blob-2', 1, true)$$, 'the new token is stored and the lock released');
select results_eq($$select ok, chain_age, idle_gap from public.store_refresh_log$$,
  $$values (true, interval '30 hours', interval '12 hours')$$, 'success is logged with chain age and idle gap');

update public.store_credentials set next_refresh_at = now(), refresh_lock_id = gen_random_uuid(), refresh_locked_until = now() - interval '1 second';
create temp table reclaimed as select * from public.claim_store_refresh('heb');
select is((select count(*)::int from reclaimed), 1, 'an expired lock can be taken over');
select is((select count(*)::int from public.store_refresh_log where error = 'unfinished'), 1, 'the abandoned attempt is logged');

select is((select public.finish_store_refresh(id, refresh_lock_id, false, null, null, now() + interval '1 hour', null, 'status 503') from reclaimed), true, 'a transient failure is recorded');
select results_eq($$select credential, refresh_step, dead_at is null from public.store_credentials$$,
  $$values ('blob-2', 1, true)$$, 'a transient failure keeps the token and the step');

update public.store_credentials set next_refresh_at = now();
create temp table dying as select * from public.claim_store_refresh('heb');
select is((select public.finish_store_refresh(id, refresh_lock_id, false, null, null, null, null, 'invalid_grant', true) from dying), true, 'a dead chain is recorded');
update public.store_credentials set next_refresh_at = now();
select is((select count(*)::int from public.claim_store_refresh('heb')), 0, 'a dead chain is never refreshed again');
select is((select count(*)::int from public.store_refresh_log where not ok), 3, 'failures are logged');

select lives_ok($$select public.save_store_connection('heb', 'blob-3', null, now())$$, 'reconnecting');
select results_eq($$select credential, refresh_step, dead_at is null, chain_started_at = now() from public.store_credentials$$,
  $$values ('blob-3', 0, true, true)$$, 'reconnecting starts a new chain');

select * from finish();
rollback;
