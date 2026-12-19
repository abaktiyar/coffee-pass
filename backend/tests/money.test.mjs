// Cafés' money: nightly payouts, refunds after a payout, the manager's totals.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { freshDb, createUser, addStaff, rpc, ZERNO, UTRO } from './helpers.mjs';

let db, admin, alia, bek, barista, manager;

beforeEach(async () => {
  db = await freshDb();
  admin = await createUser(db, { name: 'Админ', role: 'admin' });
  alia = await createUser(db, { name: 'Алия' });
  bek = await createUser(db, { name: 'Бек' });
  barista = await createUser(db, { name: 'Данияр', role: 'barista' });
  manager = await createUser(db, { name: 'Айгерим', role: 'manager' });
  await addStaff(db, ZERNO, barista, 'barista');
  await addStaff(db, ZERNO, manager, 'manager');
  await rpc(db, alia, 'purchase_subscription', { p_plan_id: 'daily' });
  await rpc(db, bek, 'purchase_subscription', { p_plan_id: 'daily' });
});

const cup = async (userId, by = barista) =>
  rpc(db, by, 'redeem', { p_code: (await rpc(db, userId, 'issue_qr')).code });
const refund = id => rpc(db, admin, 'admin_refund_redemption', { p_redemption_id: id, p_note: 'Жалоба принята' });
const nightly = async () => (await db.query('select _nightly_payouts() as n')).rows[0].n;
const open = async () =>
  Number((await db.query('select coalesce(sum(amount_kzt), 0) as s from partner_ledger where payout_id is null')).rows[0].s);
// Moves everything not collected yet (and the cups, for the daily limit) one day back.
const dayPasses = async () => {
  await db.query("update partner_ledger set created_at = created_at - interval '1 day' where payout_id is null");
  await db.query("update redemptions set created_at = created_at - interval '1 day'");
};
const yesterday = async () => (await db.query('select local_day(now()) - 1 as d')).rows[0].d;

test('nightly job: one payout per café, every finished day once, logged, today left alone', async () => {
  await cup(alia);                         // will be 2 days ago (a missed night)
  await dayPasses();
  await cup(bek);                          // yesterday
  const { redemption_id } = await cup(bek); // yesterday, then refunded
  await refund(redemption_id);
  await dayPasses();
  await cup(alia);                         // today: stays for tomorrow night

  assert.equal(await nightly(), 1);
  assert.equal(await nightly(), 0, 'a second run changes nothing');
  const { rows } = await db.query('select cafe_id, period_date, amount_kzt, status from payouts');
  assert.deepEqual(rows, [{ cafe_id: ZERNO, period_date: await yesterday(), amount_kzt: 1600, status: 'pending' }]);
  assert.equal(await open(), 800);
  const log = await db.query("select actor_id, details from audit_log where action = 'payouts_built'");
  assert.deepEqual(log.rows, [{ actor_id: null,
    details: { day: (await yesterday()).toISOString().slice(0, 10), cafes: 1, amount_kzt: 1600 } }]);
});

test('an admin can collect by hand (logged with their name); today cannot be collected', async () => {
  await cup(alia);
  await dayPasses();
  const today = (await db.query('select local_day(now()) as d')).rows[0].d;
  await assert.rejects(rpc(db, admin, 'build_daily_payouts', { p_date: today }), /PAYOUT_DAY_NOT_OVER/);
  await assert.rejects(rpc(db, manager, 'build_daily_payouts', { p_date: await yesterday() }), /NOT_ADMIN/);
  assert.equal(await rpc(db, admin, 'build_daily_payouts', { p_date: await yesterday() }), 1);
  const { rows } = await db.query("select actor_id, details->>'amount_kzt' as amount from audit_log where action = 'payouts_built'");
  assert.deepEqual(rows, [{ actor_id: admin, amount: '800' }]);
});

test('no 0 ₸ or negative payouts: a café is collected only when owed money', async () => {
  const { redemption_id } = await cup(alia);
  await refund(redemption_id);             // +800 then −800
  await dayPasses();
  assert.equal(await nightly(), 0);
  assert.equal((await db.query('select count(*)::int as n from payouts')).rows[0].n, 0);
  assert.equal((await db.query("select count(*)::int as n from audit_log where action = 'payouts_built'")).rows[0].n, 0);
});

