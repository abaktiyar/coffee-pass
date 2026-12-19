-- Coffee Pass: schema and business rules for the customer and partner apps.
-- Written for Supabase: the auth schema, auth.uid() and the anon/authenticated roles already exist there.
--
-- How it works:
-- - Apps never write tables directly. Every change is a function below that checks who is asking, does all its
--   writes in one transaction and raises a plain error code (QR_USED, DAILY_LIMIT, ...) the app turns into text.
-- - Row-level security limits what each person can read; the API roles get only the grants at the end.
-- - Cups and money change only together with a ledger row (credit_ledger for cups, partner_ledger for cafés).
-- - Business numbers (daily limit, QR lifetime, time zone, ...) live in app_settings, not in code.
-- Based on the Sub Coffee backend (Nov 2026), with its review and performance fixes folded in.

-- Functions created from here on are closed to logged-out visitors unless granted explicitly (see the end).
alter default privileges revoke execute on functions from public;
alter default privileges in schema public revoke execute on functions from anon;

create type user_role as enum ('customer', 'barista', 'manager', 'admin');

-- ---------- settings ----------

create table app_settings (
  key text primary key,
  value text not null
);

insert into app_settings (key, value) values
  ('daily_cup_limit', '2'),      -- cups per person per day (Almaty time), at any cafés together
  ('qr_ttl_seconds', '60'),      -- a QR code works this long, and once
  ('subscription_days', '30'),   -- a plan lasts this many days
  ('timezone', 'Asia/Almaty'),
  ('test_purchases', 'true');    -- until a payment provider exists: buying a plan charges nothing (see purchase_subscription)

create function setting_int(p_key text) returns int
language sql stable set search_path = public as $$
  select value::int from app_settings where key = p_key
$$;

-- Calendar day in Almaty, used for the daily cup limit and daily payouts.
create function local_day(p_ts timestamptz) returns date
language sql stable set search_path = public as $$
  select (p_ts at time zone (select value from app_settings where key = 'timezone'))::date
$$;

-- ---------- tables ----------

create table profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  phone text unique,
  full_name text,
  role user_role not null default 'customer',
  created_at timestamptz not null default now()
);

create table plans (
  id text primary key,
  title text not null,
  cups_per_month int not null check (cups_per_month > 0),
  price_kzt int not null check (price_kzt > 0),
  sort int not null default 0,
  active boolean not null default true
);

create table cafes (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  address text not null,
  lat double precision,
  lng double precision,
  rating numeric(2, 1) check (rating between 0 and 5),
  opens_hour int not null default 8 check (opens_hour between 0 and 23),
  closes_hour int not null default 22 check (closes_hour between 1 and 24), -- 24 = midnight; less than opens_hour = overnight
  description text not null default '',
  included_drinks text[] not null default '{}', -- drinks a subscriber can take here, as shown in the app
  payout_kzt int not null default 800 check (payout_kzt > 0), -- what we pay the café per cup; private
  accepting boolean not null default true, -- false = paused (rush hour)
  created_at timestamptz not null default now()
);

create table cafe_staff (
  cafe_id uuid not null references cafes (id) on delete cascade,
  user_id uuid not null references profiles (id) on delete cascade,
  role user_role not null check (role in ('barista', 'manager')),
  primary key (cafe_id, user_id)
);

-- user_id becomes null when the person deletes their account; the cup and money history stays, anonymous.
create table subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references profiles (id) on delete set null,
  plan_id text not null references plans (id),
  cups_total int not null check (cups_total >= 0),
  cups_left int not null check (cups_left >= 0),
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  status text not null default 'active' check (status in ('active', 'cancelled', 'expired')),
  created_at timestamptz not null default now()
);

create unique index one_active_subscription on subscriptions (user_id) where status = 'active';

-- What the customer paid. provider 'test' = no money moved (before a payment provider exists).
create table payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references profiles (id) on delete set null,
  subscription_id uuid not null references subscriptions (id),
  plan_id text not null references plans (id),
  amount_kzt int not null check (amount_kzt >= 0),
  provider text not null check (provider in ('test')),
  created_at timestamptz not null default now()
);

-- One-time QR codes: coffeepass:v1:<subscription id>:<random>. A code lives qr_ttl_seconds and works once.
create table qr_tokens (
  token text primary key,
  user_id uuid references profiles (id) on delete set null,
  subscription_id uuid not null references subscriptions (id),
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);

create table redemptions (
  id uuid primary key default gen_random_uuid(),
  token text not null unique references qr_tokens (token), -- unique: a QR can never be redeemed twice
  user_id uuid references profiles (id) on delete set null,
  subscription_id uuid not null references subscriptions (id),
  cafe_id uuid not null references cafes (id),
  barista_id uuid references profiles (id) on delete set null,
  cups_left_after int not null,
  payout_kzt int not null,
  status text not null default 'confirmed' check (status in ('confirmed', 'refunded')),
  created_at timestamptz not null default now()
);

create index redemptions_user_day on redemptions (user_id, created_at);
create index redemptions_cafe_day on redemptions (cafe_id, created_at);

-- Every change to a customer's cup balance.
create table credit_ledger (
  id bigint generated always as identity primary key,
  subscription_id uuid not null references subscriptions (id),
  delta int not null,
  reason text not null check (reason in ('grant', 'redeem', 'refund', 'manual')),
  redemption_id uuid references redemptions (id),
  created_at timestamptz not null default now()
);

create table payouts (
  id uuid primary key default gen_random_uuid(),
  cafe_id uuid not null references cafes (id),
  period_date date not null,
  amount_kzt int not null,
  status text not null default 'pending' check (status in ('pending', 'paid')),
  created_at timestamptz not null default now(),
  paid_at timestamptz,
  unique (cafe_id, period_date)
);

