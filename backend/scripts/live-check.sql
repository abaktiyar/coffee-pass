-- Live check of the Coffee Pass backend. Everything runs in one block that ends with an error on purpose,
-- so all test rows are rolled back; the error message carries the results.
do $$
declare
  v_cust uuid := gen_random_uuid();
  v_bar uuid := gen_random_uuid();
  r jsonb := '{}';
  v jsonb;
  v_code text;
  v_err text;
  zerno uuid := 'c0ffee00-0000-4000-8000-000000000001';
begin
  -- Setup as the database owner.
  r := r || jsonb_build_object(
    'plans', (select count(*) from plans), 'cafes', (select count(*) from cafes),
    'cron', (select jsonb_agg(schedule || ' ' || command) from cron.job where jobname = 'coffee-pass-nightly-payouts'),
    'anon_functions', (select jsonb_agg(p.proname order by p.proname) from pg_proc p
                        where p.pronamespace = 'public'::regnamespace and has_function_privilege('anon', p.oid, 'execute')),
    'internal_open', (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace
                        and (p.proname like '\_%' or p.proname = 'handle_new_user')
                        and has_function_privilege('authenticated', p.oid, 'execute')),
    'tables_without_rls', (select count(*) from pg_class where relnamespace = 'public'::regnamespace
                             and relkind = 'r' and not relrowsecurity));

  insert into auth.users (id, phone) values (v_cust, '77009990001');
  insert into auth.users (id, email) values (v_bar, 'check.barista@example.com');
  update profiles set full_name = 'Проверка' where id = v_cust;
  update profiles set full_name = 'Бариста', role = 'barista' where id = v_bar;
  insert into cafe_staff (cafe_id, user_id, role) values (zerno, v_bar, 'barista');
  r := r || jsonb_build_object('profiles_made_by_trigger', (select count(*) from profiles where id in (v_cust, v_bar)));

  -- Logged-out visitor.
  execute 'set local role anon';
  perform set_config('request.jwt.claims', '', true);
  r := r || jsonb_build_object('anon_sees_cafes', (select count(*) from cafes),
                               'anon_settings', public_settings());
  begin
    perform issue_qr();
    r := r || '{"anon_issue_qr": "ALLOWED"}';
  exception when others then r := r || jsonb_build_object('anon_issue_qr', sqlerrm);
  end;
  execute 'reset role';

  -- Customer: buy, then a code.
  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', json_build_object('sub', v_cust, 'role', 'authenticated')::text, true);
  v := purchase_subscription('lite');
  r := r || jsonb_build_object('bought', jsonb_build_object('cups_left', v->'cups_left', 'plan', v->'plan'->'title'));
  v := issue_qr();
  v_code := v->>'code';
  r := r || jsonb_build_object('qr_seconds', v->'seconds_left', 'qr_prefix', left(v_code, 14));
  begin
    perform payout_kzt from cafes limit 1;
    r := r || '{"customer_reads_rate": "ALLOWED"}';
  exception when others then r := r || jsonb_build_object('customer_reads_rate', sqlerrm);
  end;
  execute 'reset role';

  -- Barista: scan, today's list, scan again.
  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', json_build_object('sub', v_bar, 'role', 'authenticated')::text, true);
  v := redeem(v_code || E'\n');
  r := r || jsonb_build_object('scan', jsonb_build_object('name', v->'customer_name', 'plan', v->'plan_title',
                               'cups_left', v->'cups_left', 'rate_shown', v ? 'payout_kzt'),
                               'today', jsonb_array_length(cafe_today()), 'my_cafes', my_cafes()->0->'name');
  begin
    perform redeem(v_code);
    r := r || '{"second_scan": "ALLOWED"}';
  exception when others then r := r || jsonb_build_object('second_scan', sqlerrm);
  end;
  execute 'reset role';

  -- Customer: cups after the scan, then delete the account.
  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', json_build_object('sub', v_cust, 'role', 'authenticated')::text, true);
  r := r || jsonb_build_object('cups_after', my_subscription()->'cups_left',
                               'qr_used', qr_status(v_code)->'used', 'payments', jsonb_array_length(my_payments()));
  begin
    perform delete_account();
    r := r || '{"delete_account": "ok"}';
  exception when others then r := r || jsonb_build_object('delete_account', sqlerrm);
  end;
  execute 'reset role';

  r := r || jsonb_build_object(
    'user_left', (select count(*) from auth.users where id = v_cust),
    'cup_kept_for_cafe', (select count(*) from partner_ledger where cafe_id = zerno),
    'nightly_runs', (select _nightly_payouts()));

  raise exception 'RESULT %', r;
end
$$;
