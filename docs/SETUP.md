# Setting up and running RV Physio

This guide takes you from a fresh computer to the app running. Do the steps
in order. Commands are for Windows (PowerShell or Git Bash), and work the same
on macOS and Linux unless noted.

**Time needed:** about 30–60 minutes the first time, mostly downloads.

---

## Step 1: Install the tools

| Tool | Why | Get it |
|---|---|---|
| **Git** | Download the code | https://git-scm.com/downloads |
| **Flutter SDK 3.41 or newer** | Build and run the app | https://docs.flutter.dev/get-started/install (choose your OS, then "Web" as the first target) |
| **Google Chrome** | Run the app in the browser, the quickest way | https://www.google.com/chrome |
| **VS Code** (optional) | Editor; install the "Flutter" extension | https://code.visualstudio.com |

Then check everything is found:

```bash
flutter --version     # Flutter 3.41.x or newer
flutter doctor        # Chrome and Flutter should both have a green tick
```

`flutter doctor` may complain about Android Studio or Visual Studio. You can
ignore that for now: they are only needed for phones and the Windows app
(Step 7).

---

## Step 2: Get the code

```bash
git clone https://github.com/TarunShailendra/RV-Physio-Project.git
cd RV-Physio-Project
flutter pub get
```

`flutter pub get` downloads the app's packages. Run it again whenever
`pubspec.yaml` changes.

---

## Step 3: Connect to a database

The app stores everything in Supabase and needs two values: the project
**URL** and its **anon key**. Choose one option.

### Option A: use the team's existing project (most contributors)

Ask the project owner for the URL and anon key. Skip to Step 5.

### Option B: create your own Supabase project (your own test data)

1. Sign up at https://supabase.com and click **New project**. Choose a name, a
   database password (save it somewhere) and a nearby region, e.g. Mumbai.
2. Wait until the project is ready (about 2 minutes).
3. Open **SQL Editor → New query**, paste the whole of
   [`supabase/schema.sql`](../supabase/schema.sql) and click **Run**. It
   should say "Success. No rows returned". This creates every table, score
   column, trigger and access rule.
4. Open **Authentication → Sign In / Providers → Email**:
   - **Confirm email:** turn it off for quick local testing. Turn it on for
     anything real.
   - If it's on, also open **Authentication → URL Configuration** and set
     **Site URL** to `http://localhost:3000`. The confirmation email links
     there; Step 6 runs the app on that port.
5. Open **Project Settings → API** and copy the **Project URL** and the
   **anon public** key.

---

## Step 4: (Option B only) Link the Supabase command-line tool

You only need this if you will change the database later. It lets
`supabase db push` apply new migrations.

1. Install the CLI:
   https://supabase.com/docs/guides/local-development/cli/getting-started
   (on Windows: `scoop install supabase`, or download the release `.exe`).
2. Run, in the project folder:

```bash
supabase login
supabase link --project-ref <your-project-ref>   # the ref is in the URL: https://<ref>.supabase.co
```

3. `schema.sql` already contains everything the migrations would create, so
   tell Supabase they are applied. Otherwise a future `db push` would try to
   re-run them (Git Bash):

```bash
supabase migration repair --linked --status applied $(ls supabase/migrations | cut -c1-14)
supabase migration list --linked     # every row should show a "remote" version
```

---

## Step 5: Add the database keys to the app

Copy the example file and fill it in:

```bash
cp supabase.env.example.json supabase.env.json
```

Open `supabase.env.json` and paste your two values:

```json
{
  "SUPABASE_URL": "https://abcdefghijkl.supabase.co",
  "SUPABASE_ANON_KEY": "eyJhbGciOi..."
}
```

This file is in `.gitignore`. **Never commit it.**

---

## Step 6: Run the app

```bash
flutter run -d chrome --web-port 3000 --dart-define-from-file=supabase.env.json
```

The first build takes a minute or two, then Chrome opens on the login
screen. While it runs, in the terminal:

| Key | Does |
|---|---|
| `r` | Hot reload: shows code changes instantly, keeps the app's state |
| `R` | Hot restart: restarts the app |
| `q` | Quit |

Now create an account and walk through the app. [TESTING.md](../TESTING.md)
lists every flow to try.

---

## Step 7: Run on other devices (optional)

| Target | Extra setup | Command |
|---|---|---|
| **Android phone** | Install [Android Studio](https://developer.android.com/studio), then run `flutter doctor --android-licenses`. On the phone: Settings → About → tap "Build number" 7 times, then turn on **USB debugging** in Developer options. Connect by USB. | `flutter devices` to get the id, then `flutter run -d <id> --dart-define-from-file=supabase.env.json` |
| **Android emulator** | In Android Studio: Device Manager → create a virtual device and start it | same as above |
| **iPhone** | Needs a Mac with Xcode and CocoaPods | `flutter run -d <id> --dart-define-from-file=supabase.env.json` |
| **Windows app** | Install Visual Studio (not VS Code) with "Desktop development with C++". Exercise videos don't play on Windows; the sheet simply hides them. | `flutter run -d windows --dart-define-from-file=supabase.env.json` |

**Release APK** (to install on a phone without a cable):

```bash
flutter build apk --release --dart-define-from-file=supabase.env.json
```

The file is `build/app/outputs/flutter-apk/app-release.apk`. Until a real
signing key is set up it is signed with a debug key: fine for testing, not
for the Play Store.

---

## Step 8: Check your changes before committing

```bash
flutter analyze    # must say: No issues found!
flutter test       # must say: All tests passed!
```

---

## Troubleshooting

| Problem | Fix |
|---|---|
| App stops at start with a `StateError` about `SUPABASE_URL` | You ran without `--dart-define-from-file=supabase.env.json`, or the file is missing or empty (Step 5) |
| "Cannot reach the server" | Wrong URL in `supabase.env.json`, no internet, or a free Supabase project that has paused. Open the Supabase dashboard and click **Restore**. |
| Sign-up says to check your email, but nothing arrives | Supabase's built-in email sender is heavily rate-limited. Wait, check spam, or turn **Confirm email** off for testing (Step 3B.4). |
| Confirmation link opens a page that doesn't load | **Site URL** doesn't match the port you ran on. Use `--web-port 3000` and Site URL `http://localhost:3000`. |
| Every save fails with a permission error | `schema.sql` wasn't run on this project, or you're not signed in |
| `flutter` is not recognised | Flutter's `bin` folder isn't on your PATH. Redo the Flutter install's "update your path" step, then open a new terminal. |
| Strange build errors after pulling new code | `flutter clean` then `flutter pub get`, then run again |
| Lots of `GeneratedPluginRegistrant.swift` changes in git | Line-ending noise from Flutter on Windows: `git checkout -- macos/Flutter/GeneratedPluginRegistrant.swift` |
