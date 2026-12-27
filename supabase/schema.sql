-- The RV Physio database schema: everything the app needs, in one file.
--
-- USE THIS TO SET UP A NEW SUPABASE PROJECT. Open the project's SQL Editor,
-- paste this whole file and run it once. Then mark the migrations as applied
-- so `supabase db push` never re-runs them (see docs/SETUP.md, step 4).
--
-- Why a separate file: the live database was shaped partly by SQL run by
-- hand, so supabase/migrations/ on its own does not rebuild it (it lacks the
-- computed score columns and the sign-up trigger). This file is a snapshot of
-- the live schema taken on 2026-11-29, including the clean-up in migration
-- 20261128120000 and the additions in 20261219120000. When you change the
-- schema, add a migration AND update this file to match.
--
-- Score columns (iciq_score, severity, *_met, activity_level, iqol_score) are
-- computed by the database from the answers; the app never writes them.


create table public.profiles (
  id uuid not null,
  occupation text,
  incontinence_type text,
  symptom_duration_months integer,
  has_sought_treatment boolean default false,
  profile_completed_at timestamp with time zone,
  email text,
  marital_status text,
  has_children boolean,
  delivery_type text,
  children_ages text,
  full_name text,
  childbirth_pain_level integer,
  height_cm numeric,
  weight_kg numeric,
  has_diabetes boolean,
  has_hypertension boolean,
  date_of_birth date,
  gender text,
  phone text,
  language text default 'en'::text,
  created_at timestamp with time zone default now(),
  updated_at timestamp with time zone default now(),
  city text,
  constraint profiles_pkey PRIMARY KEY (id),
  constraint profiles_email_key UNIQUE (email),
  constraint profiles_childbirth_pain_level_check CHECK (((childbirth_pain_level >= 0) AND (childbirth_pain_level <= 10))),
  constraint profiles_gender_check CHECK ((gender = ANY (ARRAY['Female'::text, 'Male'::text, 'Non-binary'::text, 'Prefer not to say'::text]))),
  constraint profiles_language_check CHECK ((language = ANY (ARRAY['en'::text, 'kn'::text]))),
  constraint profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE
);

create table public.iciq_results (
  id uuid default gen_random_uuid() not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  user_id uuid not null,
  leak_frequency integer,
  leak_amount integer,
  life_interference integer,
  when_leaks text[],
  iciq_score integer generated always as (((leak_frequency + leak_amount) + life_interference)) stored,
  severity text generated always as (
CASE
    WHEN ((((leak_frequency + leak_amount) + life_interference) >= 0) AND (((leak_frequency + leak_amount) + life_interference) <= 7)) THEN 'mild'::text
    WHEN ((((leak_frequency + leak_amount) + life_interference) >= 8) AND (((leak_frequency + leak_amount) + life_interference) <= 14)) THEN 'moderate'::text
    ELSE 'severe'::text
END) stored,
  submitted_at timestamp with time zone default now(),
  constraint iciq_results_pkey PRIMARY KEY (id),
  constraint iciq_results_leak_amount_check CHECK ((leak_amount = ANY (ARRAY[0, 2, 4, 6]))),
  constraint iciq_results_leak_frequency_check CHECK (((leak_frequency >= 0) AND (leak_frequency <= 5))),
  constraint iciq_results_life_interference_check CHECK (((life_interference >= 0) AND (life_interference <= 10))),
  constraint iciq_results_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE
);

