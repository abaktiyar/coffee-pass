# Coffee Pass backend

Supabase (PostgreSQL) for both apps: accounts, coffee shops, plans, payments, the one-time QR codes and
what we owe each coffee shop. All the rules live in the database as functions the apps call with
`supabase.rpc(...)`, so the apps stay thin and can't be tricked into giving free coffee.

| Path | What's inside |
| --- | --- |
| `supabase/migrations/` | Tables, rules and access rights. A new change goes in a new file; never edit one that is already applied. |
| `supabase/seed.sql` | The 3 plans and the 8 sample coffee shops the apps showed before (demo data). |
| `scripts/live-check.sql` | A live check that leaves nothing behind (see below). |
| `scripts/live-app-flow.mjs` | The apps' own calls against the live project with two test accounts (uses one test cup per run). |
| `tests/` | Every rule tested against the real migration in an in-memory PostgreSQL (PGlite). No Docker needed. |

```sh
cd backend
npm install
npm test      # 42 tests, about 30 s
```

Supabase project: `coffee-pass`, region Frankfurt, URL `https://cvxpakjagdwvncbhtqxr.supabase.co`.
Applied there on 2026-12-19 through the dashboard SQL editor: `20261219000000_init.sql` and `seed.sql`
(nightly payouts job `coffee-pass-nightly-payouts`, `0 22 * * *` UTC). On 2026-12-20: `20261220000000_name_from_sign_up.sql`. `scripts/live-check.sql` runs a whole
customer and barista flow on the live database and rolls it back; paste it into the SQL editor after a change.
Until the Supabase CLI is set up, apply each new migration the same way and note it here.

Sign-in is email and password for now. **"Confirm email" is off** in Authentication → Sign In / Providers
(since 2026-12-20), because Supabase's built-in mailer sends only a few emails an hour. Turn it back on with a
real email provider (or switch to SMS) before real customers. Staff accounts: the team adds a user in
Authentication → Users, then `admin_set_staff(cafe, email, 'barista')`.

`node backend/scripts/live-app-flow.mjs` signs in as `check.customer@example.com` and
`check.barista@example.com` (barista at the demo shop Зерно) with passwords from `test-accounts.local.json` at
the repo root, which is gitignored and stays on one computer. Their cups count as served at Зерно, so a test
payout for Зерно appears after the nightly run: it's test money for a demo shop and is never transferred.
The apps use the URL and the public **anon** key only. Never put the service_role key or the database password in
an app or in this repo (it is public).

## Rules

- A plan lasts 30 days with a fixed number of cups; unused cups don't carry over.
- At most 2 cups a day per person, at all coffee shops together (Almaty time). A refunded cup still counts.
- A QR code is made by the server, lives 60 seconds and works once:
  `coffeepass:v1:<subscription id>:<64 random hex characters>`. Same format the partner app already reads,
  but only codes the server made are accepted.
- Each cup served adds what we owe the coffee shop (`payout_kzt`, 800 ₸ by default, private to the shop's
  managers and the team). Every night at 03:00 Almaty the finished days are collected into one payout per
  shop; the team marks it paid after the bank transfer.
- No payment provider yet: while `test_purchases` is on, buying a plan starts it at once and records a
  "test" payment (no money moves). **Turn it off before a real coffee shop serves cups**, or anyone gets coffee we pay for.
- Deleting an account removes the login, name, phone and unused codes. Cups served and payments stay, without
  the person, because shops are paid for them and payments are kept for accounting.
- Numbers (daily limit, QR lifetime, plan length, time zone) live in the `app_settings` table, not in code.

## For the apps

Errors come back as a plain code in the error message (`QR_USED`, `DAILY_LIMIT`, ...); show a Russian text for
each. Dates are ISO strings with time zone.

### Customer app

| Call | Returns / does |
| --- | --- |
| `from('plans').select()` where `active` | `id, title, cups_per_month, price_kzt, sort` |
| `from('cafes').select('id, name, address, lat, lng, rating, opens_hour, closes_hour, description, included_drinks, accepting')` | Coffee shops. `closes_hour` 24 = midnight; smaller than `opens_hour` = open overnight. |
| `rpc('my_subscription')` | `null`, or `{id, cups_total, cups_left, starts_at, ends_at, plan: {id, title, cups_per_month, price_kzt}}` |
| `rpc('purchase_subscription', {p_plan_id})` | The new subscription, as above. Errors: `ALREADY_SUBSCRIBED`, `PLAN_NOT_FOUND`, `PAYMENTS_NOT_AVAILABLE` |
| `rpc('my_payments')` | `[{id, plan_title, amount_kzt, paid_at, provider}]`, newest first |
| `rpc('issue_qr')` | `{code, subscription_id, expires_at, seconds_left}`. Errors: `NO_ACTIVE_SUBSCRIPTION`, `NO_CUPS_LEFT`, `DAILY_LIMIT` |
| `rpc('qr_status', {p_code})` | `{used, seconds_left, redemption_id}`: poll it while the code is on screen to show "cup received" |
| `from('profiles').update({full_name}).eq('id', userId)` | The person's name (the only thing the app writes directly) |
| `rpc('delete_account')` | Deletes the account; then sign out |
| `rpc('public_settings')` | `{daily_cup_limit, qr_ttl_seconds, test_purchases}`, also before login |

### Partner app

| Call | Returns / does |
| --- | --- |
| `rpc('my_cafes')` | `[{id, name, address, accepting, role}]`: the shops this person works at |
| `rpc('redeem', {p_code})` | Takes one cup. `{redemption_id, cafe_id, customer_name, plan_title, cups_left, cups_total, first_visit, redeemed_at}`. Errors: `QR_NOT_FOUND`, `QR_USED`, `QR_EXPIRED`, `NO_ACTIVE_SUBSCRIPTION`, `NO_CUPS_LEFT`, `DAILY_LIMIT`, `CAFE_PAUSED`, `NOT_CAFE_STAFF`, `CAFE_REQUIRED` |
| `rpc('cafe_today')` | Today's cups, newest first: `[{id, redeemed_at, status, customer_name, plan_title, cups_left, cups_total}]` |
| `rpc('set_cafe_accepting', {p_cafe_id, p_accepting})` | Pause in rush hour / resume |
| `rpc('cafe_money', {p_cafe_id})` | Managers only: `{payout_kzt, pending_kzt, today_kzt, minus_kzt}` |

Someone on two shops' teams passes `p_cafe_id` to `redeem` and `cafe_today` (otherwise `CAFE_REQUIRED`).

### Team

`admin_*` functions (overview, people, plans by hand, cup corrections and refunds, coffee shops, staff, payouts,
log) check the admin role first and write every change to `audit_log`. There is no admin app yet; they can be run
from the Supabase SQL editor or a future admin panel.

## Access, in short

- Logged-out visitors read plans and coffee shops and can run only `public_settings`.
- Customers read only their own rows; staff read their shop's cups; money is for the shop's managers and the
  team. The rate per cup is never sent to customers or baristas.
- Apps never write tables directly (except a person's own name); every change goes through a function that
  checks the role, writes everything in one transaction and keeps a ledger row for every cup and tenge.