-- What we owe each café: plus for cups served, minus for a cup refunded.
create table partner_ledger (
  id bigint generated always as identity primary key,
  cafe_id uuid not null references cafes (id),
  amount_kzt int not null,
  reason text not null check (reason in ('cup', 'refund')),
  redemption_id uuid references redemptions (id),
  payout_id uuid references payouts (id),
  created_at timestamptz not null default now()
);

create table audit_log (
  id bigint generated always as identity primary key,
  actor_id uuid, -- null: the system (nightly job) or a deleted account
  action text not null,
  details jsonb not null default '{}',
  created_at timestamptz not null default now()
);

-- An index on every link between tables, so lookups stay fast as rows grow (a test checks this).
create index cafe_staff_user_id_idx on cafe_staff (user_id);
create index subscriptions_plan_id_idx on subscriptions (plan_id);
create index payments_user_id_idx on payments (user_id);
create index payments_subscription_id_idx on payments (subscription_id);
create index payments_plan_id_idx on payments (plan_id);
create index qr_tokens_user_id_idx on qr_tokens (user_id);
create index qr_tokens_subscription_id_idx on qr_tokens (subscription_id);
create index redemptions_subscription_id_idx on redemptions (subscription_id);
create index redemptions_barista_id_idx on redemptions (barista_id);
create index credit_ledger_subscription_id_idx on credit_ledger (subscription_id);
create index credit_ledger_redemption_id_idx on credit_ledger (redemption_id);
create index partner_ledger_cafe_id_idx on partner_ledger (cafe_id);
create index partner_ledger_redemption_id_idx on partner_ledger (redemption_id);
create index partner_ledger_payout_id_idx on partner_ledger (payout_id);

-- ---------- new users ----------

create function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, phone) values (new.id, new.phone);
  return new;
end
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();

-- ---------- role checks ----------

create function is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'admin')
$$;

create function is_cafe_staff(p_cafe_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from cafe_staff where cafe_id = p_cafe_id and user_id = auth.uid())
$$;

create function is_cafe_manager(p_cafe_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from cafe_staff where cafe_id = p_cafe_id and user_id = auth.uid() and role = 'manager')
$$;

-- The café a staff member works for. Most work at one café, so the partner app can leave p_cafe_id out;
-- someone on two cafés' teams must say which (CAFE_REQUIRED). Admins may act for any café they name.
create function _staff_cafe(p_cafe_id uuid) returns uuid
language plpgsql stable security definer set search_path = public as $$
declare
  v_ids uuid[];
begin
  if auth.uid() is null then raise exception 'NOT_AUTHENTICATED'; end if;
  if p_cafe_id is not null then
    if not (is_cafe_staff(p_cafe_id) or is_admin()) then raise exception 'NOT_CAFE_STAFF'; end if;
    if not exists (select 1 from cafes where id = p_cafe_id) then raise exception 'CAFE_NOT_FOUND'; end if;
    return p_cafe_id;
  end if;
  select array_agg(cafe_id) into v_ids from cafe_staff where user_id = auth.uid();
  if v_ids is null then raise exception 'NOT_CAFE_STAFF'; end if;
  if array_length(v_ids, 1) > 1 then raise exception 'CAFE_REQUIRED'; end if;
  return v_ids[1];
end
$$;

-- ---------- subscriptions ----------

-- Starts a plan for a person: full cups, a grant in the cup history. Internal; callers check permissions.
create function _start_subscription(p_user_id uuid, p_plan_id text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_plan plans;
  v_id uuid;
begin
  select * into v_plan from plans where id = p_plan_id and active;
  if not found then raise exception 'PLAN_NOT_FOUND'; end if;
  if not exists (select 1 from profiles where id = p_user_id) then raise exception 'USER_NOT_FOUND'; end if;
  -- Lock the person's subscriptions so two requests at the same moment can't both start a plan.
  perform 1 from profiles where id = p_user_id for update;
  if exists (select 1 from subscriptions where user_id = p_user_id and status = 'active' and ends_at > now()) then
    raise exception 'ALREADY_SUBSCRIBED';
  end if;
  update subscriptions set status = 'expired' where user_id = p_user_id and status = 'active';

  insert into subscriptions (user_id, plan_id, cups_total, cups_left, ends_at)
  values (p_user_id, v_plan.id, v_plan.cups_per_month, v_plan.cups_per_month,
          now() + make_interval(days => setting_int('subscription_days')))
  returning id into v_id;
  insert into credit_ledger (subscription_id, delta, reason) values (v_id, v_plan.cups_per_month, 'grant');
  return v_id;
end
$$;

-- The signed-in customer's current plan, or null. cups_total can exceed the plan's cups if the team added some.
create function my_subscription() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
           'id', s.id, 'cups_total', s.cups_total, 'cups_left', s.cups_left,
           'starts_at', s.starts_at, 'ends_at', s.ends_at,
           'plan', jsonb_build_object('id', p.id, 'title', p.title, 'cups_per_month', p.cups_per_month,
                                      'price_kzt', p.price_kzt))
    from subscriptions s join plans p on p.id = s.plan_id
   where s.user_id = auth.uid() and s.status = 'active' and s.ends_at > now()
$$;