create table public.ipaq_results (
  id uuid default gen_random_uuid() not null,
  moderate_mins integer default 0,
  vigorous_days integer,
  vigorous_hours integer default 0,
  vigorous_mins integer default 0,
  walk_met numeric generated always as (((3.3 * (((walk_hours * 60) + walk_mins))::numeric) * (walk_days)::numeric)) stored,
  moderate_met numeric generated always as (((4.0 * (((moderate_hours * 60) + moderate_mins))::numeric) * (moderate_days)::numeric)) stored,
  vigorous_met numeric generated always as (((8.0 * (((vigorous_hours * 60) + vigorous_mins))::numeric) * (vigorous_days)::numeric)) stored,
  total_met numeric generated always as (((((3.3 * (((walk_hours * 60) + walk_mins))::numeric) * (walk_days)::numeric) + ((4.0 * (((moderate_hours * 60) + moderate_mins))::numeric) * (moderate_days)::numeric)) + ((8.0 * (((vigorous_hours * 60) + vigorous_mins))::numeric) * (vigorous_days)::numeric))) stored,
  activity_level text generated always as (
  case
    when coalesce(vigorous_days, 0) >= 3 and (
        33 * (coalesce(walk_hours, 0)::numeric * 60 + coalesce(walk_mins, 0)) * coalesce(walk_days, 0) +
        40 * (coalesce(moderate_hours, 0)::numeric * 60 + coalesce(moderate_mins, 0)) * coalesce(moderate_days, 0) +
        80 * (coalesce(vigorous_hours, 0)::numeric * 60 + coalesce(vigorous_mins, 0)) * coalesce(vigorous_days, 0)
    ) >= 15000 then 'high'
    when (coalesce(walk_days, 0) + coalesce(moderate_days, 0) + coalesce(vigorous_days, 0)) >= 7 and (
        33 * (coalesce(walk_hours, 0)::numeric * 60 + coalesce(walk_mins, 0)) * coalesce(walk_days, 0) +
        40 * (coalesce(moderate_hours, 0)::numeric * 60 + coalesce(moderate_mins, 0)) * coalesce(moderate_days, 0) +
        80 * (coalesce(vigorous_hours, 0)::numeric * 60 + coalesce(vigorous_mins, 0)) * coalesce(vigorous_days, 0)
    ) >= 30000 then 'high'
    when coalesce(vigorous_days, 0) >= 3 and (coalesce(vigorous_hours, 0)::numeric * 60 + coalesce(vigorous_mins, 0)) >= 20 then 'moderate'
    when coalesce(moderate_days, 0) >= 5 and (coalesce(moderate_hours, 0)::numeric * 60 + coalesce(moderate_mins, 0)) >= 30 then 'moderate'
    when coalesce(walk_days, 0) >= 5 and (coalesce(walk_hours, 0)::numeric * 60 + coalesce(walk_mins, 0)) >= 30 then 'moderate'
    when (coalesce(walk_days, 0) + coalesce(moderate_days, 0) + coalesce(vigorous_days, 0)) >= 5 and (
        33 * (coalesce(walk_hours, 0)::numeric * 60 + coalesce(walk_mins, 0)) * coalesce(walk_days, 0) +
        40 * (coalesce(moderate_hours, 0)::numeric * 60 + coalesce(moderate_mins, 0)) * coalesce(moderate_days, 0) +
        80 * (coalesce(vigorous_hours, 0)::numeric * 60 + coalesce(vigorous_mins, 0)) * coalesce(vigorous_days, 0)
    ) >= 6000 then 'moderate'
    else 'low'
  end
  ) stored,
  submitted_at timestamp with time zone default now(),
  user_id uuid not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  sitting_hours integer default 0,
  sitting_mins integer default 0,
  walk_days integer,
  walk_hours integer default 0,
  walk_mins integer default 0,
  moderate_days integer,
  moderate_hours integer default 0,
  constraint ipaq_results_pkey PRIMARY KEY (id),
  constraint ipaq_results_moderate_days_check CHECK (((moderate_days >= 0) AND (moderate_days <= 7))),
  constraint ipaq_results_vigorous_days_check CHECK (((vigorous_days >= 0) AND (vigorous_days <= 7))),
  constraint ipaq_results_walk_days_check CHECK (((walk_days >= 0) AND (walk_days <= 7))),
  -- Days chosen means some time given; times within a day. (NOT VALID on the
  -- live database, where older rows predate them.)
  constraint ipaq_results_time_given CHECK (
    (coalesce(walk_days, 0) = 0 or coalesce(walk_hours, 0) * 60 + coalesce(walk_mins, 0) > 0)
    and (coalesce(moderate_days, 0) = 0 or coalesce(moderate_hours, 0) * 60 + coalesce(moderate_mins, 0) > 0)
    and (coalesce(vigorous_days, 0) = 0 or coalesce(vigorous_hours, 0) * 60 + coalesce(vigorous_mins, 0) > 0)),
  constraint ipaq_results_time_ranges CHECK (
    walk_hours between 0 and 16 and moderate_hours between 0 and 16 and vigorous_hours between 0 and 16
    and walk_mins between 0 and 59 and moderate_mins between 0 and 59 and vigorous_mins between 0 and 59
    and sitting_hours between 0 and 24 and sitting_mins between 0 and 59),
  constraint ipaq_results_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE
);

