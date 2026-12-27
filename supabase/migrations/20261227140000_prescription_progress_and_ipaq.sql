begin;

-- Preserve existing rows as legacy records. Identified prescriptions at the
-- same slot can now have independent completion records.
alter table public.exercise_logs add column prescription_key text not null default '';
alter table public.exercise_logs drop constraint if exists exercise_logs_unique_session;
drop index if exists public.exercise_logs_user_week_day_session_key;
alter table public.exercise_logs add constraint exercise_logs_unique_prescription
  unique (user_id, week_number, day_number, session_number, prescription_key);

-- Match the app's deployed IPAQ classification, including earlier answers.
alter table public.ipaq_results drop column activity_level;
alter table public.ipaq_results add column activity_level text
  generated always as (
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
  ) stored;

commit;
