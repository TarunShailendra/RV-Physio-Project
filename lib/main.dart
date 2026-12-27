import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app.dart';
import 'core/brand/splash_gate.dart';
import 'core/errors/error_reporting.dart';
import 'core/locale/locale_notifier.dart';
import 'core/theme/theme_preference.dart';
import 'features/assessment/notifiers/assessment_summary_notifier.dart';
import 'features/assessment/notifiers/iciq_notifier.dart';
import 'features/assessment/notifiers/ipaq_notifier.dart';
import 'features/assessment/notifiers/iqol_notifier.dart';
import 'features/auth/auth_notifier.dart';
import 'features/bladder_diary/diary_draft_store.dart';
import 'features/dashboard/dashboard_notifier.dart';
import 'features/exercise/exercise_notifier.dart';
import 'features/exercise/protocol_adoption.dart';
import 'features/profile/profile_notifier.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Before anything else can fail. See error_reporting.dart for plugging in
  // a crash reporting service.
  installErrorReporting();

  // Credentials come from the build, not from source. Copy
  // supabase.env.example.json to supabase.env.json (gitignored) and run:
  //   flutter run --dart-define-from-file=supabase.env.json
  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
    throw StateError(
      'Missing Supabase credentials. Pass --dart-define-from-file=supabase.env.json, '
      'or --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...',
    );
  }

  // The splash plays while _startApp does its work, instead of the patient
  // looking at a blank screen until it is done.
  runApp(
    SplashGate(
      start: () => _startApp(url: supabaseUrl, anonKey: supabaseAnonKey),
    ),
  );
}

/// Connects to Supabase, restores what is stored on the device, and returns
/// the app ready to show.
Future<Widget> _startApp({required String url, required String anonKey}) async {
  await Supabase.initialize(url: url, anonKey: anonKey);

  final localeNotifier = LocaleNotifier();
  final themePreference = ThemePreference();
  await Future.wait([localeNotifier.load(), themePreference.load()]);

  final profileNotifier = ProfileNotifier();
  final dashboardNotifier = DashboardNotifier();
  final exerciseNotifier = ExerciseNotifier();
  final assessmentSummaryNotifier = AssessmentSummaryNotifier();

  // The exercise plans follow the patient's questionnaires app-wide. This
  // used to be done in the sign-in loaders and in the Exercise screen only,
  // so a load that failed at sign-in and succeeded on a later retry left the
  // patient exercising on the severe fallback. Lives as long as the app.
  adoptPatientProtocol(
    summary: assessmentSummaryNotifier,
    exercise: exerciseNotifier,
  );

  final iciqNotifier = IciqNotifier();
  final ipaqNotifier = IpaqNotifier();
  final iqolNotifier = IqolNotifier();

  final authNotifier = AuthNotifier(
    // Pulled back from Supabase whenever a patient signs in, including the
    // session restored at startup. These used to run once here, before anyone
    // could be signed in, so they returned without loading anything.
    onSignedIn: [
      // Adopting the patient's protocol is not a step here: the listener
      // below does it as soon as this load lands, before progress is laid
      // out on it — and again whenever a failed load is retried later.
      assessmentSummaryNotifier.checkCompletedAssessments,
      exerciseNotifier.loadProgress,
    ],
    // Everything holding patient data, cleared when the session ends. Any
    // notifier added to the provider list below belongs here too.
    onSessionEnded: [
      assessmentSummaryNotifier.reset,
      exerciseNotifier.reset,
      dashboardNotifier.reset,
      profileNotifier.reset,
      DiaryDraftStore.clear,
      iciqNotifier.reset,
      ipaqNotifier.reset,
      iqolNotifier.reset,
    ],
  );

  // Adopt any session Supabase restored from storage, so a returning patient
  // is signed in before the first frame rather than being told their session
  // expired. Bounded, so a stalled request cannot keep the app from starting.
  await authNotifier.initializeForStartup();

  return AppProviders(
    localeNotifier: localeNotifier,
    themePreference: themePreference,
    authNotifier: authNotifier,
    profileNotifier: profileNotifier,
    dashboardNotifier: dashboardNotifier,
    exerciseNotifier: exerciseNotifier,
    assessmentSummaryNotifier: assessmentSummaryNotifier,
    iciqNotifier: iciqNotifier,
    ipaqNotifier: ipaqNotifier,
    iqolNotifier: iqolNotifier,
    child: const TelerehabApp(),
  );
}

class AppProviders extends StatelessWidget {
  const AppProviders({
    required this.child,
    this.localeNotifier,
    this.themePreference,
    this.authNotifier,
    this.profileNotifier,
    this.dashboardNotifier,
    this.exerciseNotifier,
    this.assessmentSummaryNotifier,
    this.iciqNotifier,
    this.ipaqNotifier,
    this.iqolNotifier,
    super.key,
  });
  final Widget child;
  final LocaleNotifier? localeNotifier;
  final ThemePreference? themePreference;
  final AuthNotifier? authNotifier;
  final ProfileNotifier? profileNotifier;
  final DashboardNotifier? dashboardNotifier;
  final ExerciseNotifier? exerciseNotifier;
  final AssessmentSummaryNotifier? assessmentSummaryNotifier;
  final IciqNotifier? iciqNotifier;
  final IpaqNotifier? ipaqNotifier;
  final IqolNotifier? iqolNotifier;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => localeNotifier ?? LocaleNotifier(),
        ),
        ChangeNotifierProvider(
          create: (_) => themePreference ?? ThemePreference(),
        ),
        ChangeNotifierProvider(create: (_) => authNotifier ?? AuthNotifier()),
        ChangeNotifierProvider(
          create: (_) => profileNotifier ?? ProfileNotifier(),
        ),
        ChangeNotifierProvider(
          create: (_) => dashboardNotifier ?? DashboardNotifier(),
        ),
        ChangeNotifierProvider(
          create: (_) => exerciseNotifier ?? ExerciseNotifier(),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              assessmentSummaryNotifier ?? AssessmentSummaryNotifier(),
        ),
        ChangeNotifierProvider(create: (_) => iciqNotifier ?? IciqNotifier()),
        ChangeNotifierProvider(create: (_) => ipaqNotifier ?? IpaqNotifier()),
        ChangeNotifierProvider(create: (_) => iqolNotifier ?? IqolNotifier()),
      ],
      child: child,
    );
  }
}