test('a cup refunded after the café was paid: the minus carries over and the next cup pays it back', async () => {
  const { redemption_id } = await cup(alia);
  await dayPasses();
  assert.equal(await nightly(), 1);
  const paid = (await db.query('select id from payouts')).rows[0].id;
  await rpc(db, admin, 'admin_mark_payout_paid', { p_payout_id: paid });
  await assert.rejects(rpc(db, admin, 'admin_mark_payout_paid', { p_payout_id: paid }), /PAYOUT_NOT_PENDING/);
  await db.query('update payouts set period_date = period_date - 1'); // an earlier night, so the next gets its own date

  await refund(redemption_id);
  assert.equal(await open(), -800);
  const overview = await rpc(db, admin, 'admin_overview');
  assert.deepEqual([overview.cafes_in_minus, overview.cafes_in_minus_kzt, overview.collectable_kzt], [1, 800, 0]);
  assert.equal((await rpc(db, manager, 'cafe_money', { p_cafe_id: ZERNO })).minus_kzt, 800);

  await dayPasses();
  assert.equal(await nightly(), 0, 'no negative payout, no error');
  await cup(bek);                          // pays the debt back
  await dayPasses();
  assert.equal(await nightly(), 0);
  assert.equal(await open(), 0);
  await cup(bek);                          // only this one is paid out
  await dayPasses();
  assert.equal(await nightly(), 1);
  const { rows } = await db.query("select amount_kzt from payouts where status = 'pending'");
  assert.deepEqual(rows, [{ amount_kzt: 800 }]);
});

test('payouts are collected one run at a time: a lock is held during a run and released after', async () => {
  await cup(alia);
  await dayPasses();
  const held = "select count(*)::int as n from pg_locks where locktype = 'advisory' and objid = hashtext('coffee_pass_build_payouts')::oid";
  await db.exec('begin');
  assert.equal(await nightly(), 1);
  assert.equal((await db.query(held)).rows[0].n, 1);
  await db.exec('commit');
  assert.equal((await db.query(held)).rows[0].n, 0);
});

test('the manager\'s money follows a whole cycle; baristas and customers cannot see it', async () => {
  const money = () => rpc(db, manager, 'cafe_money', { p_cafe_id: ZERNO });
  await cup(alia);
  await cup(bek);
  assert.deepEqual(await money(), { payout_kzt: 800, pending_kzt: 0, today_kzt: 1600, minus_kzt: 0 });
  await dayPasses();
  assert.deepEqual(await money(), { payout_kzt: 800, pending_kzt: 1600, today_kzt: 0, minus_kzt: 0 });
  await nightly();
  assert.equal((await money()).pending_kzt, 1600, 'collected is not yet transferred');
  await rpc(db, admin, 'admin_mark_payout_paid', { p_payout_id: (await db.query('select id from payouts')).rows[0].id });
  assert.equal((await money()).pending_kzt, 0);
  await assert.rejects(rpc(db, barista, 'cafe_money', { p_cafe_id: ZERNO }), /NOT_CAFE_MANAGER/);
  await assert.rejects(rpc(db, alia, 'cafe_money', { p_cafe_id: ZERNO }), /NOT_CAFE_MANAGER/);
  await assert.rejects(rpc(db, manager, 'cafe_money', { p_cafe_id: UTRO }), /NOT_CAFE_MANAGER/);
});

test('a new rate applies to the next cup only', async () => {
  await cup(alia);
  await rpc(db, admin, 'admin_save_cafe', {
    p_id: ZERNO, p_name: 'Зерно', p_address: 'пр. Абая, 44', p_lat: 43.2405, p_lng: 76.937, p_payout_kzt: 900,
    p_opens_hour: 8, p_closes_hour: 22 });
  await cup(bek);
  const { rows } = await db.query('select amount_kzt from partner_ledger order by id');
  assert.deepEqual(rows.map(r => r.amount_kzt), [800, 900]);
});
