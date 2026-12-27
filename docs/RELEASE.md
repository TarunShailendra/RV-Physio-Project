# Releasing RV Physio to patients

What has to be in place before real patients use the app, and how to do each
step. Items marked **(done)** are already in the code.

## 1. Database (Supabase)

1. **Migrations (done, applied 19 Dec 2026).** These two were applied
   through the dashboard SQL Editor, and recorded in the migration history:
   - `20261128120000_tidy_policies_and_functions.sql`: one clean set of
     access rules per table, and a fixed search path on the two functions;
   - `20261219120000_account_deletion_and_ipaq_checks.sql`: the
     `delete_my_account` function, and checks that refuse impossible IPAQ
     answers.

   Future migrations: `supabase db push --linked`, then check with
   `supabase migration list --linked` that every row has both a Local and a
   Remote version.
   Apply `20261227140000_prescription_progress_and_ipaq.sql` with the updated
   app. It changes the conflict key for exercise saves, so retire earlier
   app builds that still write with the old key.
2. **Paid plan.** Free projects pause after a week without use and keep few
   backups. Patient data needs the Pro plan with daily backups; add
   point-in-time recovery if you can.
3. **Email.** Supabase's built-in sender is for testing only and is heavily
   rate-limited. Set up custom SMTP in *Authentication → Emails → SMTP
   Settings*. Sign-up confirmation and password reset both send email.
4. **URLs.** In *Authentication → URL Configuration*, set **Site URL** to the
   address the web app is served from, and add it to **Redirect URLs**. The
   confirmation and password-reset links for web open that address. Add
   `com.example.telerehab-app://login-callback` to the redirect allowlist for
   Android and iOS. Keep this URL in sync with `AuthNotifier` and both mobile
   manifests if you change the callback scheme. Verify both email links on the
   device that initiated the request.
5. **Leaked password protection.** Turn it on in *Authentication → Policies*
   (paid plans).
6. **Advisors.** *Advisors → Security* and *Performance* should show no
   errors once step 1 is done.

## 2. Android release build

1. **App ID.** Replace `com.example.telerehab_app` in
   `android/app/build.gradle.kts` (`namespace` and `applicationId`) with your
   own, for example `in.yourorg.rvphysio`. It can never change once the app
   is on the Play Store.
2. **Signing key.** Create one once and keep it safe; losing it means you
   cannot update the app:
   ```
   keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
   Then create `android/key.properties` (gitignored, never commit it):
   ```
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=C:/full/path/to/upload-keystore.jks
   ```
   Release builds use this key when the file exists **(done)**, and fall back
   to the debug key when it doesn't.
3. **Build:**
   ```
   flutter build appbundle --dart-define-from-file=supabase.env.json
   ```
   The INTERNET permission release builds need is in the manifest **(done)**.

## 3. Features the stores and patients expect

- Forgot password, from the login screen **(done)**.
- Delete account, from the Profile tab **(done)**. Deletes the login and every
  row the patient has.
- Privacy policy and consent at sign-up: **still to do.** Needs text from
  your institution; the stores require a privacy policy URL.

## 4. Monitoring

- **Crash reporting.** All uncaught errors go through one place,
  `lib/core/errors/error_reporting.dart` **(done)**. Today they are written to
  the device log. To receive them, create a Sentry (or Firebase Crashlytics)
  project, add its package, initialise it in `main()` and set `errorSink` to
  its capture call.
- **Automated checks.** `.github/workflows/ci.yml` runs the analyzer, checks
  the translations are generated, and runs every test on each push and pull
  request **(done)**.

## 5. Reviews

- A physiotherapist approves the exercise videos and instructions.
- A Kannada speaker reviews the translations, including the newer strings
  (forgot password, delete account, the IPAQ time message).
- Decide the open clinical questions in the README (IPAQ scoring rules,
  retaking the ICIQ).
