-- Email sign-up (Dec 2026): the apps send the person's name with the sign-up (user metadata full_name), so the
-- profile has it from the start, also when the email still has to be confirmed and there is no session yet.
-- Trimmed, empty treated as none, at most 80 characters.
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, phone, full_name)
  values (new.id, new.phone, left(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), 80));
  return new;
end
$$;

revoke execute on function handle_new_user() from public, anon, authenticated;
