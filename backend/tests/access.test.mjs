// Who can read and run what: logged-out visitors, customers, café staff, the team. Plus the team's tools.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { freshDb, createUser, addStaff, asUser, rpc, ZERNO, UTRO } from './helpers.mjs';

let db, admin, alia, bek, barista, manager;

beforeEach(async () => {
  db = await freshDb();
  admin = await createUser(db, { name: 'Админ', role: 'admin', email: 'team@example.com' });
  alia = await createUser(db, { name: 'Алия', phone: '77010000001' });
  bek = await createUser(db, { name: 'Бек', email: 'bek@example.com' });
  barista = await createUser(db, { name: 'Данияр', role: 'barista', phone: '77020000002' });
  manager = await createUser(db, { name: 'Айгерим', role: 'manager' });
  await addStaff(db, ZERNO, barista, 'barista');
  await addStaff(db, ZERNO, manager, 'manager');
});

const cup = async (userId, by = barista) =>
  rpc(db, by, 'redeem', { p_code: (await rpc(db, userId, 'issue_qr')).code });

test('before login: plans, cafés and public settings only; no private columns or tables', async () => {
  const plans = (await asUser(db, null, 'select id, title, cups_per_month, price_kzt from plans order by sort')).rows;
  assert.deepEqual(plans.map(p => [p.id, p.cups_per_month, p.price_kzt]),
    [['lite', 8, 9900], ['daily', 30, 24900], ['double', 60, 42900]]);
  const cafes = (await asUser(db, null,
    'select name, rating, opens_hour, closes_hour, description, included_drinks, lat, lng from cafes order by name')).rows;
  assert.equal(cafes.length, 8);
  const lab = cafes.find(c => c.name === 'Лаборатория кофе');
  assert.deepEqual(lab.included_drinks, ['Эспрессо', 'Капучино', 'Флэт уайт', 'Воронка V60']);
  assert.equal(Number(lab.rating), 4.9);
  assert.equal(cafes.find(c => c.name === 'Обжарка').closes_hour, 24);

  await assert.rejects(asUser(db, null, 'select payout_kzt from cafes'), /permission denied/);
  await assert.rejects(asUser(db, alia, 'select payout_kzt from cafes'), /permission denied/);
  for (const table of ['profiles', 'subscriptions', 'payments', 'qr_tokens', 'redemptions', 'partner_ledger', 'payouts']) {
    await assert.rejects(asUser(db, null, `select * from ${table}`), /permission denied/, table);
  }
  await assert.rejects(asUser(db, alia, 'select * from audit_log'), /permission denied/);
  await assert.rejects(asUser(db, alia, 'select * from app_settings'), /permission denied/);
  assert.deepEqual(await rpc(db, null, 'public_settings'), { daily_cup_limit: 2, qr_ttl_seconds: 60, test_purchases: true });
});

test('logged-out visitors can run only public_settings; logged-in users the rest; helpers nobody', async () => {
  const { rows } = await db.query(`
    select p.proname, has_function_privilege('anon', p.oid, 'execute') as anon,
           has_function_privilege('authenticated', p.oid, 'execute') as auth
      from pg_proc p where p.pronamespace = 'public'::regnamespace`);
  assert.deepEqual(rows.filter(r => r.anon).map(r => r.proname), ['public_settings']);
  const internal = rows.filter(r => r.proname.startsWith('_') || r.proname === 'handle_new_user');
  assert.ok(internal.length >= 6);
  assert.deepEqual(internal.filter(r => r.auth), []);
  for (const name of ['redeem', 'issue_qr', 'purchase_subscription', 'delete_account', 'cafe_today', 'admin_overview']) {
    assert.ok(rows.find(r => r.proname === name).auth, name);
  }
  await assert.rejects(rpc(db, null, 'issue_qr'), /permission denied/);
  await assert.rejects(rpc(db, null, 'redeem', { p_code: 'x' }), /permission denied/);
  await assert.rejects(rpc(db, null, 'purchase_subscription', { p_plan_id: 'lite' }), /permission denied/);
  await assert.rejects(rpc(db, null, 'admin_overview'), /permission denied/);
  await assert.rejects(rpc(db, admin, '_nightly_payouts'), /permission denied/);
  await assert.rejects(rpc(db, admin, '_start_subscription', { p_user_id: alia, p_plan_id: 'lite' }), /permission denied/);
});

test('privacy: customers see only their own rows; staff see their café\'s cups; money is for managers', async () => {
  await rpc(db, alia, 'purchase_subscription', { p_plan_id: 'lite' });
  await rpc(db, bek, 'purchase_subscription', { p_plan_id: 'lite' });
  await cup(alia);

  assert.deepEqual((await asUser(db, alia, 'select user_id from subscriptions')).rows, [{ user_id: alia }]);
  assert.equal((await asUser(db, alia, 'select id from payments')).rows.length, 1);
  assert.equal((await asUser(db, bek, 'select id from redemptions')).rows.length, 0);
  assert.equal((await asUser(db, alia, 'select id, cups_left_after, status from redemptions')).rows.length, 1);
  await assert.rejects(asUser(db, alia, 'select payout_kzt from redemptions'), /permission denied/);
  await assert.rejects(asUser(db, alia, 'select barista_id from redemptions'), /permission denied/);
  assert.equal((await asUser(db, barista, 'select id from redemptions')).rows.length, 1);
  assert.equal((await asUser(db, barista, 'select * from partner_ledger')).rows.length, 0);
  assert.equal((await asUser(db, manager, 'select * from partner_ledger')).rows.length, 1);
  assert.equal((await asUser(db, bek, 'select * from profiles')).rows.length, 1, 'only their own profile');
});

