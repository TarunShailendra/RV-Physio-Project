# Live testing

A checklist for trying the real app against the real database. Tick each
box. If something doesn't match "Expect", note the step number and what you
saw.

---

## Before you start

1. **Get the latest code and check it builds.**
   ```bash
   flutter pub get
   flutter analyze        # No issues found
   flutter test           # All tests passed
   ```

2. **Start the app in Chrome.**
   ```bash
   flutter run -d chrome --dart-define-from-file=supabase.env.json
   ```
   - Open DevTools with **F12**. The Network tab's "Offline" switch is used
     for the offline tests.
   - Press **r** in the terminal to hot-reload and **q** to quit.

3. **Use test emails you can read.** With Gmail, `you+t1@gmail.com`,
   `you+t2@gmail.com` and so on all arrive in your own inbox, and each counts
   as a new account.

4. **Find out whether email confirmation is on.** Look in Supabase →
   Authentication → Sign In / Providers → Email → "Confirm email". Test 1
   depends on it.

---

## 1. Sign up and log in

| # | Do | Expect |
|---|---|---|
| 1.1 | Sign up with a new email | **Confirmation on:** a "check your email" message, then the login screen with your email filled in. **Off:** straight to profile setup. |
| 1.2 | (Confirmation on) log in before clicking the email link | "Please confirm your email address first…", not the wrong-password message |
| 1.3 | Click the email link, then log in | Profile setup opens |
| 1.4 | Log in with a wrong password | "That email and password do not match an account." |
| 1.5 | Sign up again with the same email | "This email is already registered" |

## 2. Profile

| # | Do | Expect |
|---|---|---|
| 2.1 | Type a name in Kannada script, e.g. ಲಕ್ಷ್ಮಿ | Accepted |
| 2.2 | Enter height `abc`, then `165.5` | `abc` is refused with a message; `165.5` is accepted |
| 2.3 | Turn "Have children" on, fill it in, turn it off, save | Saves. The childbirth answers are not stored. |
| 2.4 | Save the profile | Goes on to the ICIQ |
| 2.5 | Later: Profile → Edit, change the city, Back | Returns to the profile page; the change is kept |

## 3. Questionnaires

| # | Do | Expect |
|---|---|---|
| 3.1 | ICIQ: try Next without answering | "Please complete all questions" |
| 3.2 | Finish the ICIQ | Shows your severity, then the IPAQ |
| 3.3 | IPAQ: walking 3 days 1 h, Next, moderate 2 days 30 min, **Back** | Walking still shows 1 h 0 min, not moderate's numbers |
| 3.4 | IPAQ: type `1.5` or `45` in hours | Refused with a message |
| 3.5 | Finish the IPAQ | The dashboard opens; the Exercise tab now shows your programme |

**Getting a different programme:** a low ICIQ score (rare, small leaks, little
bother) with high activity gives mild/high, the hardest programme. High leak
scores give severe. Use a separate test account for each programme you want to
see.

## 4. Exercises

| # | Do | Expect |
|---|---|---|
| 4.1 | Open the first item (slow squeeze) | Video at the top, instructions below, a timer |
| 4.2 | Press Start | "Get into position" (no number), then the hold countdown with the video paused, then "Return to start" |
| 4.3 | Open a two-sided exercise (pelvic rotations, rep 1 then rep 2) | The video alternates sides |
| 4.4 | Open clamshells | The video loops on its own; no timer |
| 4.5 | Item with 2 sets | Shows "Set 1 / 2" |
| 4.6 | Close the sheet mid-timer, reopen it | The timer is paused, not lost |
| 4.7 | Tap **Mark as done** twice quickly | Saved once; the sheet closes once |
| 4.8 | DevTools → Offline, mark an item done | An error message; the item stays unticked. Switch back to online. |
| 4.9 | Mark a few items done, **close the tab, start the app again** | The same items are still ticked (this was the main bug) |
| 4.10 | Finish every item of every day in week 1 (tip: "Mark as done" works without running the timer) | Week 2 unlocks, and the app asks for the I-QOL. No blank screen. |

## 5. I-QOL, dashboard and diary

| # | Do | Expect |
|---|---|---|
| 5.1 | I-QOL: try submitting without setting severity and frequency | Blocked until both are set |
| 5.2 | I-QOL: set the duration to 0 years 0 months | Reads "Less than a month" and is accepted |
| 5.3 | Dashboard | Adherence, the current week and "x/y days" match what you ticked |
| 5.4 | Diary: add entries on days 1–3, tick "Can't measure" on one | The ml box empties |
| 5.5 | Diary: tap Submit twice quickly | Saved once |
| 5.6 | Leave the diary and come back | The entries are still there |

## 6. Language, offline and two patients

| # | Do | Expect |
|---|---|---|
| 6.1 | Profile → language → Kannada, visit every tab | No English on the screens. Exercise names and instructions are the known exception: they are English only for now. |
| 6.2 | DevTools → Offline, then reload the page | The app opens (after at most ~8 s). You are **not** sent back to profile setup or the ICIQ. |
| 6.3 | Go back online, open Exercise or Assessment | Your own programme and ticks appear (use Retry if it's offered) |
| 6.4 | Log out, log in as a second test account | None of the first patient's data shows anywhere |

## 7. On an Android phone

1. Turn on Developer options and USB debugging on the phone, connect it, and
   run `flutter devices` to see its id.
2. Run `flutter run -d <id> --dart-define-from-file=supabase.env.json`.
   Repeat 4.1–4.4 (videos), 4.9 and 6.1.
3. **Release build:**
   ```bash
   flutter build apk --release --dart-define-from-file=supabase.env.json
   ```
   Install `build/app/outputs/flutter-apk/app-release.apk` and check that
   login and saving work. This catches release-only problems, like the missing
   internet permission that was just fixed.
4. Check that music from another app keeps playing while an exercise video plays.

---

## Check the database

In Supabase, open the **Table Editor**, or run this in the **SQL Editor**
(replace the email):

```sql
select
  (select count(*) from exercise_logs  where user_id = u.id) as exercise_rows,
  (select count(*) from iciq_results   where user_id = u.id) as iciq_rows,
  (select count(*) from ipaq_results   where user_id = u.id) as ipaq_rows,
  (select count(*) from iqol_results   where user_id = u.id) as iqol_rows,
  (select count(*) from bladder_diaries where user_id = u.id) as diaries
from auth.users u where u.email = 'you+t1@gmail.com';
```

Expect:
- `exercise_rows` = the number of items you ticked;
- `iciq_rows` and `ipaq_rows` = 1 each;
- one diary.

## Clean up

In Supabase → **Authentication → Users**, delete each test account. That
removes its profile and every row it created.