-- Customer buys a plan. There is no payment provider yet: while app_settings.test_purchases is 'true' the plan
-- starts at once and a 'test' payment is recorded (no money moves). Switch it off before real cafés serve cups,
-- or anyone gets coffee the cafés are paid for. The real version will start the plan from the provider's callback.
create function purchase_subscription(p_plan_id text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_id uuid;
  v_price int;
begin
  if v_user is null then raise exception 'NOT_AUTHENTICATED'; end if;
  if (select value from app_settings where key = 'test_purchases') is distinct from 'true' then
    raise exception 'PAYMENTS_NOT_AVAILABLE';
  end if;
  v_id := _start_subscription(v_user, p_plan_id);
  select price_kzt into v_price from plans where id = p_plan_id;
  insert into payments (user_id, subscription_id, plan_id, amount_kzt, provider)
  values (v_user, v_id, p_plan_id, v_price, 'test');
  insert into audit_log (actor_id, action, details)
  values (v_user, 'subscription_purchased', jsonb_build_object(
    'user_id', v_user, 'subscription_id', v_id, 'plan_id', p_plan_id, 'amount_kzt', v_price, 'provider', 'test'));
  return my_subscription();
end
$$;

-- The customer's payments, newest first.
create function my_payments() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', x.id, 'plan_title', p.title, 'amount_kzt', x.amount_kzt, 'paid_at', x.created_at,
           'provider', x.provider) order by x.created_at desc), '[]')
    from payments x join plans p on p.id = x.plan_id
   where x.user_id = auth.uid()
$$;

-- Activates a plan by hand (admin): for testing, a gift or a company paying for its staff. No payment row.
create function grant_subscription(p_user_id uuid, p_plan_id text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  v_id := _start_subscription(p_user_id, p_plan_id);
  insert into audit_log (actor_id, action, details)
  values (auth.uid(), 'subscription_granted', jsonb_build_object(
    'user_id', p_user_id, 'subscription_id', v_id, 'plan_id', p_plan_id));
  return v_id;
end
$$;

-- ---------- QR codes ----------

-- Customer asks for a fresh QR. Refused when the till would refuse it anyway (no plan, no cups, daily limit),
-- so the app never shows a dead code. Returns seconds_left so the app doesn't depend on the phone's clock.
create function issue_qr() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_ttl int := setting_int('qr_ttl_seconds');
  s subscriptions;
  v_code text;
begin
  if v_user is null then raise exception 'NOT_AUTHENTICATED'; end if;
  select * into s from subscriptions where user_id = v_user and status = 'active' and ends_at > now();
  if not found then raise exception 'NO_ACTIVE_SUBSCRIPTION'; end if;
  if s.cups_left <= 0 then raise exception 'NO_CUPS_LEFT'; end if;
  if (select count(*) from redemptions where user_id = v_user and local_day(created_at) = local_day(now()))
     >= setting_int('daily_cup_limit') then
    raise exception 'DAILY_LIMIT';
  end if;

  -- 64 random hex characters: unguessable, so only the phone that asked can show this code.
  v_code := 'coffeepass:v1:' || s.id || ':'
            || replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  insert into qr_tokens (token, user_id, subscription_id, expires_at)
  values (v_code, v_user, s.id, now() + make_interval(secs => v_ttl));
  return jsonb_build_object('code', v_code, 'subscription_id', s.id,
                            'expires_at', now() + make_interval(secs => v_ttl), 'seconds_left', v_ttl);
end
$$;

-- Owner only: has the barista used this code yet? Lets the customer app show "cup received" and refresh cups.
create function qr_status(p_code text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  t qr_tokens;
begin
  select * into t from qr_tokens where token = p_code and user_id = auth.uid();
  if not found then raise exception 'QR_NOT_FOUND'; end if;
  return jsonb_build_object(
    'used', t.used_at is not null,
    'seconds_left', greatest(0, ceil(extract(epoch from t.expires_at - now())))::int,
    'redemption_id', (select id from redemptions where token = p_code));
end
$$;

-- Barista scanned a code: check every rule, then take one cup and record what we owe the café. All or nothing.
-- Errors: NOT_CAFE_STAFF, CAFE_REQUIRED, QR_NOT_FOUND, QR_USED, QR_EXPIRED, CAFE_PAUSED, NO_ACTIVE_SUBSCRIPTION,
-- NO_CUPS_LEFT, DAILY_LIMIT.
create function redeem(p_code text, p_cafe_id uuid default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_cafe uuid := _staff_cafe(p_cafe_id); -- staff check first, so outsiders can't probe codes
  t qr_tokens;
  s subscriptions;
  c cafes;
  v_plan plans;
  v_name text;
  v_first boolean;
  v_id uuid;
begin
  -- Lock the code: a second scan of the same code waits here, then sees used_at and fails.
  -- Scanners may add a line break or spaces around the text.
  select * into t from qr_tokens where token = btrim(coalesce(p_code, ''), E' \t\r\n') for update;
  if not found or t.user_id is null then raise exception 'QR_NOT_FOUND'; end if;
  if t.used_at is not null then raise exception 'QR_USED'; end if;
  if t.expires_at <= now() then raise exception 'QR_EXPIRED'; end if;

  select * into c from cafes where id = v_cafe;
  if not c.accepting then raise exception 'CAFE_PAUSED'; end if;

  -- Lock the subscription, so two codes of one customer scanned at once can't overspend cups or the daily limit.
  select * into s from subscriptions where id = t.subscription_id for update;
  if s.status <> 'active' or s.ends_at <= now() then raise exception 'NO_ACTIVE_SUBSCRIPTION'; end if;
  if s.cups_left <= 0 then raise exception 'NO_CUPS_LEFT'; end if;
  -- Every cup handed over today counts, even one refunded later, so a refund can't buy an extra coffee.
  if (select count(*) from redemptions where user_id = t.user_id and local_day(created_at) = local_day(now()))
     >= setting_int('daily_cup_limit') then
    raise exception 'DAILY_LIMIT';
  end if;

  v_first := not exists (select 1 from redemptions where user_id = t.user_id and cafe_id = v_cafe);
  update qr_tokens set used_at = now() where token = t.token;
  update subscriptions set cups_left = cups_left - 1 where id = s.id;
  insert into redemptions (token, user_id, subscription_id, cafe_id, barista_id, cups_left_after, payout_kzt)
  values (t.token, t.user_id, s.id, v_cafe, auth.uid(), s.cups_left - 1, c.payout_kzt)
  returning id into v_id;
  insert into credit_ledger (subscription_id, delta, reason, redemption_id) values (s.id, -1, 'redeem', v_id);
  insert into partner_ledger (cafe_id, amount_kzt, reason, redemption_id) values (v_cafe, c.payout_kzt, 'cup', v_id);

  select * into v_plan from plans where id = s.plan_id;
  select full_name into v_name from profiles where id = t.user_id;
  return jsonb_build_object(
    'redemption_id', v_id,
    'cafe_id', v_cafe,
    'customer_name', coalesce(nullif(trim(v_name), ''), 'Гость'),
    'plan_title', v_plan.title,
    'cups_left', s.cups_left - 1,
    'cups_total', s.cups_total,
    'first_visit', v_first,
    'redeemed_at', now())
    -- The rate per cup is private: only the café's managers and the team get it back.
    || case when is_cafe_manager(v_cafe) or is_admin() then jsonb_build_object('payout_kzt', c.payout_kzt)
            else '{}'::jsonb end;
end
$$;

-- ---------- cafés (partner app) ----------

-- The cafés this person works at, for the partner app's header and café picker.
create function my_cafes() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', c.id, 'name', c.name, 'address', c.address, 'accepting', c.accepting, 'role', cs.role)
           order by c.name), '[]')
    from cafe_staff cs join cafes c on c.id = cs.cafe_id
   where cs.user_id = auth.uid()
$$;

-- Today's cups at the café (Almaty day), newest first, as the partner app's history shows them.
create function cafe_today(p_cafe_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_cafe uuid := _staff_cafe(p_cafe_id);
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', r.id, 'redeemed_at', r.created_at, 'status', r.status,
             'customer_name', coalesce(nullif(trim(p.full_name), ''), 'Гость'),
             'plan_title', pl.title, 'cups_left', r.cups_left_after, 'cups_total', s.cups_total)
             order by r.created_at desc)
      from redemptions r
      join subscriptions s on s.id = r.subscription_id
      join plans pl on pl.id = s.plan_id
      left join profiles p on p.id = r.user_id
     where r.cafe_id = v_cafe and local_day(r.created_at) = local_day(now())), '[]');
