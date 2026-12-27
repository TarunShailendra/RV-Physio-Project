# RV Physio

A Flutter app that guides women with urinary incontinence through an 8-week,
home-based pelvic floor exercise programme. Patients fill in three standard
questionnaires, get a programme matched to their answers, follow animated
exercise videos with a built-in timer, and keep a bladder diary. Everything is
saved to Supabase. The app is in English and Kannada.

---

**Why it exists:** pelvic floor muscle training works, but patients doing it
alone at home don't know if they're doing it right, and don't stick with it.
The app gives them a programme sized to their condition, shows every exercise,
times every hold, and records what they actually did. A view for the
physiotherapist to follow each patient's progress is planned; it isn't built
yet.

**Status:** a working pilot. All features below are built and tested. See
[section 8](#8-before-a-public-release) for what's left before a public
release.

---

## 1. Run it

**First time? Follow [docs/SETUP.md](docs/SETUP.md).** It goes step by step
from installing Flutter to running on Chrome, Android, iPhone or Windows,
including setting up your own Supabase database.

Already set up:

```bash
flutter pub get
flutter run -d chrome --web-port 3000 --dart-define-from-file=supabase.env.json
```

`supabase.env.json` holds the database URL and key. It is gitignored: never
commit it. To test every flow by hand, follow **[TESTING.md](TESTING.md)**.

---

## 2. What a patient does

```
Sign up → Profile → ICIQ → IPAQ → Exercise programme (8 weeks) → I-QOL after week 1
                                         │
                       Dashboard · Bladder diary · Education
```

| Step | Screen | What happens |
|---|---|---|
| 1 | Sign up / Log in | Email and password. A new patient goes on to profile setup. "Forgot password?" emails a reset link. |
| 2 | Profile setup | Name, date of birth, health history. Required before anything else. |
| 3 | **ICIQ-UI SF** | Leak frequency, amount and impact give a score from 0 to 21, banded as mild (0–7), moderate (8–14) or severe (15–21). |
| 4 | **IPAQ** | Physical activity gives a MET total, banded as low, moderate or high. |
| 5 | Exercise | The ICIQ band and IPAQ level pick 1 of 7 programmes. Each day is a checklist; each exercise has a video, instructions and a timer. Finishing a week unlocks the next. |
| 6 | **I-QOL** | Quality-of-life questionnaire, opened once week 1 is complete. |
| — | Dashboard | Adherence, the current week and scores. |
| — | Bladder diary | Three days of fluid intake, voids and leaks. |
| — | Education | Six short articles. |

**Who can see which screen** is decided in one place:
`lib/core/routing/redirect_policy.dart`. It checks, in order: signed in? →
profile done? → ICIQ done? → IPAQ done? → I-QOL due?

---

## 3. Folder map

```
lib/
  main.dart            Starts Supabase, creates every notifier, wires sign-in/sign-out
  app.dart             Routes (GoRouter) and theme
  core/
    brand/             The logo and the opening animation (splash_gate.dart)
    routing/           redirect_policy.dart — who may go where
    errors/            error_reporting.dart — where uncaught errors go (crash reporting hook)
    locale/            English / Kannada switch (saved on the device)
    theme/             Colours, glass-style widgets
    widgets/           Bottom navigation bar
    utils/             Small helpers (dates, reading Supabase rows)
  features/            One folder per part of the app
    auth/              Login, sign-up, forgot password, session, error messages
    profile/           Profile setup, profile page (incl. delete account), validation
    assessment/        ICIQ, IPAQ, I-QOL screens, scoring models, results loader
    exercise/          The programme (see below)
    dashboard/         Progress and adherence
    bladder_diary/     Diary screen and the on-device draft
    education/         Articles
    reassessment/      Placeholder for the end-of-programme reassessment
  l10n/                app_en.arb and app_kn.arb, every on-screen string in both languages

assets/videos/         20 exercise demonstration videos (MP4, about 1.4 MB in all)
assets/thumbs/         A still from each video, for the day's list
supabase/schema.sql    The whole database in one file (use this for a new project)
supabase/migrations/   The history of database changes, in order
.github/workflows/     ci.yml — analyze and test on every push and pull request
tool/                  Python scripts that generate code and videos (section 5)
test/                  Automated tests (389), plus fakes in test/support/
docs/superpowers/      Design notes and plans for the protocol and video work
```

Each feature follows the same pattern:
- **models/** hold the data and the scoring.
- **a notifier** holds the state and talks to Supabase.
- **screens/** show it.

State is shared with [Provider](https://pub.dev/packages/provider).

### The exercise feature

| File | Job |
|---|---|
| `protocols/protocol_tables.dart` | The 7 programmes, week by week. **Generated, do not edit.** |
| `protocols/protocol_lookup.dart` | ICIQ band + IPAQ level → programme |
| `protocols/exercise_catalogue.dart` | The 16 exercises |
| `content/exercise_content.dart` | Written steps, do's and don'ts for each exercise |
| `exercise_notifier.dart` | Builds each week, runs the rep timer, saves completed items |
| `exercise_log_store.dart` | Reads and writes `exercise_logs` (swapped for a fake in tests) |
| `protocol_adoption.dart` | Switches the patient onto their programme once their results load |
| `videos/` | Which video belongs to which exercise, and the playback timings |
| `screens/` | The day checklist, the exercise sheet and the video player |

Progress is stored as rows of completed items (week, day, item number). The
weekly plan is rebuilt from those rows, so a restart or a programme change
never loses ticks.

---

## 4. Database (Supabase)

| Table | Holds |
|---|---|
| `profiles` | One row per patient, created automatically on sign-up |
| `iciq_results`, `ipaq_results`, `iqol_results` | One row per questionnaire taken; the newest counts |
| `exercise_logs` | One row per completed exercise item (unique per patient, week, day and item) |
| `bladder_diaries` | Diary entries, stored as JSON |

- **Access rules:** every table only lets a patient read, add and update
  their own rows. Patients can't delete individual rows, but they can delete
  their whole account from the Profile tab: the `delete_my_account` function
  removes their login, and all their rows go with it.
- **Scores are computed by the database.** `iciq_score`, `severity`,
  `total_met`, `activity_level` and `iqol_score` are generated columns: the
  app writes the answers, and Postgres works out the totals.
- **New database:** run [`supabase/schema.sql`](supabase/schema.sql) once in
  the SQL Editor (see [docs/SETUP.md](docs/SETUP.md), step 3). The
  `migrations/` folder is the change history and does not rebuild everything
  on its own.
- **Changing the schema:** add a new file to `supabase/migrations/`, run
  `supabase db push --linked`, **and** update `schema.sql` to match. Never edit
  a migration that has already been applied.

---

## 5. Generated files

Two things are produced by scripts. Change the source and re-run the script;
never hand-edit the output.

| Output | Source | Command |
|---|---|---|
| `protocol_tables.dart` | `App protocols with description.docx` | `python tool/parse_protocols.py` then `python tool/generate_protocol_tables.py` |
| `assets/videos/*.mp4` and `videos/exercise_videos.g.dart` | `tool/exercise_videos/exercises/*.py` | `python tool/exercise_videos/render.py` (needs `pip install pillow imageio-ffmpeg`) |
| `assets/thumbs/*.webp` | The videos above | `python tool/exercise_videos/thumbnails.py`, after re-rendering a video |

`python tool/exercise_videos/contact_sheet.py` makes a picture of key frames
from every video, for checking them at a glance.

---

## 6. Tests

```bash
flutter analyze    # must say "No issues found"
flutter test       # must say "All tests passed"
```

Run both before every commit. Tests never touch the real database: they use
the fakes in `test/support/`.

---

## 7. Contributing

### How we work

1. Branch off `master` (`git checkout -b my-change`). Never commit to
   `master` directly.
2. Write a failing test first, then the fix or feature.
3. `flutter analyze` and `flutter test` must both pass before every commit.
4. Push the branch and open a pull request to `master`.

### Things that aren't obvious from the code

- **ICIQ bands are deliberately not the published ones.** The app uses
  0–7 / 8–14 / 15–21 to map onto the protocol document's three severity
  levels. See `docs/superpowers/specs/2026-09-15-exercise-protocols-design.md`.
- **The protocol document is the source of truth.** Programmes, reps, holds
  and the written instructions come from *App protocols with
  description.docx*. Where the app and the document disagree, the document
  wins.
- **A "day" is a programme day, not a calendar day.** Nothing in the app is
  locked by the calendar; weeks unlock by completing the previous week.
- **Exercise videos contain no text,** so they work in both languages. Labels
  and counters come from the app.
- **Every patient-data notifier must be reset on sign-out.** If you add one,
  add its `reset` to `onSessionEnded` in `main.dart`. Otherwise the next person
  on the device sees the previous patient's data.

### Common changes

| I want to… | Do this |
|---|---|
| Add or change on-screen text | Add the key to **both** `lib/l10n/app_en.arb` and `app_kn.arb`, run `flutter gen-l10n`, then use `AppLocalizations.of(context)!.yourKey`. Never hard-code English. |
| Change a programme (reps, holds, days) | Edit the protocol document, then re-run the two scripts in section 5. `test/protocol_tables_test.dart` checks the result. |
| Change an exercise's written steps | `lib/features/exercise/content/exercise_content.dart` |
| Change an exercise video | Edit its file in `tool/exercise_videos/exercises/`, re-render (section 5), and check the contact sheet |
| Add a screen | Add it under its feature's `screens/`, register the path in `lib/app.dart`, and decide in `redirect_policy.dart` who may see it |
| Change the database | See section 4: a new migration **and** an update to `schema.sql` |

---

## 8. Before a public release

The full checklist, with how to do each step, is in
[docs/RELEASE.md](docs/RELEASE.md). In short:

- **Database:** the two latest migrations (20261128120000 and 20261219120000)
  were applied on 19 Dec 2026. Still to do: move to a paid plan with backups,
  and set up custom SMTP for emails.
- **Release identity:** choose the app ID and create a signing key (the build
  already picks the key up from `android/key.properties`).
- **Still to build:** a privacy policy with consent at sign-up.
- **Monitoring:** connect a crash reporting service to
  `lib/core/errors/error_reporting.dart`.
- **Reviews:** a physiotherapist approves the videos and instructions; a
  Kannada speaker reviews the translations.

Already done: forgot password, in-app account deletion, release signing
setup, a single crash reporting hook, and automated test runs on GitHub
(`.github/workflows/ci.yml`).