create table public.iqol_results (
  id uuid default gen_random_uuid() not null,
  q8 integer,
  q9 integer,
  q10 integer,
  q11 integer,
  q12 integer,
  q13 integer,
  q14 integer,
  q15 integer,
  q16 integer,
  q17 integer,
  user_id uuid not null,
  q18 integer,
  q19 integer,
  q20 integer,
  q21 integer,
  q22 integer,
  duration_years integer default 0,
  duration_months integer default 0,
  severity integer,
  stress_leak boolean default false,
  urge_leak boolean default false,
  q1 integer,
  freq_code integer,
  iqol_score numeric generated always as ((((((((((((((((((((((((((COALESCE(q1, 1) + COALESCE(q2, 1)) + COALESCE(q3, 1)) + COALESCE(q4, 1)) + COALESCE(q5, 1)) + COALESCE(q6, 1)) + COALESCE(q7, 1)) + COALESCE(q8, 1)) + COALESCE(q9, 1)) + COALESCE(q10, 1)) + COALESCE(q11, 1)) + COALESCE(q12, 1)) + COALESCE(q13, 1)) + COALESCE(q14, 1)) + COALESCE(q15, 1)) + COALESCE(q16, 1)) + COALESCE(q17, 1)) + COALESCE(q18, 1)) + COALESCE(q19, 1)) + COALESCE(q20, 1)) + COALESCE(q21, 1)) + COALESCE(q22, 1)))::numeric - 22.0) / 88.0) * (100)::numeric)) stored,
  submitted_at timestamp with time zone default now(),
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  q2 integer,
  q3 integer,
  q4 integer,
  q5 integer,
  q6 integer,
  q7 integer,
  constraint iqol_results_pkey PRIMARY KEY (id),
  constraint iqol_answers_range CHECK ((((q1 >= 1) AND (q1 <= 5)) AND ((q2 >= 1) AND (q2 <= 5)) AND ((q3 >= 1) AND (q3 <= 5)) AND ((q4 >= 1) AND (q4 <= 5)) AND ((q5 >= 1) AND (q5 <= 5)) AND ((q6 >= 1) AND (q6 <= 5)) AND ((q7 >= 1) AND (q7 <= 5)) AND ((q8 >= 1) AND (q8 <= 5)) AND ((q9 >= 1) AND (q9 <= 5)) AND ((q10 >= 1) AND (q10 <= 5)) AND ((q11 >= 1) AND (q11 <= 5)) AND ((q12 >= 1) AND (q12 <= 5)) AND ((q13 >= 1) AND (q13 <= 5)) AND ((q14 >= 1) AND (q14 <= 5)) AND ((q15 >= 1) AND (q15 <= 5)) AND ((q16 >= 1) AND (q16 <= 5)) AND ((q17 >= 1) AND (q17 <= 5)) AND ((q18 >= 1) AND (q18 <= 5)) AND ((q19 >= 1) AND (q19 <= 5)) AND ((q20 >= 1) AND (q20 <= 5)) AND ((q21 >= 1) AND (q21 <= 5)) AND ((q22 >= 1) AND (q22 <= 5)))),
  constraint iqol_results_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE
);