end
$$;

-- Pause in rush hour, or resume. Any staff member of the café, or the team.
create function set_cafe_accepting(p_cafe_id uuid, p_accepting boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not (is_cafe_staff(p_cafe_id) or is_admin()) then raise exception 'NOT_CAFE_STAFF'; end if;
  if p_accepting is null then raise exception 'BAD_REQUEST'; end if;
  update cafes set accepting = p_accepting where id = p_cafe_id;
  if not found then raise exception 'CAFE_NOT_FOUND'; end if;
  insert into audit_log (actor_id, action, details)
  values (auth.uid(), 'cafe_accepting_changed', jsonb_build_object('cafe_id', p_cafe_id, 'accepting', p_accepting));
end
$$;

-- The café's money, for its managers and the team:
--   payout_kzt   what the café gets per cup
--   pending_kzt  waiting for transfer: collected payouts not yet marked paid, plus finished days not collected yet
--                (only when above 0, like the nightly job). Today's cups are not in it.
--   today_kzt    today's cups so far
--   minus_kzt    what the café owes back when refunds for cups already paid outweigh its open cups
create function cafe_money(p_cafe_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_today date := local_day(now());
  v_finished int;
  v_open int;
begin
  if not (is_cafe_manager(p_cafe_id) or is_admin()) then raise exception 'NOT_CAFE_MANAGER'; end if;
  select coalesce(sum(amount_kzt) filter (where local_day(created_at) < v_today), 0), coalesce(sum(amount_kzt), 0)
    into v_finished, v_open
    from partner_ledger where cafe_id = p_cafe_id and payout_id is null;
  return jsonb_build_object(
    'payout_kzt', (select payout_kzt from cafes where id = p_cafe_id),
    'pending_kzt', (select coalesce(sum(amount_kzt), 0) from payouts where cafe_id = p_cafe_id and status = 'pending')
                   + greatest(v_finished, 0),
    'today_kzt', (select coalesce(sum(amount_kzt), 0) from partner_ledger
                   where cafe_id = p_cafe_id and payout_id is null and local_day(created_at) = v_today),
    'minus_kzt', greatest(-v_open, 0));
end
$$;

-- ---------- account ----------

-- The customer deletes their account (App Store rule): login, phone, name and unused codes go. Cups served and
-- payments stay, without the person, because cafés are paid for them and payments must be kept for accounting.
create function delete_account() returns void
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'NOT_AUTHENTICATED'; end if;
  if is_admin() then raise exception 'ADMIN_CANNOT_DELETE'; end if; -- another admin removes the role first
  update subscriptions set status = 'cancelled' where user_id = v_user and status = 'active';
  delete from qr_tokens where user_id = v_user and used_at is null;
  insert into audit_log (actor_id, action, details) values (null, 'account_deleted', '{}');
  delete from auth.users where id = v_user; -- removes the profile and café jobs; history keeps a null user
end
$$;

-- Numbers the apps show people (app_settings itself stays private). Readable before login.
create function public_settings() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'daily_cup_limit', setting_int('daily_cup_limit'),
    'qr_ttl_seconds', setting_int('qr_ttl_seconds'),
    'test_purchases', (select value = 'true' from app_settings where key = 'test_purchases'))
$$;

-- ---------- payouts ----------

-- Collects everything owed to each café up to p_date (a finished Almaty day) into one payout per café.
-- - Only cafés owed more than 0: cups and refunds that cancel out (or a refund after the cup was already paid)
--   stay open and net against the café's next cups, so there are never 0 ₸ or negative payouts.
-- - Marks and sums ledger rows in one statement, so a row can't be marked without being counted.
-- - One run at a time (transaction lock), so the nightly job and an admin can't collect at the same moment.
-- - Running it again for the same day only adds rows that arrived since. One audit entry per run that collected.
create function _build_daily_payouts(p_date date) returns int
language plpgsql security definer set search_path = public as $$
declare
  rec record;
  v_payout uuid;
  v_sum int;
  v_total int := 0;
  v_count int := 0;
begin
  if p_date >= local_day(now()) then raise exception 'PAYOUT_DAY_NOT_OVER'; end if;
  perform pg_advisory_xact_lock(hashtext('coffee_pass_build_payouts'));

  for rec in
    select cafe_id from partner_ledger where payout_id is null and local_day(created_at) <= p_date
     group by cafe_id having sum(amount_kzt) > 0
  loop
    insert into payouts (cafe_id, period_date, amount_kzt)
    values (rec.cafe_id, p_date, 0)
    on conflict (cafe_id, period_date) do update set amount_kzt = payouts.amount_kzt
      where payouts.status = 'pending'
    returning id into v_payout;
    if v_payout is null then raise exception 'PAYOUT_ALREADY_PAID'; end if;

    with moved as (
      update partner_ledger set payout_id = v_payout
       where cafe_id = rec.cafe_id and payout_id is null and local_day(created_at) <= p_date
       returning amount_kzt
    )
    select coalesce(sum(amount_kzt), 0) into v_sum from moved;

    update payouts set amount_kzt = amount_kzt + v_sum where id = v_payout;
    v_total := v_total + v_sum;
    v_count := v_count + 1;
  end loop;

  if v_count > 0 then
    insert into audit_log (actor_id, action, details)
    values (auth.uid(), 'payouts_built', jsonb_build_object('day', p_date, 'cafes', v_count, 'amount_kzt', v_total));
  end if;
  return v_count;
end
$$;

-- What the nightly job runs: everything up to yesterday (Almaty time).
create function _nightly_payouts() returns int
language sql security definer set search_path = public as $$
  select _build_daily_payouts(local_day(now()) - 1);
$$;

-- For an admin collecting by hand.
create function build_daily_payouts(p_date date) returns int
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  return _build_daily_payouts(p_date);
end
$$;

-- Recorded after the money was actually sent to the café (bank transfer, until payouts are automated).
create function admin_mark_payout_paid(p_payout_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v payouts;
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  update payouts set status = 'paid', paid_at = now()
   where id = p_payout_id and status = 'pending'
  returning * into v;
  if v.id is null then raise exception 'PAYOUT_NOT_PENDING'; end if;
  insert into audit_log (actor_id, action, details)
  values (auth.uid(), 'payout_paid', jsonb_build_object(
    'payout_id', v.id, 'cafe_id', v.cafe_id, 'period_date', v.period_date, 'amount_kzt', v.amount_kzt));
end
$$;

-- Every night at 22:00 UTC = 03:00 in Almaty. cron.schedule with an existing name replaces that job, so running
-- this again is safe. The test database has no pg_cron, so this only runs where the extension exists.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('coffee-pass-nightly-payouts', '0 22 * * *', 'select public._nightly_payouts()');
  end if;
end
$$;

-- ---------- team (admin) ----------
-- Everything the team does by hand: check is_admin() first, raise plain codes, write audit_log.

create function admin_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_today date := local_day(now());
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  return jsonb_build_object(
    'customers', (select count(*) from profiles where role = 'customer'),
    'active_subscriptions', (select count(*) from subscriptions where status = 'active' and ends_at > now()),
    'cups_today', (select count(*) from redemptions where status = 'confirmed' and local_day(created_at) = v_today),
    'cups_month', (select count(*) from redemptions
                    where status = 'confirmed' and local_day(created_at) >= date_trunc('month', v_today)::date),
    'payments_month_kzt', (select coalesce(sum(amount_kzt), 0) from payments
                            where local_day(created_at) >= date_trunc('month', v_today)::date),
    'cafes', (select count(*) from cafes),
    'cafes_paused', (select count(*) from cafes where not accepting),
    'collectable_kzt', (select coalesce(sum(s), 0) from (
                          select sum(amount_kzt) as s from partner_ledger
                           where payout_id is null and local_day(created_at) < v_today
                           group by cafe_id having sum(amount_kzt) > 0) x),
    'cafes_in_minus', (select count(*) from (
                          select 1 from partner_ledger where payout_id is null
                           group by cafe_id having sum(amount_kzt) < 0) x),
    'cafes_in_minus_kzt', (select coalesce(-sum(s), 0) from (
                          select sum(amount_kzt) as s from partner_ledger where payout_id is null
                           group by cafe_id having sum(amount_kzt) < 0) x),
    'payouts_pending', (select count(*) from payouts where status = 'pending'),
    'payouts_pending_kzt', (select coalesce(sum(amount_kzt), 0) from payouts where status = 'pending'),
    'test_purchases', (select value = 'true' from app_settings where key = 'test_purchases'));
end
$$;

-- Search by email, name or phone. An empty query lists the newest accounts.
create function admin_users(p_query text default '') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_q text := '%' || replace(replace(replace(lower(trim(coalesce(p_query, ''))), '\', '\\'), '%', '\%'), '_', '\_') || '%';
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
      select p.id, u.email, p.phone, p.full_name, p.role, p.created_at,
             (select jsonb_build_object('id', s.id, 'plan_id', s.plan_id, 'cups_left', s.cups_left,
                                        'cups_total', s.cups_total, 'ends_at', s.ends_at)
                from subscriptions s where s.user_id = p.id and s.status = 'active' and s.ends_at > now()) as subscription,
             coalesce((select jsonb_agg(jsonb_build_object('cafe_id', c.id, 'cafe_name', c.name, 'role', cs.role))
                         from cafe_staff cs join cafes c on c.id = cs.cafe_id where cs.user_id = p.id), '[]') as staff
        from profiles p left join auth.users u on u.id = p.id
       where lower(coalesce(u.email, '')) like v_q or lower(coalesce(p.full_name, '')) like v_q
          or coalesce(p.phone, '') like v_q
       order by p.created_at desc
       limit 50) x), '[]');
end
$$;

-- One person: profile, every subscription, recent cups (with the café's rate, which the apps never see), jobs.
create function admin_user(p_user_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_profile jsonb;
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  select to_jsonb(x) into v_profile from (
    select p.id, u.email, p.phone, p.full_name, p.role, p.created_at
      from profiles p left join auth.users u on u.id = p.id where p.id = p_user_id) x;
  if v_profile is null then raise exception 'USER_NOT_FOUND'; end if;

  return jsonb_build_object(
    'profile', v_profile,
    'subscriptions', coalesce((
      select jsonb_agg(to_jsonb(s) order by s.created_at desc) from (
        select id, plan_id, cups_total, cups_left, starts_at, ends_at, created_at,
               case when status = 'active' and ends_at <= now() then 'expired' else status end as status
          from subscriptions where user_id = p_user_id) s), '[]'),
    'payments', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select id, plan_id, amount_kzt, provider, created_at from payments where user_id = p_user_id) x), '[]'),
    'redemptions', coalesce((
      select jsonb_agg(to_jsonb(r) order by r.created_at desc) from (
        select r.id, r.created_at, r.payout_kzt, r.status, c.name as cafe_name
          from redemptions r join cafes c on c.id = r.cafe_id
         where r.user_id = p_user_id order by r.created_at desc limit 50) r), '[]'),
    'staff', coalesce((
      select jsonb_agg(jsonb_build_object('cafe_id', c.id, 'cafe_name', c.name, 'role', cs.role))
        from cafe_staff cs join cafes c on c.id = cs.cafe_id where cs.user_id = p_user_id), '[]'));
end
$$;

-- Name and role. An admin can't take away their own admin role (so the team can't lock itself out).
create function admin_update_profile(p_user_id uuid, p_full_name text, p_role user_role) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_old profiles;
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  select * into v_old from profiles where id = p_user_id for update;
  if not found then raise exception 'USER_NOT_FOUND'; end if;
  if p_role is null then raise exception 'BAD_REQUEST'; end if;
  if p_user_id = auth.uid() and p_role <> 'admin' then raise exception 'CANT_DEMOTE_SELF'; end if;

  update profiles set full_name = nullif(trim(p_full_name), ''), role = p_role where id = p_user_id;
  insert into audit_log (actor_id, action, details)
  values (auth.uid(), 'profile_updated', jsonb_build_object(
    'user_id', p_user_id, 'full_name', nullif(trim(p_full_name), ''), 'old_role', v_old.role, 'role', p_role));
