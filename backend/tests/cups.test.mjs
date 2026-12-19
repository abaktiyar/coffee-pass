// The customer's side and the till: buying a plan, QR codes, scanning, limits, account deletion.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { freshDb, createUser, addStaff, asUser, rpc, ZERNO, UTRO } from './helpers.mjs';

let db, admin, alia, barista, manager;

beforeEach(async () => {
  db = await freshDb();
  admin = await createUser(db, { name: 'Админ', role: 'admin' });
  alia = await createUser(db, { name: 'Алия', phone: '77010000001' });
  barista = await createUser(db, { name: 'Данияр', role: 'barista' });
  manager = await createUser(db, { name: 'Айгерим', role: 'manager' });
  await addStaff(db, ZERNO, barista, 'barista');
  await addStaff(db, ZERNO, manager, 'manager');
});

const buy = (userId, plan = 'lite') => rpc(db, userId, 'purchase_subscription', { p_plan_id: plan });
const qr = async userId => (await rpc(db, userId, 'issue_qr')).code;
const redeem = (code, by = barista, cafe) => rpc(db, by, 'redeem', cafe ? { p_code: code, p_cafe_id: cafe } : { p_code: code });
const cupsLeft = async userId =>
  (await db.query("select cups_left from subscriptions where user_id = $1 and status = 'active'", [userId])).rows[0].cups_left;
const owedTo = async cafe =>
  Number((await db.query('select coalesce(sum(amount_kzt), 0) as s from partner_ledger where cafe_id = $1', [cafe])).rows[0].s);
// Moves today's cups to yesterday, which frees the daily limit.
const toYesterday = () => db.query("update redemptions set created_at = created_at - interval '1 day'");

test('buying a plan: full cups, a test payment, and the app reads both back', async () => {
  const sub = await buy(alia, 'lite');
  assert.equal(sub.cups_left, 8);
  assert.equal(sub.cups_total, 8);
  assert.deepEqual(sub.plan, { id: 'lite', title: 'Лайт', cups_per_month: 8, price_kzt: 9900 });
  const days = (new Date(sub.ends_at) - new Date(sub.starts_at)) / 86400000;
  assert.equal(Math.round(days), 30);

  assert.deepEqual(await rpc(db, alia, 'my_subscription'), sub);
  const payments = await rpc(db, alia, 'my_payments');
  assert.equal(payments.length, 1);
  assert.deepEqual([payments[0].plan_title, payments[0].amount_kzt, payments[0].provider], ['Лайт', 9900, 'test']);
  const { rows } = await db.query('select delta, reason from credit_ledger');
  assert.deepEqual(rows, [{ delta: 8, reason: 'grant' }]);
});

test('one plan at a time; an unknown plan is refused; no plan means null', async () => {
  assert.equal(await rpc(db, alia, 'my_subscription'), null);
  assert.deepEqual(await rpc(db, alia, 'my_payments'), []);
  await assert.rejects(buy(alia, 'gold'), /PLAN_NOT_FOUND/);
  await buy(alia);
  await assert.rejects(buy(alia, 'daily'), /ALREADY_SUBSCRIBED/);
  assert.equal((await rpc(db, alia, 'my_payments')).length, 1, 'the refused purchase recorded nothing');
});

test('a plan that has run out of days can be bought again', async () => {
  await buy(alia);
  await db.query("update subscriptions set ends_at = now() - interval '1 minute'");
  assert.equal(await rpc(db, alia, 'my_subscription'), null);
  await assert.rejects(qr(alia), /NO_ACTIVE_SUBSCRIPTION/);
  const again = await buy(alia, 'daily');
  assert.equal(again.cups_left, 30);
  const { rows } = await db.query('select status from subscriptions order by created_at');
  assert.deepEqual(rows.map(r => r.status), ['expired', 'active']);
});

test('with test purchases switched off, buying is refused and nothing is recorded', async () => {
  await db.query("update app_settings set value = 'false' where key = 'test_purchases'");
  await assert.rejects(buy(alia), /PAYMENTS_NOT_AVAILABLE/);
  assert.equal((await db.query('select count(*)::int as n from subscriptions')).rows[0].n, 0);
  assert.equal((await rpc(db, null, 'public_settings')).test_purchases, false);
  // The team can still give a plan by hand, without a payment.
  await rpc(db, admin, 'grant_subscription', { p_user_id: alia, p_plan_id: 'lite' });
  assert.equal(await cupsLeft(alia), 8);
  assert.deepEqual(await rpc(db, alia, 'my_payments'), []);
});