test('performance: every link between tables has an index; access rules work out the user once per query', async () => {
  const { rows: fks } = await db.query(`
    select c.conrelid::regclass::text || '.' || c.conname as fk from pg_constraint c
     where c.contype = 'f' and c.connamespace = 'public'::regnamespace
       and not exists (select 1 from pg_index i where i.indrelid = c.conrelid and i.indkey[0] = c.conkey[1])`);
  assert.deepEqual(fks, []);
  const { rows: slow } = await db.query(`
    select tablename || ': ' || policyname as policy from pg_policies
     where schemaname = 'public'
       and regexp_replace(coalesce(qual, '') || ' ' || coalesce(with_check, ''), '\\(\\s*select\\s+(auth\\.uid|is_admin)\\(\\)', '', 'gi')
           ~* '(auth\\.uid|is_admin)\\(\\)'`);
  assert.deepEqual(slow, []);
  const { rows: noRls } = await db.query(`
    select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity`);
  assert.deepEqual(noRls, []);
});

test('every team function refuses customers, baristas and managers', async () => {
  const calls = {
    admin_overview: {}, admin_users: {}, admin_user: { p_user_id: alia }, admin_cafes: {}, admin_audit: {},
    admin_update_profile: { p_user_id: alia, p_full_name: 'X', p_role: 'admin' },
    admin_cancel_subscription: { p_subscription_id: alia },
    admin_adjust_cups: { p_subscription_id: alia, p_delta: 5, p_note: 'x' },
    admin_refund_redemption: { p_redemption_id: alia, p_note: 'x' },
    admin_save_cafe: { p_id: null, p_name: 'X', p_address: 'Y', p_lat: null, p_lng: null, p_payout_kzt: 800,
                       p_opens_hour: 8, p_closes_hour: 20 },
    admin_set_staff: { p_cafe_id: ZERNO, p_login: 'bek@example.com', p_role: 'manager' },
    admin_remove_staff: { p_cafe_id: ZERNO, p_user_id: barista },
    admin_mark_payout_paid: { p_payout_id: alia },
    grant_subscription: { p_user_id: alia, p_plan_id: 'double' },
  };
  for (const who of [alia, barista, manager]) {
    for (const [fn, args] of Object.entries(calls)) {
      await assert.rejects(rpc(db, who, fn, args), /NOT_ADMIN/, fn);
    }
  }
});

test('team: people search by email, name or phone, with plan and café jobs', async () => {
  await rpc(db, alia, 'purchase_subscription', { p_plan_id: 'lite' });
  assert.equal((await rpc(db, admin, 'admin_users', { p_query: 'bek@' }))[0].id, bek);
  assert.equal((await rpc(db, admin, 'admin_users', { p_query: 'алия' }))[0].subscription.cups_left, 8);
  assert.equal((await rpc(db, admin, 'admin_users', { p_query: '7702' }))[0].staff[0].cafe_name, 'Зерно');
  assert.equal((await rpc(db, admin, 'admin_users', { p_query: '%' })).length, 0, 'wildcards are taken literally');
  const one = await rpc(db, admin, 'admin_user', { p_user_id: alia });
  assert.equal(one.payments[0].amount_kzt, 9900);
  await assert.rejects(rpc(db, admin, 'admin_user', { p_user_id: '00000000-0000-4000-8000-000000000000' }), /USER_NOT_FOUND/);
});

test('team: staff added by email or phone can scan; removed staff cannot', async () => {
  await rpc(db, alia, 'purchase_subscription', { p_plan_id: 'lite' });
  assert.equal(await rpc(db, admin, 'admin_set_staff', { p_cafe_id: UTRO, p_login: 'BEK@example.com', p_role: 'barista' }), bek);
  assert.equal(await rpc(db, admin, 'admin_set_staff', { p_cafe_id: UTRO, p_login: '+7 701 000 00 01', p_role: 'manager' }), alia);
  await assert.rejects(rpc(db, admin, 'admin_set_staff', { p_cafe_id: UTRO, p_login: 'nobody@example.com', p_role: 'barista' }), /USER_NOT_FOUND/);
  await assert.rejects(rpc(db, admin, 'admin_set_staff', { p_cafe_id: UTRO, p_login: 'bek@example.com', p_role: 'admin' }), /BAD_REQUEST/);
  assert.equal((await cup(alia, bek)).cups_left, 7);
  await rpc(db, admin, 'admin_remove_staff', { p_cafe_id: UTRO, p_user_id: bek });
  await assert.rejects(cup(alia, bek), /NOT_CAFE_STAFF/);
});