end
$$;

create function admin_cancel_subscription(p_subscription_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  s subscriptions;
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  select * into s from subscriptions where id = p_subscription_id for update;
  if not found or s.status <> 'active' then raise exception 'SUBSCRIPTION_NOT_ACTIVE'; end if;
  update subscriptions set status = 'cancelled' where id = s.id;
  insert into audit_log (actor_id, action, details)
  values (auth.uid(), 'subscription_cancelled',
          jsonb_build_object('subscription_id', s.id, 'user_id', s.user_id, 'cups_left', s.cups_left));
end
$$;

-- Give or take cups by hand (a goodwill cup, a mistake at the till). Always with a note, always in the ledger.
-- Extra cups also raise the total, so the app's "N из M" stays sensible.
create function admin_adjust_cups(p_subscription_id uuid, p_delta int, p_note text) returns int
language plpgsql security definer set search_path = public as $$
declare
  s subscriptions;
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  if p_delta is null or p_delta = 0 or abs(p_delta) > 50 then raise exception 'BAD_REQUEST'; end if;
  if nullif(trim(p_note), '') is null then raise exception 'NOTE_REQUIRED'; end if;
  select * into s from subscriptions where id = p_subscription_id for update;
  if not found or s.status <> 'active' or s.ends_at <= now() then raise exception 'SUBSCRIPTION_NOT_ACTIVE'; end if;
  if s.cups_left + p_delta < 0 then raise exception 'CUPS_BELOW_ZERO'; end if;

  update subscriptions
     set cups_left = cups_left + p_delta, cups_total = cups_total + greatest(p_delta, 0)
   where id = s.id;
  insert into credit_ledger (subscription_id, delta, reason) values (s.id, p_delta, 'manual');
  insert into audit_log (actor_id, action, details)
  values (auth.uid(), 'cups_adjusted', jsonb_build_object(
    'subscription_id', s.id, 'user_id', s.user_id, 'delta', p_delta, 'note', trim(p_note)));
  return s.cups_left + p_delta;
end
$$;

-- A cup that wasn't really given (a mistaken scan, a complaint the team accepts): the cup goes back to the
-- customer and the café's money for it is reversed. Once per cup. It still counts toward that day's limit.
create function admin_refund_redemption(p_redemption_id uuid, p_note text) returns void
language plpgsql security definer set search_path = public as $$
declare
  r redemptions;
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  if nullif(trim(p_note), '') is null then raise exception 'NOTE_REQUIRED'; end if;
  select * into r from redemptions where id = p_redemption_id for update;
  if not found then raise exception 'REDEMPTION_NOT_FOUND'; end if;
  if r.status <> 'confirmed' then raise exception 'ALREADY_REFUNDED'; end if;

  update redemptions set status = 'refunded' where id = r.id;
  update subscriptions set cups_left = cups_left + 1 where id = r.subscription_id;
  insert into credit_ledger (subscription_id, delta, reason, redemption_id) values (r.subscription_id, 1, 'refund', r.id);
  insert into partner_ledger (cafe_id, amount_kzt, reason, redemption_id) values (r.cafe_id, -r.payout_kzt, 'refund', r.id);
  insert into audit_log (actor_id, action, details)
  values (auth.uid(), 'cup_refunded', jsonb_build_object(
    'redemption_id', r.id, 'cafe_id', r.cafe_id, 'user_id', r.user_id, 'note', trim(p_note)));
end
$$;

-- Everything about all cafés, including the rate per cup (private to managers and the team).
create function admin_cafes() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.name) from (
      select c.*,
             (select count(*) from cafe_staff where cafe_id = c.id) as staff_count,
             (select count(*) from redemptions where cafe_id = c.id and status = 'confirmed'
                and local_day(created_at) = local_day(now())) as cups_today,
             (select coalesce(sum(amount_kzt), 0) from partner_ledger
               where cafe_id = c.id and payout_id is null) as unbilled_kzt
        from cafes c) x), '[]');