test('no QR without a plan', async () => {
  await assert.rejects(qr(alia), /NO_ACTIVE_SUBSCRIPTION/);
});

test('the QR keeps the format the partner app reads, and lives 60 seconds', async () => {
  const sub = await buy(alia);
  const issued = await rpc(db, alia, 'issue_qr');
  const parts = issued.code.split(':');
  assert.equal(parts.length, 4);
  assert.deepEqual(parts.slice(0, 3), ['coffeepass', 'v1', sub.id]);
  assert.match(parts[3], /^[0-9a-f]{64}$/);
  assert.equal(issued.subscription_id, sub.id);
  assert.equal(issued.seconds_left, 60);
  assert.notEqual(await qr(alia), issued.code, 'every code is new');
});

test('full scan: one cup taken, the café owed 800 ₸, the barista sees name, plan and cups', async () => {
  await buy(alia);
  const result = await redeem(await qr(alia));
  assert.equal(result.customer_name, 'Алия');
  assert.equal(result.plan_title, 'Лайт');
  assert.equal(result.cups_left, 7);
  assert.equal(result.cups_total, 8);
  assert.equal(result.first_visit, true);
  assert.equal(result.cafe_id, ZERNO);
  assert.equal(result.payout_kzt, undefined, 'the rate per cup is private: the barista is not told');
  assert.equal(await cupsLeft(alia), 7);
  assert.equal(await owedTo(ZERNO), 800);
  assert.equal((await rpc(db, alia, 'my_subscription')).cups_left, 7);

  const ledger = await db.query('select delta, reason from credit_ledger order by id');
  assert.deepEqual(ledger.rows, [{ delta: 8, reason: 'grant' }, { delta: -1, reason: 'redeem' }]);
  assert.equal((await redeem(await qr(alia))).first_visit, false);
});

test('a manager scanning gets the rate back; a customer without a name shows as Гость', async () => {
  const bek = await createUser(db, {});
  await buy(bek);
  const result = await redeem(await qr(bek), manager);
  assert.equal(result.payout_kzt, 800);
  assert.equal(result.customer_name, 'Гость');
});

test('the same QR cannot be used twice', async () => {
  await buy(alia);
  const code = await qr(alia);
  await redeem(code);
  await assert.rejects(redeem(code), /QR_USED/);
  assert.equal(await cupsLeft(alia), 7);
});

test('an expired QR, an unknown one and a made-up one are refused', async () => {
  const sub = await buy(alia);
  const code = await qr(alia);
  await db.query("update qr_tokens set expires_at = now() - interval '1 second'");
  await assert.rejects(redeem(code), /QR_EXPIRED/);
  await assert.rejects(redeem('not-a-real-code'), /QR_NOT_FOUND/);
  await assert.rejects(redeem(`coffeepass:v1:${sub.id}:abc`), /QR_NOT_FOUND/, 'the old in-app sample codes do not work');
  await assert.rejects(redeem(null), /QR_NOT_FOUND/);
  assert.equal(await cupsLeft(alia), 8);
});

test('spaces or a line break around a scanned code do not matter', async () => {
  await buy(alia);
  assert.equal((await redeem(` ${await qr(alia)}\n`)).cups_left, 7);
});

test('only staff can scan, and only for their own café', async () => {
  await buy(alia);
  const stranger = await createUser(db, { name: 'Чужой' });
  await assert.rejects(redeem(await qr(alia), stranger), /NOT_CAFE_STAFF/);
  await assert.rejects(redeem(await qr(alia), alia), /NOT_CAFE_STAFF/);
  await assert.rejects(redeem(await qr(alia), barista, UTRO), /NOT_CAFE_STAFF/);
  assert.equal(await cupsLeft(alia), 8);
});

test('someone on two cafés\' teams must say which café; with it, the cup goes to that café', async () => {
  await buy(alia);
  await addStaff(db, UTRO, barista, 'barista');
  await assert.rejects(redeem(await qr(alia)), /CAFE_REQUIRED/);
  await assert.rejects(rpc(db, barista, 'cafe_today'), /CAFE_REQUIRED/);
  await redeem(await qr(alia), barista, UTRO);
  assert.equal(await owedTo(UTRO), 800);
  assert.equal(await owedTo(ZERNO), 0);
  assert.equal((await rpc(db, barista, 'my_cafes')).length, 2);
});

