-- PropBillion Pulse - Supabase data-layer schema
--
-- Run this ONCE in Supabase Dashboard -> SQL Editor (your project:
-- https://xfrvjhrxojosnhwntski.supabase.co) before using the app with
-- the new cross-device sync. Safe to re-run (idempotent).
--
-- Design: every table is a simple (id, ...indexed columns, data jsonb,
-- updated_at) blob store. This mirrors the Firestore document shape the
-- app's data-access functions (getEmployees/putRecord/getRequests/etc.
-- in index.html) were originally written against, so the JS only had to
-- swap its backend calls, not its data model. "data" holds the full
-- record as the app builds it - no need to keep this schema in lockstep
-- with every field the app adds later.
--
-- Auth model (v1): the app signs in as a single shared owner account
-- (CONFIG.SUPABASE_OWNER_EMAIL / SUPABASE_OWNER_PASSWORD, same one
-- already used for the whistleblower feature) on every device - there is
-- no per-employee Supabase Auth user. RLS below simply requires "some
-- authenticated session", which in practice means "this owner account".
-- This matches the app's existing login model (employees authenticate
-- via its own passHash system, not Supabase Auth) and is a reasonable
-- v1 given everyone using the app is internal staff. Tightening this to
-- per-employee row-level access would need a real Supabase Auth user per
-- employee - flagged as a later improvement, not done here.

create table if not exists pulse_employees (
  id text primary key,
  data jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists pulse_attendance (
  id text primary key,            -- empId || '__' || dateKey, matches recId() in index.html
  emp_id text not null,
  date text not null,
  data jsonb not null,
  updated_at timestamptz not null default now()
);
create index if not exists pulse_attendance_emp_id_idx on pulse_attendance(emp_id);
create index if not exists pulse_attendance_date_idx on pulse_attendance(date);

create table if not exists pulse_requests (
  id text primary key,
  emp_id text,
  created_at bigint,
  data jsonb not null,
  updated_at timestamptz not null default now()
);
create index if not exists pulse_requests_emp_id_idx on pulse_requests(emp_id);

create table if not exists pulse_meta (
  id text primary key,            -- currently only one row: id='config'
  data jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists pulse_live (
  emp_id text primary key,
  data jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists pulse_recyclebin (
  id text primary key,
  deleted_at bigint,
  data jsonb not null
);

create table if not exists pulse_usage (
  id text primary key,
  at bigint,
  data jsonb not null
);
create index if not exists pulse_usage_at_idx on pulse_usage(at desc);

create table if not exists pulse_notifications (
  id text primary key,
  to_emp_id text,                 -- null = owner's inbox
  created_at bigint,
  data jsonb not null
);
create index if not exists pulse_notifications_to_idx on pulse_notifications(to_emp_id);
create index if not exists pulse_notifications_created_idx on pulse_notifications(created_at desc);

-- RLS: enable on every table, allow any authenticated session (the
-- shared owner login) full access. Anonymous (anon key with no signed-in
-- session) gets nothing.
alter table pulse_employees  enable row level security;
alter table pulse_attendance enable row level security;
alter table pulse_requests   enable row level security;
alter table pulse_meta       enable row level security;
alter table pulse_live       enable row level security;
alter table pulse_recyclebin enable row level security;
alter table pulse_usage      enable row level security;
alter table pulse_notifications enable row level security;

do $$
declare
  t text;
begin
  for t in select unnest(array[
    'pulse_employees','pulse_attendance','pulse_requests',
    'pulse_meta','pulse_live','pulse_recyclebin','pulse_usage',
    'pulse_notifications'
  ])
  loop
    execute format('drop policy if exists "authenticated_full_access" on %I;', t);
    execute format(
      'create policy "authenticated_full_access" on %I for all to authenticated using (true) with check (true);',
      t
    );
  end loop;
end $$;
