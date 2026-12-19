// Runs the real migrations in an in-memory PostgreSQL (PGlite), with a small stand-in for
// Supabase's auth schema, so the business rules can be tested without Docker or a cloud project.
import { PGlite } from '@electric-sql/pglite';
import { readFileSync, readdirSync } from 'node:fs';

const root = new URL('../supabase/', import.meta.url);

// The parts of Supabase the migrations rely on: roles, auth.users, auth.uid() and default grants.
const SUPABASE_STUB = `
  create role anon;
  create role authenticated;
  create schema auth;
  create table auth.users (id uuid primary key default gen_random_uuid(), phone text, email text,
                           raw_user_meta_data jsonb);
  create function auth.uid() returns uuid language sql stable as $$
    select coalesce(
      nullif(current_setting('request.jwt.claim.sub', true), ''),
      nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'
    )::uuid
  $$;
  grant usage on schema auth, public to anon, authenticated;
  grant execute on function auth.uid() to anon, authenticated;
  -- Worst case from older Supabase projects: every new function is executable by the API roles by name.
  alter default privileges in schema public grant execute on functions to anon, authenticated;
`;
// No default table grants: newer Supabase projects don't give anon/authenticated access to new tables,
// so the migrations must grant what the apps need (found when the live project denied reading plans).

// Sample shops from seed.sql.
export const ZERNO = 'c0ffee00-0000-4000-8000-000000000001';
export const UTRO = 'c0ffee00-0000-4000-8000-000000000002';

export async function freshDb() {
  const db = new PGlite();
  await db.exec(SUPABASE_STUB);
  const migrations = readdirSync(new URL('migrations/', root)).filter(f => f.endsWith('.sql')).sort();
  for (const file of migrations) await db.exec(readFileSync(new URL(`migrations/${file}`, root), 'utf8'));
  await db.exec(readFileSync(new URL('seed.sql', root), 'utf8'));
  return db;
}

// Creates a signed-up user (the trigger makes the profile) and sets name and role.
export async function createUser(db, { name, role = 'customer', phone, email } = {}) {
  const { rows } = await db.query('insert into auth.users (phone, email) values ($1, $2) returning id', [phone ?? null, email ?? null]);
  const id = rows[0].id;
  await db.query('update profiles set full_name = $1, role = $2 where id = $3', [name ?? null, role, id]);
  return id;
}

export async function addStaff(db, cafeId, userId, role = 'barista') {
  await db.query('insert into cafe_staff (cafe_id, user_id, role) values ($1, $2, $3)', [cafeId, userId, role]);
}

// Runs a query the way the apps would: as the "authenticated" role with the user's id,
// or as "anon" (someone with the public key who isn't logged in) when userId is null.
export async function asUser(db, userId, sql, params = []) {
  await db.exec(userId ? 'set role authenticated' : 'set role anon');
  try {
    await db.query("select set_config('request.jwt.claim.sub', $1, false)", [userId ?? '']);
    return await db.query(sql, params);
  } finally {
    await db.exec('reset role');
    await db.query("select set_config('request.jwt.claim.sub', '', false)");
  }
}

// Same as supabase.rpc(name, args) from the apps: named arguments, returns the function's result.
export async function rpc(db, userId, fn, args = {}) {
  const names = Object.keys(args);
  const sql = `select ${fn}(${names.map((n, i) => `${n} => $${i + 1}`).join(', ')}) as result`;
  const { rows } = await asUser(db, userId, sql, Object.values(args));
  return rows[0].result;
}