test('daily limit: at most 2 cups a day across all cafés', async () => {
  await buy(alia);
  const barista2 = await createUser(db, { name: 'Ерлан' });
  await addStaff(db, UTRO, barista2);
  const [a, b, c] = [await qr(alia), await qr(alia), await qr(alia)];
  await redeem(a);
  await redeem(b, barista2);
  await assert.rejects(redeem(c), /DAILY_LIMIT/, 'a code made earlier is refused at the till');
  await assert.rejects(qr(alia), /DAILY_LIMIT/, 'and the app gets no new code');
  assert.equal(await cupsLeft(alia), 6);
  await toYesterday();
  assert.equal((await redeem(await qr(alia))).cups_left, 5, 'a new day, new cups');
});

test('cups before Almaty midnight do not count toward today', async () => {
  await buy(alia);
  await redeem(await qr(alia));
  await redeem(await qr(alia));
  // 23:59 yesterday in Almaty is still today in UTC for most of the morning, but must not count.
  await db.query(`update redemptions set created_at =
    ((local_day(now()) - 1)::timestamp + interval '23 hours 59 minutes') at time zone 'Asia/Almaty'`);
  assert.equal((await redeem(await qr(alia))).cups_left, 5);
});

test('no cups left: no code from the app, and a code made earlier is refused', async () => {
  await buy(alia);
  const earlier = await qr(alia);
  await db.query('update subscriptions set cups_left = 0');
  await assert.rejects(redeem(earlier), /NO_CUPS_LEFT/);
  await assert.rejects(qr(alia), /NO_CUPS_LEFT/);
});

test('the last cup of the month: 0 left after it', async () => {
  await buy(alia);
  await db.query('update subscriptions set cups_left = 1');
  assert.equal((await redeem(await qr(alia))).cups_left, 0);
  await assert.rejects(qr(alia), /NO_CUPS_LEFT/);
});

test('a code from a plan that ended or was cancelled is refused', async () => {
  await buy(alia);
  const code = await qr(alia);
  await db.query("update subscriptions set status = 'cancelled'");
  await assert.rejects(redeem(code), /NO_ACTIVE_SUBSCRIPTION/);
});

test('a paused café refuses scans until it resumes', async () => {
  await buy(alia);
  await rpc(db, barista, 'set_cafe_accepting', { p_cafe_id: ZERNO, p_accepting: false });
  const code = await qr(alia);
  await assert.rejects(redeem(code), /CAFE_PAUSED/);
  assert.equal((await rpc(db, barista, 'my_cafes'))[0].accepting, false);
  await rpc(db, barista, 'set_cafe_accepting', { p_cafe_id: ZERNO, p_accepting: true });
  assert.equal((await redeem(code)).cups_left, 7);
  await assert.rejects(rpc(db, alia, 'set_cafe_accepting', { p_cafe_id: ZERNO, p_accepting: false }), /NOT_CAFE_STAFF/);
});

test('the app asks the server whether its code was used (no phone clock involved)', async () => {
  await buy(alia);
  const { code } = await rpc(db, alia, 'issue_qr');
  let s = await rpc(db, alia, 'qr_status', { p_code: code });
  assert.equal(s.used, false);
  assert.ok(s.seconds_left > 55 && s.seconds_left <= 60);
  const { redemption_id } = await redeem(code);
  s = await rpc(db, alia, 'qr_status', { p_code: code });
  assert.equal(s.used, true);
  assert.equal(s.redemption_id, redemption_id);
  const bek = await createUser(db, { name: 'Бек' });
  await assert.rejects(rpc(db, bek, 'qr_status', { p_code: code }), /QR_NOT_FOUND/, 'only the owner may ask');
});