end
$$;

-- Creates a café (p_id null) or edits one. A new rate applies to cups served from now on.
create function admin_save_cafe(p_id uuid, p_name text, p_address text, p_lat double precision,
                                p_lng double precision, p_payout_kzt int, p_opens_hour int, p_closes_hour int,
                                p_description text default '', p_included_drinks text[] default '{}',
                                p_rating numeric default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_old cafes;
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  if nullif(trim(p_name), '') is null or nullif(trim(p_address), '') is null then raise exception 'BAD_REQUEST'; end if;
  if (p_lat is null) <> (p_lng is null) or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'BAD_LOCATION';
  end if;
  if p_payout_kzt is null or p_payout_kzt not between 1 and 5000 then raise exception 'BAD_PAYOUT'; end if;
  if p_opens_hour is null or p_closes_hour is null or p_opens_hour not between 0 and 23
     or p_closes_hour not between 1 and 24 or p_opens_hour = p_closes_hour then
    raise exception 'BAD_HOURS';
  end if;
  if p_rating is not null and p_rating not between 0 and 5 then raise exception 'BAD_REQUEST'; end if;

  if p_id is null then
    insert into cafes (name, address, lat, lng, payout_kzt, opens_hour, closes_hour, description, included_drinks, rating)
    values (trim(p_name), trim(p_address), p_lat, p_lng, p_payout_kzt, p_opens_hour, p_closes_hour,
            coalesce(trim(p_description), ''), coalesce(p_included_drinks, '{}'), p_rating)
    returning id into v_id;
    insert into audit_log (actor_id, action, details)
    values (auth.uid(), 'cafe_created', jsonb_build_object('cafe_id', v_id, 'name', trim(p_name), 'payout_kzt', p_payout_kzt));
  else
    select * into v_old from cafes where id = p_id for update;
    if not found then raise exception 'CAFE_NOT_FOUND'; end if;
    update cafes
       set name = trim(p_name), address = trim(p_address), lat = p_lat, lng = p_lng, payout_kzt = p_payout_kzt,
           opens_hour = p_opens_hour, closes_hour = p_closes_hour, description = coalesce(trim(p_description), ''),
           included_drinks = coalesce(p_included_drinks, '{}'), rating = p_rating
     where id = p_id
    returning id into v_id;
    insert into audit_log (actor_id, action, details)
    values (auth.uid(), 'cafe_updated', jsonb_build_object(
      'cafe_id', v_id, 'name', trim(p_name), 'old_payout_kzt', v_old.payout_kzt, 'payout_kzt', p_payout_kzt));
  end if;
  return v_id;
end
$$;

-- Adds someone who already has an account (found by email or phone) to a café's team, or changes their role.
create function admin_set_staff(p_cafe_id uuid, p_login text, p_role user_role) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_users uuid[];
  v_digits text := regexp_replace(coalesce(p_login, ''), '\D', '', 'g');
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  if p_role is null or p_role not in ('barista', 'manager') then raise exception 'BAD_REQUEST'; end if;
  if not exists (select 1 from cafes where id = p_cafe_id) then raise exception 'CAFE_NOT_FOUND'; end if;
  select array_agg(id) into v_users from auth.users
   where lower(email) = lower(trim(p_login))
      or (length(v_digits) >= 10 and regexp_replace(coalesce(phone, ''), '\D', '', 'g') = v_digits);
  if v_users is null then raise exception 'USER_NOT_FOUND'; end if;
  if array_length(v_users, 1) > 1 then raise exception 'USER_AMBIGUOUS'; end if;

  insert into cafe_staff (cafe_id, user_id, role) values (p_cafe_id, v_users[1], p_role)
  on conflict (cafe_id, user_id) do update set role = excluded.role;
  insert into audit_log (actor_id, action, details)
  values (auth.uid(), 'staff_set', jsonb_build_object('cafe_id', p_cafe_id, 'user_id', v_users[1], 'role', p_role));
  return v_users[1];
end
$$;

create function admin_remove_staff(p_cafe_id uuid, p_user_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  delete from cafe_staff where cafe_id = p_cafe_id and user_id = p_user_id;
  if not found then raise exception 'USER_NOT_FOUND'; end if;
  insert into audit_log (actor_id, action, details)
  values (auth.uid(), 'staff_removed', jsonb_build_object('cafe_id', p_cafe_id, 'user_id', p_user_id));
end
$$;

-- Ids in audit details are converted only when they look like one, so an odd value can't break the log.
create function _uuid_or_null(p text) returns uuid
language sql immutable set search_path = public as $$
  select case when p ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then p::uuid end;
$$;

-- The log, newest first, with who did it and whom / which café it is about (names as they are now).
create function admin_audit(p_limit int default 100) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'NOT_ADMIN'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.id desc) from (
      select a.id, a.action, a.details, a.created_at, a.actor_id, u.email as actor_email, p.full_name as actor_name,
             coalesce(tp.full_name, tu.email, tp.phone) as person_name, c.name as cafe_name
        from audit_log a
        left join auth.users u on u.id = a.actor_id
        left join profiles p on p.id = a.actor_id
        left join redemptions r on r.id = _uuid_or_null(a.details->>'redemption_id')
        left join subscriptions s on s.id = _uuid_or_null(a.details->>'subscription_id')
        left join profiles tp on tp.id = coalesce(_uuid_or_null(a.details->>'user_id'), r.user_id, s.user_id)
        left join auth.users tu on tu.id = tp.id
        left join cafes c on c.id = coalesce(_uuid_or_null(a.details->>'cafe_id'), r.cafe_id)
       order by a.id desc limit least(greatest(coalesce(p_limit, 100), 1), 500)) x), '[]');