test('team: cups by hand with a note, never below zero; cancelling a plan stops its codes', async () => {
  const sub = await rpc(db, alia, 'purchase_subscription', { p_plan_id: 'lite' });
  assert.equal(await rpc(db, admin, 'admin_adjust_cups', { p_subscription_id: sub.id, p_delta: 2, p_note: 'Подарок' }), 10);
  assert.equal((await rpc(db, alia, 'my_subscription')).cups_total, 10);
  await assert.rejects(rpc(db, admin, 'admin_adjust_cups', { p_subscription_id: sub.id, p_delta: -11, p_note: 'x' }), /CUPS_BELOW_ZERO/);
  await assert.rejects(rpc(db, admin, 'admin_adjust_cups', { p_subscription_id: sub.id, p_delta: 1, p_note: '' }), /NOTE_REQUIRED/);
  const code = (await rpc(db, alia, 'issue_qr')).code;
  await rpc(db, admin, 'admin_cancel_subscription', { p_subscription_id: sub.id });
  await assert.rejects(rpc(db, barista, 'redeem', { p_code: code }), /NO_ACTIVE_SUBSCRIPTION/);
  assert.equal(await rpc(db, alia, 'my_subscription'), null);
  assert.equal((await rpc(db, alia, 'purchase_subscription', { p_plan_id: 'daily' })).cups_left, 30);
});

test('team: cafés created and validated; roles changed, but never their own admin role', async () => {
  const save = args => rpc(db, admin, 'admin_save_cafe', { p_id: null, p_name: 'Новая', p_address: 'ул. Новая, 1',
    p_lat: 43.25, p_lng: 76.95, p_payout_kzt: 800, p_opens_hour: 9, p_closes_hour: 21, ...args });
  const id = await save({ p_included_drinks: ['Капучино'], p_rating: 4.5, p_description: 'Тест' });
  const cafe = (await rpc(db, admin, 'admin_cafes')).find(c => c.id === id);
  assert.deepEqual([cafe.payout_kzt, cafe.opens_hour, cafe.included_drinks, Number(cafe.rating)], [800, 9, ['Капучино'], 4.5]);
  await assert.rejects(save({ p_opens_hour: 9, p_closes_hour: 9 }), /BAD_HOURS/);
  await assert.rejects(save({ p_closes_hour: 25 }), /BAD_HOURS/);
  await assert.rejects(save({ p_payout_kzt: 0 }), /BAD_PAYOUT/);
  await assert.rejects(save({ p_lat: 43.25, p_lng: null }), /BAD_LOCATION/);
  await assert.rejects(save({ p_rating: 6 }), /BAD_REQUEST/);

  await rpc(db, admin, 'admin_update_profile', { p_user_id: bek, p_full_name: ' Бекзат ', p_role: 'admin' });
  assert.equal((await rpc(db, admin, 'admin_user', { p_user_id: bek })).profile.full_name, 'Бекзат');
  await assert.rejects(rpc(db, admin, 'admin_update_profile', { p_user_id: admin, p_full_name: 'А', p_role: 'customer' }), /CANT_DEMOTE_SELF/);
});

test('team: overview counts, and the log names who did what to whom', async () => {
  await rpc(db, alia, 'purchase_subscription', { p_plan_id: 'lite' });
  const { redemption_id } = await cup(alia);
  await cup(alia);
  await rpc(db, admin, 'admin_refund_redemption', { p_redemption_id: redemption_id, p_note: 'Ошибка' });
  const o = await rpc(db, admin, 'admin_overview');
  assert.deepEqual([o.customers, o.active_subscriptions, o.cups_today, o.payments_month_kzt, o.test_purchases],
    [2, 1, 1, 9900, true]);

  await db.query(`insert into audit_log (action, details) values ('odd', '{"user_id": "nope", "cafe_id": 5}')`);
  const log = await rpc(db, admin, 'admin_audit', { p_limit: 10 });
  assert.equal(log[0].action, 'odd');
  const refunded = log.find(e => e.action === 'cup_refunded');
  assert.deepEqual([refunded.actor_name, refunded.person_name, refunded.cafe_name], ['Админ', 'Алия', 'Зерно']);
  const bought = log.find(e => e.action === 'subscription_purchased');
  assert.equal(bought.person_name, 'Алия');
});

test('a name sent with the sign-up lands in the profile; an empty or missing one stays empty', async () => {
  const signUp = async meta => {
    const { rows } = await db.query('insert into auth.users (email, raw_user_meta_data) values ($1, $2) returning id',
      [`x${Math.random()}@example.com`, meta]);
    return (await db.query('select full_name, role from profiles where id = $1', [rows[0].id])).rows[0];
  };
  assert.deepEqual(await signUp({ full_name: '  Алия  ' }), { full_name: 'Алия', role: 'customer' });
  assert.equal((await signUp({ full_name: 'А'.repeat(200) })).full_name.length, 80);
  assert.equal((await signUp({ full_name: '   ' })).full_name, null);
  assert.equal((await signUp(null)).full_name, null);
  assert.equal((await signUp({ role: 'admin' })).role, 'customer', 'metadata cannot set a role');
});