test('the partner app: its café, and today\'s cups newest first with name, plan and cups left', async () => {
  const bek = await createUser(db, { name: 'Бек' });
  await buy(alia, 'lite');
  await buy(bek, 'daily');
  await redeem(await qr(alia));
  await toYesterday();                                   // yesterday's cup is not in today's list
  await redeem(await qr(alia));
  await redeem(await qr(bek), manager);

  assert.deepEqual(await rpc(db, barista, 'my_cafes'),
    [{ id: ZERNO, name: 'Зерно', address: 'пр. Абая, 44', accepting: true, role: 'barista' }]);
  const today = await rpc(db, barista, 'cafe_today');
  assert.deepEqual(today.map(r => [r.customer_name, r.plan_title, r.cups_left, r.cups_total, r.status]), [
    ['Бек', 'Каждый день', 29, 30, 'confirmed'],
    ['Алия', 'Лайт', 6, 8, 'confirmed'],
  ]);
  assert.deepEqual(await rpc(db, alia, 'my_cafes'), []);
  await assert.rejects(rpc(db, alia, 'cafe_today'), /NOT_CAFE_STAFF/);
  await assert.rejects(rpc(db, barista, 'cafe_today', { p_cafe_id: UTRO }), /NOT_CAFE_STAFF/);
  assert.equal((await rpc(db, admin, 'cafe_today', { p_cafe_id: ZERNO })).length, 2, 'the team can look at any café');
});

test('deleting an account: login, name and phone go; the cafés\' cups and the payments stay, anonymous', async () => {
  const sub = await buy(alia);
  await redeem(await qr(alia));
  const unused = await qr(alia);
  await rpc(db, alia, 'delete_account');

  assert.equal((await db.query('select count(*)::int as n from auth.users where id = $1', [alia])).rows[0].n, 0);
  assert.equal((await db.query('select count(*)::int as n from profiles where id = $1', [alia])).rows[0].n, 0);
  const s = (await db.query('select user_id, status from subscriptions where id = $1', [sub.id])).rows[0];
  assert.deepEqual(s, { user_id: null, status: 'cancelled' });
  const r = (await db.query('select user_id, cafe_id from redemptions')).rows[0];
  assert.deepEqual(r, { user_id: null, cafe_id: ZERNO });
  assert.equal(await owedTo(ZERNO), 800, 'the café is still paid for the cup it served');
  assert.equal((await db.query('select user_id from payments')).rows[0].user_id, null);
  await assert.rejects(redeem(unused), /QR_NOT_FOUND/, 'a code still on screen is dead');
  const today = await rpc(db, barista, 'cafe_today');
  assert.equal(today[0].customer_name, 'Гость');
});

test('a barista can delete their account; an admin cannot (another admin removes the role first)', async () => {
  await rpc(db, barista, 'delete_account');
  assert.equal((await db.query('select count(*)::int as n from cafe_staff')).rows[0].n, 1);
  await assert.rejects(rpc(db, admin, 'delete_account'), /ADMIN_CANNOT_DELETE/);
});

test('a refunded cup comes back but still counts toward that day\'s limit', async () => {
  await buy(alia);
  const { redemption_id } = await redeem(await qr(alia));
  await redeem(await qr(alia));
  await rpc(db, admin, 'admin_refund_redemption', { p_redemption_id: redemption_id, p_note: 'Ошибочный скан' });
  assert.equal(await cupsLeft(alia), 7);
  assert.equal(await owedTo(ZERNO), 800);
  await assert.rejects(qr(alia), /DAILY_LIMIT/);
  await assert.rejects(rpc(db, admin, 'admin_refund_redemption', { p_redemption_id: redemption_id, p_note: 'ещё раз' }),
    /ALREADY_REFUNDED/);
  await assert.rejects(rpc(db, admin, 'admin_refund_redemption', { p_redemption_id: redemption_id, p_note: ' ' }),
    /NOTE_REQUIRED/);
  const today = await rpc(db, barista, 'cafe_today');
  assert.deepEqual(today.map(r => r.status).sort(), ['confirmed', 'refunded']);
});

test('customers cannot change their cups, role or payments directly; they can change their name', async () => {
  await buy(alia);
  await assert.rejects(asUser(db, alia, 'update subscriptions set cups_left = 999'), /permission denied/);
  await assert.rejects(asUser(db, alia, "update profiles set role = 'admin' where id = $1", [alia]), /permission denied/);
  await assert.rejects(asUser(db, alia, "insert into payments (user_id, subscription_id, plan_id, amount_kzt, provider) select $1, id, 'lite', 0, 'test' from subscriptions", [alia]), /permission denied/);
  await assert.rejects(asUser(db, alia, "insert into qr_tokens (token, user_id, subscription_id, expires_at) select 'x', $1, id, now() + interval '1 day' from subscriptions", [alia]), /permission denied/);
  assert.equal(await cupsLeft(alia), 8);
  await asUser(db, alia, "update profiles set full_name = 'Алия С.' where id = $1", [alia]);
  assert.equal((await redeem(await qr(alia))).customer_name, 'Алия С.');
});