create table public.exercise_logs (
  id uuid default gen_random_uuid() not null,
  hold_seconds integer,
  rest_seconds integer,
  session_number integer default 1 not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  exercise_key text,
  prescription_key text not null default '',
  user_id uuid not null,
  week_number integer,
  day_number integer,
  completed boolean default false,
  duration_seconds integer default 0,
  completed_at timestamp with time zone default now(),
  exercise_name text not null,
  reps integer,
  constraint exercise_logs_pkey PRIMARY KEY (id),
  constraint exercise_logs_unique_prescription UNIQUE (user_id, week_number, day_number, session_number, prescription_key),
  constraint exercise_logs_day_number_check CHECK (((day_number >= 1) AND (day_number <= 7))),
  constraint exercise_logs_session_number_check CHECK (((session_number >= 1) AND (session_number <= 30))),
  constraint exercise_logs_week_number_check CHECK (((week_number >= 1) AND (week_number <= 8))),
  constraint exercise_logs_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE
);

create table public.bladder_diaries (
  id uuid default gen_random_uuid() not null,
  user_id uuid not null,
  diary jsonb default '{}'::jsonb not null,
  submitted_at timestamp with time zone default now() not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  constraint bladder_diaries_pkey PRIMARY KEY (id),
  constraint bladder_diaries_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE
);

-- Creates the empty profile row when someone signs up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id) values (new.id);
  return new;
end;
$$;
revoke execute on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Lets a signed-in patient delete their own account (Profile tab). Every
-- table cascades from auth.users, so all their data goes with it.
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := (select auth.uid());
begin
  if caller is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  delete from auth.users where id = caller;
end;
$$;
revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- Keeps updated_at current on every table.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger set_profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();
create trigger set_iciq_results_updated_at before update on public.iciq_results
  for each row execute function public.set_updated_at();
create trigger set_ipaq_results_updated_at before update on public.ipaq_results
  for each row execute function public.set_updated_at();
create trigger set_iqol_results_updated_at before update on public.iqol_results
  for each row execute function public.set_updated_at();
create trigger set_exercise_logs_updated_at before update on public.exercise_logs
  for each row execute function public.set_updated_at();
create trigger set_bladder_diaries_updated_at before update on public.bladder_diaries
  for each row execute function public.set_updated_at();

-- Indexes for the "this patient's newest rows" lookups the app makes.
CREATE INDEX bladder_diaries_user_submitted_idx ON public.bladder_diaries USING btree (user_id, submitted_at DESC);
CREATE INDEX exercise_logs_user_completed_idx ON public.exercise_logs USING btree (user_id, completed);
CREATE INDEX iciq_results_user_id_idx ON public.iciq_results USING btree (user_id, created_at DESC);
CREATE INDEX ipaq_results_user_id_idx ON public.ipaq_results USING btree (user_id, created_at DESC);
CREATE INDEX iqol_results_user_id_idx ON public.iqol_results USING btree (user_id, created_at DESC);

-- Access rules: a signed-in patient can read, add and update only their own
-- rows. Nobody can delete through the API.
alter table public.profiles enable row level security;
alter table public.iciq_results enable row level security;
alter table public.ipaq_results enable row level security;
alter table public.iqol_results enable row level security;
alter table public.exercise_logs enable row level security;
alter table public.bladder_diaries enable row level security;

create policy "Users read own profile" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
create policy "Users insert own profile" on public.profiles
  for insert to authenticated with check ((select auth.uid()) = id);
create policy "Users update own profile" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

create policy "Users read own rows" on public.bladder_diaries
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Users insert own rows" on public.bladder_diaries
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Users update own rows" on public.bladder_diaries
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Users read own rows" on public.exercise_logs
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Users insert own rows" on public.exercise_logs
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Users update own rows" on public.exercise_logs
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Users read own rows" on public.iciq_results
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Users insert own rows" on public.iciq_results
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Users update own rows" on public.iciq_results
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Users read own rows" on public.ipaq_results
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Users insert own rows" on public.ipaq_results
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Users update own rows" on public.ipaq_results
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "Users read own rows" on public.iqol_results
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Users insert own rows" on public.iqol_results
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Users update own rows" on public.iqol_results
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
