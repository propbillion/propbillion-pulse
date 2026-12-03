-- PropBillion Pulse - whistleblower two-way (still anonymous) chat
--
-- Run this ONCE in Supabase Dashboard -> SQL Editor, after the existing
-- whistleblower_feedback table already exists. Safe to re-run.
--
-- Design: a report stays anonymous - no name, no login, no device link.
-- At submission the app generates a random "return code" shown only to
-- the reporter once; only a SHA-256 hash of it is stored. To check for a
-- reply or send a follow-up, the reporter re-enters that code. Nobody,
-- owner included, can look a report up without the code - the code IS
-- the only key. All DB access for this goes through SECURITY DEFINER
-- functions below (never direct table access by anon), so RLS on the
-- base table doesn't need to be loosened for this feature.

alter table whistleblower_feedback
  add column if not exists return_code_hash text,
  add column if not exists thread jsonb not null default '[]'::jsonb;

create index if not exists whistleblower_feedback_return_code_hash_idx
  on whistleblower_feedback(return_code_hash);

-- Submit a report (replaces a plain insert so the return code hash is
-- captured atomically with it).
create or replace function wb_submit(p_answers jsonb, p_return_code_hash text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  new_id uuid;
begin
  insert into whistleblower_feedback(answers, return_code_hash, thread)
  values (p_answers, p_return_code_hash, '[]'::jsonb)
  returning id into new_id;
  return new_id;
end;
$$;

-- Reporter: fetch their own report + thread by return code hash.
create or replace function wb_get_thread(p_return_code_hash text)
returns table(id uuid, submitted_at timestamptz, answers jsonb, thread jsonb)
language sql
security definer
set search_path = public
as $$
  select id, submitted_at, answers, thread
  from whistleblower_feedback
  where return_code_hash = p_return_code_hash;
$$;

-- Reporter: append a follow-up message to their own thread (by code).
create or replace function wb_append_message(p_return_code_hash text, p_text text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  affected int;
begin
  if p_text is null or length(trim(p_text)) = 0 then
    return false;
  end if;
  update whistleblower_feedback
  set thread = thread || jsonb_build_object(
    'from','reporter','text',p_text,'at', (extract(epoch from now())*1000)::bigint
  )
  where return_code_hash = p_return_code_hash;
  get diagnostics affected = row_count;
  return affected > 0;
end;
$$;

-- Owner/admin: reply on a report by its id (admin already authenticates
-- as the shared owner account before calling this - see ensureSbAdmin()
-- in index.html).
create or replace function wb_owner_reply(p_id uuid, p_text text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  affected int;
begin
  if p_text is null or length(trim(p_text)) = 0 then
    return false;
  end if;
  update whistleblower_feedback
  set thread = thread || jsonb_build_object(
    'from','owner','text',p_text,'at', (extract(epoch from now())*1000)::bigint
  )
  where id = p_id;
  get diagnostics affected = row_count;
  return affected > 0;
end;
$$;

grant execute on function wb_submit(jsonb, text) to anon, authenticated;
grant execute on function wb_get_thread(text) to anon, authenticated;
grant execute on function wb_append_message(text, text) to anon, authenticated;
grant execute on function wb_owner_reply(uuid, text) to authenticated;
