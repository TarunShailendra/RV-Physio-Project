-- Account deletion, and checks that keep impossible IPAQ answers out.
--
-- 1. delete_my_account(): lets a signed-in patient delete their own account
--    from the app's Profile tab. It deletes their login (auth.users); every
--    table cascades from it (profiles directly, the rest through profiles or
--    auth.users), so all their data goes with it. Only the caller's own
--    account can be deleted, and only by a signed-in caller.
--
-- 2. IPAQ checks. Most saved answers had activity days but 0 hours and
--    0 minutes, which scores as no activity, and one had 24 hours a day of
--    every activity. The app now refuses both; these checks make the database
--    refuse them too. They are NOT VALID: existing rows are left as they are
--    and only new or changed rows are checked.

begin;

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

-- Dropped first so the file can safely be run again.
alter table public.ipaq_results
  drop constraint if exists ipaq_results_time_given,
  drop constraint if exists ipaq_results_time_ranges;

alter table public.ipaq_results
  add constraint ipaq_results_time_given check (
    (coalesce(walk_days, 0) = 0
      or coalesce(walk_hours, 0) * 60 + coalesce(walk_mins, 0) > 0)
    and (coalesce(moderate_days, 0) = 0
      or coalesce(moderate_hours, 0) * 60 + coalesce(moderate_mins, 0) > 0)
    and (coalesce(vigorous_days, 0) = 0
      or coalesce(vigorous_hours, 0) * 60 + coalesce(vigorous_mins, 0) > 0)
  ) not valid,
  add constraint ipaq_results_time_ranges check (
    walk_hours between 0 and 16
    and moderate_hours between 0 and 16
    and vigorous_hours between 0 and 16
    and walk_mins between 0 and 59
    and moderate_mins between 0 and 59
    and vigorous_mins between 0 and 59
    and sitting_hours between 0 and 24
    and sitting_mins between 0 and 59
  ) not valid;

commit;
