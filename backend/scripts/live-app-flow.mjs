// Runs the apps' own calls against the live project, as the customer and partner apps make them:
// sign in, buy a plan if needed, get a QR code, the barista scans it, both apps read the result.
// Uses the test accounts in test-accounts.local.json at the repo root (gitignored; never commit it):
//   { "customer": { "email", "password", "name" }, "barista": { "email", "password", "name" } }
// node backend/scripts/live-app-flow.mjs [--sign-up]   (--sign-up creates the two accounts first)
// Each run uses one of the customer's cups (2 a day at most).
import { readFileSync } from 'node:fs';

const URL = 'https://cvxpakjagdwvncbhtqxr.supabase.co';
const KEY = 'sb_publishable_yPzfXZLoghOVJZJcRaFHyw_cHgWPDvp'; // public by design
const accounts = JSON.parse(readFileSync(new globalThis.URL('../../test-accounts.local.json', import.meta.url), 'utf8'));

let failures = 0;
const check = (label, ok, detail = '') => {
  if (!ok) failures++;
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${label}${detail ? ` — ${detail}` : ''}`);
};

async function auth(path, body) {
  const res = await fetch(`${URL}/auth/v1/${path}`, {
    method: 'POST', headers: { apikey: KEY, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  });
  const json = await res.json();
  if (!res.ok) throw new Error(`${path}: ${json.error_code ?? json.msg ?? res.status}`);
  return json;
}

const signIn = async who =>
  (await auth('token?grant_type=password', { email: accounts[who].email, password: accounts[who].password })).access_token;

// Same as supabase.rpc(name, params): returns [status, body]; errors carry the function's code in body.message.
async function rpc(token, name, params = {}) {
  const res = await fetch(`${URL}/rest/v1/rpc/${name}`, {
    method: 'POST',
    headers: { apikey: KEY, Authorization: `Bearer ${token ?? KEY}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(params),
  });
  const text = await res.text();
  return [res.status, text ? JSON.parse(text) : null];
}

async function select(token, query) {
  const res = await fetch(`${URL}/rest/v1/${query}`, { headers: { apikey: KEY, Authorization: `Bearer ${token ?? KEY}` } });
  return [res.status, await res.json()];
}

if (process.argv.includes('--sign-up')) {
  for (const who of ['customer', 'barista']) {
    const a = accounts[who];
    const r = await auth('signup', { email: a.email, password: a.password, data: { full_name: a.name } });
    check(`sign-up ${who} gives a session at once (no email confirmation)`, !!r.access_token);
  }
}

const customer = await signIn('customer');
const barista = await signIn('barista');
check('both accounts sign in with email and password', !!customer && !!barista);

// Customer app.
const [, plans] = await select(null, 'plans?select=id,title,cups_per_month,price_kzt&active=eq.true&order=sort');
check('plans readable before login', plans.length === 3, plans.map(p => p.title).join(', '));
const [, shops] = await select(customer, 'cafes?select=id,name,lat,lng,included_drinks&lat=not.is.null&order=name');
check('shops for the map and list', shops.length === 8);
const [, profile] = await select(customer, 'profiles?select=full_name');
check('the name from sign-up is in the profile', profile[0]?.full_name === accounts.customer.name, profile[0]?.full_name);

let [, sub] = await rpc(customer, 'my_subscription');
if (!sub) {
  const [status, bought] = await rpc(customer, 'purchase_subscription', { p_plan_id: 'lite' });
  check('buys Лайт (test mode)', status === 200 && bought.cups_left === 8, JSON.stringify(bought).slice(0, 80));
  sub = bought;
}
const cupsBefore = sub.cups_left;
const [, payments] = await rpc(customer, 'my_payments');
check('payment history', payments.length >= 1, `${payments[0]?.plan_title} ${payments[0]?.amount_kzt} ₸ (${payments[0]?.provider})`);

const [qrStatus, qr] = await rpc(customer, 'issue_qr');
if (qrStatus !== 200) {
  check('issue a QR code', false, `${qr.message} (the daily limit is 2 cups; try tomorrow)`);
  process.exit(1);
}
check('QR code from the server', qr.code.startsWith(`coffeepass:v1:${sub.id}:`) && qr.seconds_left === 60);

// Partner app.
const [, cafes] = await rpc(barista, 'my_cafes');
check('barista sees their shop', cafes.length === 1, cafes[0]?.name);
const [scanStatus, scan] = await rpc(barista, 'redeem', { p_code: qr.code, p_cafe_id: cafes[0].id });
check('scan gives out a cup', scanStatus === 200 && scan.cups_left === cupsBefore - 1,
  `${scan.customer_name} · ${scan.plan_title} · ${scan.cups_left} из ${scan.cups_total}`);
check('the barista is not told the rate per cup', !('payout_kzt' in scan));
const [, again] = await rpc(barista, 'redeem', { p_code: qr.code, p_cafe_id: cafes[0].id });
check('the same code again is refused', again.message === 'QR_USED', again.message);
const [, today] = await rpc(barista, 'cafe_today', { p_cafe_id: cafes[0].id });
check("today's list has the cup", today.some(r => r.id === scan.redemption_id));

// Customer app notices.
const [, status] = await rpc(customer, 'qr_status', { p_code: qr.code });
check('the customer app sees the code was used', status.used === true);
const [, after] = await rpc(customer, 'my_subscription');
check('cups went down by one', after.cups_left === cupsBefore - 1, `${after.cups_left} из ${after.cups_total}`);

// What nobody should get.
const [rateStatus] = await select(customer, 'cafes?select=payout_kzt&limit=1');
check('customer cannot read the rate per cup', rateStatus === 401 || rateStatus === 403, String(rateStatus));
const [anonStatus, anon] = await rpc(null, 'issue_qr');
check('no QR code without signing in', anonStatus >= 400, anon?.message);
const [, stranger] = await rpc(customer, 'redeem', { p_code: qr.code });
check('a customer cannot scan codes', stranger.message === 'NOT_CAFE_STAFF', stranger.message);

console.log(failures ? `\n${failures} check(s) failed` : '\nall checks passed');
process.exit(failures ? 1 : 0);
