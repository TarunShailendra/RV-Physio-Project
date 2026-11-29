# RV Physio

A Flutter app that guides women with urinary incontinence through an 8-week,
home-based pelvic floor exercise programme. Patients fill in three standard
questionnaires, get a programme matched to their answers, follow animated
exercise videos with a built-in timer, and keep a bladder diary. Everything is
saved to Supabase. The app is in English and Kannada.

---

## 1. Run it

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install)
(3.41 or newer) and the project's Supabase URL and anon key.

```bash
flutter pub get
cp supabase.env.example.json supabase.env.json   # then fill in the two values
flutter run -d chrome --dart-define-from-file=supabase.env.json
```

- The two values are in Supabase → Project Settings → API.
- `supabase.env.json` is gitignored. Never commit it.
- The app refuses to start without it, on purpose.
- Use `-d windows`, or a phone's device id from `flutter devices`, to run elsewhere.

To test it end to end, follow **[TESTING.md](TESTING.md)**.

---

## 2. What a patient does

```
Sign up → Profile → ICIQ → IPAQ → Exercise programme (8 weeks) → I-QOL after week 1
                                         │
                       Dashboard · Bladder diary · Education
```

| Step | Screen | What happens |
|---|---|---|
| 1 | Sign up / Log in | Email and password. A new patient goes on to profile setup. |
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
    routing/           redirect_policy.dart — who may go where
    locale/            English / Kannada switch (saved on the device)
    theme/             Colours, glass-style widgets
    widgets/           Bottom navigation bar
    utils/             Small helpers (dates, reading Supabase rows)
  features/            One folder per part of the app
    auth/              Login, sign-up, session, error messages
    profile/           Profile setup, profile page, validation
    assessment/        ICIQ, IPAQ, I-QOL screens, scoring models, results loader
    exercise/          The programme (see below)
    dashboard/         Progress and adherence
    bladder_diary/     Diary screen and the on-device draft
    education/         Articles
    reassessment/      Placeholder for the end-of-programme reassessment
  l10n/                app_en.arb and app_kn.arb, every on-screen string in both languages

assets/videos/         20 exercise demonstration videos (MP4, about 1.4 MB in all)
supabase/migrations/   The database schema, in order
tool/                  Python scripts that generate code and videos (section 5)
test/                  Automated tests (340), plus fakes in test/support/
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
  their own rows. There are no deletes.
- **Schema changes:** add a new file in `supabase/migrations/`, then run
  `supabase db push --linked`. Never edit a migration that is already applied.
- **Check what's applied:** `supabase migration list --linked`.

---

## 5. Generated files

Two things are produced by scripts. Change the source and re-run the script;
never hand-edit the output.

| Output | Source | Command |
|---|---|---|
| `protocol_tables.dart` | `App protocols with description.docx` | `python tool/parse_protocols.py` then `python tool/generate_protocol_tables.py` |
| `assets/videos/*.mp4` and `videos/exercise_videos.g.dart` | `tool/exercise_videos/exercises/*.py` | `python tool/exercise_videos/render.py` (needs `pip install pillow imageio-ffmpeg`) |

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

## 7. Before a public release

Still to do:
- **Release identity:** set the app id (still `com.example.telerehab_app`) and a release signing key.
- **Required features:** in-app account deletion, a privacy policy with
  consent, and "forgot password".
- **Supabase setup:** custom SMTP for emails, and a paid plan for backups and no pausing.
- **Reviews:** a physiotherapist approves the videos and instructions; a
  Kannada speaker reviews the translations.
- **Monitoring:** crash reporting, and running the tests automatically on every push.