end
$$;

-- ---------- row-level security ----------
-- (select auth.uid()) and (select is_admin()) are worked out once per query, not once per row.

alter table app_settings enable row level security;
alter table profiles enable row level security;
alter table plans enable row level security;
alter table cafes enable row level security;
alter table cafe_staff enable row level security;
alter table subscriptions enable row level security;
alter table payments enable row level security;
alter table qr_tokens enable row level security;
alter table redemptions enable row level security;
alter table credit_ledger enable row level security;
alter table payouts enable row level security;
alter table partner_ledger enable row level security;
alter table audit_log enable row level security;

-- Public catalogue.
create policy "plans are public" on plans for select using (true);
create policy "cafes are public" on cafes for select using (true);

-- Customers see their own data.
create policy "own profile" on profiles for select using (id = (select auth.uid()) or (select is_admin()));
create policy "edit own profile" on profiles for update
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy "own subscriptions" on subscriptions for select using (user_id = (select auth.uid()) or (select is_admin()));
create policy "own payments" on payments for select using (user_id = (select auth.uid()) or (select is_admin()));
create policy "own cup history" on credit_ledger for select using (
  (select is_admin()) or exists (select 1 from subscriptions s where s.id = subscription_id and s.user_id = (select auth.uid())));
create policy "own qr codes" on qr_tokens for select using (user_id = (select auth.uid()));

