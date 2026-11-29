-- Tidy the access rules and functions flagged by Supabase's database advisors.
--
-- Nothing here changes what any user can see or do. The app reads, inserts and
-- updates its own rows and never deletes, so each table gets exactly one
-- policy per action, all keyed to the signed-in user.
--
-- 1. Policies. Every table had picked up two or three overlapping copies of the
--    same rules from successive manual fix scripts (SUPABASE_FIX.sql,
--    RECONCILE_SCHEMA.sql and the migrations), 6 to 9 policies a table. They
--    were all equivalent, but Postgres evaluates every permissive policy on
--    every row. Replaced with one set, scoped to signed-in users, written as
--    `(select auth.uid())` so it is evaluated once per query, not once per row.
--
-- 2. exercise_logs carried two identical unique indexes on
--    (user_id, week_number, day_number, session_number): the
--    exercise_logs_unique_session constraint and the standalone index from
--    20260902120300. The constraint stays; it satisfies the app's
--    onConflict target on its own.
--
-- 3. handle_new_user (creates the profile row on sign-up) and set_updated_at
--    get a fixed search_path, and handle_new_user can no longer be called
--    through the API. Triggers do not need EXECUTE to fire.

begin;

do $$
declare
  t text;
  p record;
begin
  foreach t in array array[
    'profiles', 'bladder_diaries', 'exercise_logs',
    'iciq_results', 'ipaq_results', 'iqol_results'
  ] loop
    for p in
      select policyname from pg_policies
      where schemaname = 'public' and tablename = t
    loop
      execute format('drop policy %I on public.%I', p.policyname, t);
    end loop;
  end loop;
end $$;

-- profiles is keyed by id (= auth.users.id); the rest by user_id.
create policy "Users read own profile" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
create policy "Users insert own profile" on public.profiles
  for insert to authenticated with check ((select auth.uid()) = id);
create policy "Users update own profile" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

do $$
declare
  t text;
begin
  foreach t in array array[
    'bladder_diaries', 'exercise_logs',
    'iciq_results', 'ipaq_results', 'iqol_results'
  ] loop
    execute format(
      'create policy "Users read own rows" on public.%I for select '
      'to authenticated using ((select auth.uid()) = user_id)', t);
    execute format(
      'create policy "Users insert own rows" on public.%I for insert '
      'to authenticated with check ((select auth.uid()) = user_id)', t);
    execute format(
      'create policy "Users update own rows" on public.%I for update '
      'to authenticated using ((select auth.uid()) = user_id) '
      'with check ((select auth.uid()) = user_id)', t);
  end loop;
end $$;

drop index if exists public.exercise_logs_user_week_day_session_key;

-- Both functions were created by hand-run scripts, not by a migration, so a
-- database built from this folder alone may not have them.
do $$
begin
  if to_regprocedure('public.handle_new_user()') is not null then
    alter function public.handle_new_user() set search_path = '';
    revoke execute on function public.handle_new_user()
      from public, anon, authenticated;
  end if;
  if to_regprocedure('public.set_updated_at()') is not null then
    alter function public.set_updated_at() set search_path = '';
  end if;
end $$;

commit;