-- Cups: the customer, the café's staff, the team.
create policy "redemptions for customer and cafe" on redemptions for select
  using (user_id = (select auth.uid()) or is_cafe_staff(cafe_id) or (select is_admin()));

-- Café team and money: that café's managers and the team.
create policy "cafe team" on cafe_staff for select
  using (user_id = (select auth.uid()) or is_cafe_manager(cafe_id) or (select is_admin()));
create policy "cafe money" on partner_ledger for select using (is_cafe_manager(cafe_id) or (select is_admin()));
create policy "cafe payouts" on payouts for select using (is_cafe_manager(cafe_id) or (select is_admin()));

-- app_settings and audit_log have no policies and no grants: only functions and the service key read them.

-- ---------- what the apps may read ----------
-- New Supabase projects give the API roles no table access, so this is the complete list. Writes all go
-- through the functions above, except a person's own name.

grant select on plans to anon, authenticated;
grant select (id, name, address, lat, lng, rating, opens_hour, closes_hour, description, included_drinks, accepting,
              created_at) on cafes to anon, authenticated; -- not payout_kzt
grant select on profiles, subscriptions, payments, qr_tokens, cafe_staff, credit_ledger, partner_ledger, payouts
  to authenticated;
grant select (id, token, user_id, subscription_id, cafe_id, cups_left_after, status, created_at)
  on redemptions to authenticated; -- not the café's rate, not who served
grant update (full_name) on profiles to authenticated;

-- ---------- who may run which function ----------
-- Every function first loses all API access (older Supabase projects grant it by default). Then:
--   logged-in users get the app and team functions (each checks the person's role itself);
--   internal helpers (named _..., and the sign-up trigger) stay closed to every API role;
--   logged-out visitors get only public_settings.
do $$
declare
  f record;
begin
  for f in select p.oid::regprocedure as sig, p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
    if f.proname not like '\_%' and f.proname <> 'handle_new_user' then
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;
end
$$;

grant execute on function public_settings() to anon;
