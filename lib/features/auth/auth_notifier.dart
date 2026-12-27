import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models/user_model.dart';

/// Why an auth call failed, so screens can say something a patient can act on.
///
/// errorMessage used to carry `e.toString()` straight to a snackbar, which put
/// Postgres codes and RLS policy names in front of patients and made a network
/// timeout indistinguishable from a wrong password.
enum AuthFailure {
  none,
  invalidCredentials,
  emailNotConfirmed,
  weakPassword,
  rateLimited,
  emailAlreadyRegistered,
  samePassword,
  network,
  unknown,
}

class AuthNotifier extends ChangeNotifier {
  AuthNotifier({
    List<Future<void> Function()> onSignedIn = const [],
    List<VoidCallback> onSessionEnded = const [],
  }) : _onSignedIn = onSignedIn,
       _onSessionEnded = onSessionEnded;

  /// Run once a patient is signed in, to pull their data back from Supabase.
  ///
  /// Previously only the assessment summary was refreshed here. Exercise
  /// progress was loaded once in main(), before anyone could be signed in, so
  /// it returned immediately and completed weeks did not come back until the
  /// next cold start with a session already on disk.
  final List<Future<void> Function()> _onSignedIn;

  /// Run when the session ends, to clear every notifier holding patient data.
  /// Registered in main.dart so that the provider list is the single place
  /// this has to be kept in step.
  final List<VoidCallback> _onSessionEnded;

  StreamSubscription<AuthState>? _authSubscription;
  int _session = 0;
  String? _sessionUserId;

  void _beginSession(String userId) {
    final previous = _sessionUserId ?? currentUser?.id;
    if (previous != null && previous != userId) _clearSession();
    _sessionUserId = userId;
  }

  static String? get _mobileAuthRedirect =>
      !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)
      ? 'com.example.telerehab-app://login-callback'
      : null;

  SupabaseClient get _supabase => Supabase.instance.client;

  String? token;
  UserModel? currentUser;
  bool isLoading = false;
  String? errorMessage;

  /// Set when a signup was refused because the address already has an account.
  ///
  /// The signup screen has always had a message for this, but nothing ever set
  /// the flag it reads, so a duplicate registration surfaced as a raw
  /// exception string instead.
  bool emailAlreadyRegistered = false;

  /// The address of an account sign-up created but the server will not issue
  /// a session for until it is confirmed, or null. The patient is not signed
  /// in; the login screen pre-fills this for when they come back.
  String? pendingConfirmationEmail;

  /// Kind of the last failure. [errorMessage] is kept for logs.
  AuthFailure failure = AuthFailure.none;

  /// Set when the patient arrived through a password-reset link. They are
  /// signed in, but the route guard holds them on the new-password screen
  /// until [updatePassword] succeeds or they sign out.
  bool isRecoveringPassword = false;

  /// Sorts an auth error by what the patient can do about it.
  ///
  /// Reads gotrue's error code. Every AuthApiException used to count as a
  /// wrong password, so an unconfirmed address or a rate limit sent the
  /// patient back to retyping a password that was right.
  @visibleForTesting
  static AuthFailure classifyAuthError(Object error) {
    if (error is AuthWeakPasswordException) return AuthFailure.weakPassword;
    if (error is AuthRetryableFetchException) return AuthFailure.network;
    if (error is AuthException) {
      switch (error.code) {
        case 'invalid_credentials':
          return AuthFailure.invalidCredentials;
        case 'email_not_confirmed':
          return AuthFailure.emailNotConfirmed;
        case 'weak_password':
          return AuthFailure.weakPassword;
        case 'over_email_send_rate_limit':
        case 'over_request_rate_limit':
        case 'over_sms_send_rate_limit':
          return AuthFailure.rateLimited;
        case 'user_already_exists':
        case 'email_exists':
          return AuthFailure.emailAlreadyRegistered;
        case 'same_password':
          return AuthFailure.samePassword;
      }
      if (error.statusCode == '429') return AuthFailure.rateLimited;
    }
    final text = error.toString().toLowerCase();
    if (error is TimeoutException ||
        text.contains('socket') ||
        text.contains('failed host lookup') ||
        text.contains('connection') ||
        text.contains('timeout')) {
      return AuthFailure.network;
    }
    // A server old enough to send no code answers a wrong password with a
    // bare 400, which is what this used to assume of every error.
    if (error is AuthApiException && error.code == null) {
      return AuthFailure.invalidCredentials;
    }
    return AuthFailure.unknown;
  }

  /// Adopts a session that Supabase restored from storage, and keeps
  /// [currentUser] in step with sign-in and sign-out from then on.
  ///
  /// Call once, after `Supabase.initialize()`. This is deliberately not done in
  /// the constructor: touching `Supabase.instance` there would make the class
  /// impossible to build before Supabase is initialised, which is the defect
  /// that currently makes AssessmentSummaryNotifier untestable.
  ///
  /// [profileReadTimeout] bounds the profile read made for a restored
  /// session. If it is shorter than usual and the read runs out of time, the
  /// read is tried again in the background with the usual bound, and the
  /// profile is filled in when it lands.
  Future<void> initialize({
    Duration profileReadTimeout = _profileReadTimeout,
  }) async {
    _authSubscription ??= _supabase.auth.onAuthStateChange.listen(
      _handleAuthStateChange,
    );

    final user = _supabase.auth.currentUser;
    if (user != null && currentUser == null) {
      _beginSession(user.id);
      final session = _session;
      final (restored, timedOut) = await _readUserFromProfile(
        user,
        timeout: profileReadTimeout,
      );
      if (session != _session || !_isSessionUser(user.id)) return;
      currentUser = restored;
      notifyListeners();
      if (timedOut && profileReadTimeout < _profileReadTimeout) {
        unawaited(refreshProfile());
      }
      await _loadSignedInData(user.id);
    }
  }

  /// How long startup waits for the session to be adopted. See
  /// [initializeForStartup].
  static const startupLimit = Duration(seconds: 8);

  /// How long the profile read may take during a startup that waits [limit]:
  /// five eighths of it, so 5 s of the usual 8.
  ///
  /// Below [limit], so that a restored patient is always adopted before the
  /// first frame. It was the general 15 s bound, longer than the startup
  /// wait: on a stalled network the app started on the login form and jumped
  /// to the dashboard when the read gave up seconds later. The rest of
  /// [limit] covers recalling, from the device, whether setup was finished.
  ///
  /// Raising [startupLimit] past 15 s instead would have held the splash
  /// screen that long on every stalled launch.
  static Duration startupProfileReadTimeout([Duration limit = startupLimit]) =>
      limit * 5 ~/ 8;

  /// [initialize], waited on for at most [limit], for use before `runApp`.
  ///
  /// initialize() also awaits every sign-in loader, and none of them is
  /// bounded, so awaiting it in full before the first frame let one stalled
  /// request hold the splash screen indefinitely. Past [limit] the app starts
  /// anyway and the rest carries on in the background: the router listens to
  /// this notifier and to the assessment summary, and the screens to
  /// exercise progress, so each takes effect when it arrives.
  ///
  /// [profileReadTimeout] defaults to [startupProfileReadTimeout] and must be
  /// shorter than [limit].
  Future<void> initializeForStartup({
    Duration limit = startupLimit,
    Duration? profileReadTimeout,
  }) {
    final readTimeout = profileReadTimeout ?? startupProfileReadTimeout(limit);
    assert(readTimeout < limit);
    return initialize(profileReadTimeout: readTimeout).timeout(
      limit,
      onTimeout: () =>
          debugPrint('startup: session restore still running after $limit'),
    );
  }

  /// Whether [userId] is the patient Supabase currently has a session for.
  ///
  /// Checked after every await that started for a particular patient: the
  /// session can end, and another patient sign in, while it is pending.
  bool _isSessionUser(String userId) =>
      _supabase.auth.currentUser?.id == userId;

  /// Runs the sign-in loaders for [userId], joining a run already in flight
  /// for the same patient rather than starting a second one. sign-in reaches
  /// here twice — once from login() or signup(), once from the auth event
  /// they raise — and the two would otherwise fetch everything twice over.
  ///
  /// A run for anyone else is never joined: the next patient on the device
  /// used to inherit the previous one's load, still in flight when they
  /// signed out, and so never had their own data loaded.
  Future<void> _loadSignedInData(String userId) {
    final inFlight = _signedInDataLoad;
    if (inFlight != null && _signedInDataLoadUserId == userId) return inFlight;

    late final Future<void> load;
    load = _runSignedInLoaders(userId, _session).whenComplete(() {
      if (identical(_signedInDataLoad, load)) {
        _signedInDataLoad = null;
        _signedInDataLoadUserId = null;
      }
    });
    _signedInDataLoad = load;
    _signedInDataLoadUserId = userId;
    return load;
  }

  Future<void> _runSignedInLoaders(String userId, int session) async {
    for (final load in _onSignedIn) {
      if (session != _session || !_isSessionUser(userId)) return;
      try {
        await load();
      } catch (e) {
        // One loader failing must not stop the others.
        debugPrint('sign-in data load failed: $e');
      }
    }
  }

  /// The sign-in data load currently in flight, if any. See
  /// [_loadSignedInData].
  Future<void>? _signedInDataLoad;

  /// Whose sign-in data [_signedInDataLoad] is loading.
  String? _signedInDataLoadUserId;

  void _handleAuthStateChange(AuthState state) {
    switch (state.event) {
      case AuthChangeEvent.signedOut:
        _clearSession();
        break;
      case AuthChangeEvent.passwordRecovery:
        // A reset link signs the patient in with this event rather than
        // signedIn. It used to be ignored, so the link left them signed in
        // to Supabase but not to the app, and never asked for a new password.
        final recoveryUser = state.session?.user;
        if (recoveryUser == null || !_isSessionUser(recoveryUser.id)) break;
        _beginSession(recoveryUser.id);
        isRecoveringPassword = true;
        notifyListeners();
        continue signedIn;
      signedIn:
      case AuthChangeEvent.signedIn:
      case AuthChangeEvent.userUpdated:
        final user = state.session?.user;
        if (user != null && _isSessionUser(user.id)) {
          _beginSession(user.id);
          final session = _session;
          // The loaders belong here and not only in login() and signup(), so
          // that a session which starts any other way still pulls the
          // patient's assessments and progress. Without them the route guard
          // never learns which questionnaires are done.
          unawaited(
            _refreshCurrentUser(user).then((_) {
              if (session == _session && _isSessionUser(user.id)) {
                return _loadSignedInData(user.id);
              }
            }),
          );
        }
        break;
      // initialSession is covered by initialize(), so that startup is
      // deterministic rather than dependent on stream timing. tokenRefreshed
      // does not change who is signed in.
      default:
        break;
    }
  }

  /// Re-reads the patient's profile, so isProfileComplete reflects a save
  /// that just happened. Without this the route guard sends them back to the
  /// form they have only now finished.
  Future<void> refreshProfile() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    await _refreshCurrentUser(user);
  }

  Future<void> _refreshCurrentUser(User user) async {
    final session = _session;
    final refreshed = await _buildUserFromProfile(user);
    // The session can end while the profile is loading, and someone else can
    // sign in. Checking only that somebody was signed in let the previous
    // patient's profile replace the next one's.
    if (session != _session || !_isSessionUser(user.id)) return;
    currentUser = refreshed;
    notifyListeners();
  }

  /// Ends the session on this device and clears every trace of the patient.
  Future<void> signOut() async {
    final session = _session;
    isLoading = true;
    notifyListeners();

    try {
      await _supabase.auth.signOut();
    } catch (e) {
      // Clear locally regardless of the result: if the network call failed the
      // patient still expects to be signed out on this device, and leaving
      // their data on screen is the worse outcome.
      debugPrint('signOut failed, clearing local session anyway: $e');
    } finally {
      // GoTrue can emit signedOut before its network call returns. A later
      // sign-in may already have replaced that session by then.
      if (session == _session) _clearSession();
    }
  }

  void _clearSession() {
    _session++;
    _sessionUserId = null;
    currentUser = null;
    isLoading = false;
    // A load still running belongs to the patient who just left. The next
    // one to sign in must start their own rather than join it.
    _signedInDataLoad = null;
    _signedInDataLoadUserId = null;
    token = null;
    errorMessage = null;
    failure = AuthFailure.none;
    isRecoveringPassword = false;
    for (final reset in _onSessionEnded) {
      reset();
    }
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    isLoading = true;
    errorMessage = null;
    failure = AuthFailure.none;
    notifyListeners();

    try {
      final response = await _supabase.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = response.user;
      if (user != null && _isSessionUser(user.id)) {
        _beginSession(user.id);
        final session = _session;
        pendingConfirmationEmail = null;
        final signedIn = await _buildUserFromProfile(
          user,
          fallbackEmail: email.trim(),
        );
        // Signed out, or replaced by another patient, while that was loading.
        if (session != _session || !_isSessionUser(user.id)) return;
        currentUser = signedIn;

        await _loadSignedInData(user.id);
      }
    } catch (e) {
      debugPrint('login failed: $e');
      errorMessage = e.toString();
      failure = classifyAuthError(e);
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signup(
    String fullName,
    String email,
    String password,
    String phone,
    int age, {
    String? dob,
  }) async {
    isLoading = true;
    errorMessage = null;
    emailAlreadyRegistered = false;
    pendingConfirmationEmail = null;
    failure = AuthFailure.none;
    notifyListeners();

    try {
      // Parsed before the call, not after, so the date of birth can travel in
      // the auth metadata. signUp fires a signedIn event that rebuilds
      // currentUser from the profiles row; if the row is seeded from metadata
      // that carries no date of birth, the patient's is lost before profile
      // setup ever reads it.
      final parsedDob = _parseDobString(dob);

      final response = await _supabase.auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: _mobileAuthRedirect,
        data: {
          'full_name': fullName.trim(),
          'phone': phone.trim(),
          'date_of_birth': _dateOnly(parsedDob),
        },
      );
      final user = response.user;

      // With email-enumeration protection on, Supabase returns a user with no
      // identities rather than an error when the address is already taken.
      if (user != null && (user.identities?.isEmpty ?? false)) {
        emailAlreadyRegistered = true;
        return;
      }

      if (user != null && response.session == null) {
        // Email confirmation is on: the account exists but there is no
        // session until the patient follows the link. They are not signed in,
        // so nothing is written or loaded — a profile write here has no
        // auth.uid() and RLS rejects it. The details travel in the auth
        // metadata and seed the profile on first sign-in instead.
        pendingConfirmationEmail = email.trim();
        return;
      }

      if (user != null && _isSessionUser(user.id)) {
        _beginSession(user.id);
        final session = _session;
        await _supabase.from('profiles').upsert({
          'id': user.id,
          'full_name': fullName.trim(),
          'phone': phone.trim(),
          'email': email.trim(),
          'date_of_birth': _dateOnly(parsedDob),
        }, onConflict: 'id');

        if (session != _session || !_isSessionUser(user.id)) return;
        currentUser = UserModel(
          id: user.id,
          name: fullName.trim(),
          email: email.trim(),
          phone: phone.trim(),
          age: age,
          dob: dob,
          dateOfBirth: parsedDob,
        );

        await _loadSignedInData(user.id);
      }
    } on AuthException catch (e) {
      // With enumeration protection off, it comes back as an error instead:
      // by code from current servers, by message from older ones.
      final message = e.message.toLowerCase();
      final kind = classifyAuthError(e);
      if (kind == AuthFailure.emailAlreadyRegistered ||
          message.contains('already registered') ||
          message.contains('already been registered') ||
          message.contains('user already exists')) {
        emailAlreadyRegistered = true;
      } else {
        errorMessage = e.message;
        failure = kind;
      }
    } catch (e) {
      debugPrint('signup failed: $e');
      errorMessage = e.toString();
      failure = classifyAuthError(e);
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// How long a profile read may take before it counts as failed. Without a
  /// bound a stalled request held sign-in, and startup, indefinitely.
  static const _profileReadTimeout = Duration(seconds: 15);

  /// Builds the in-memory user from the auth record plus the patient's
  /// profile row. Shared by sign-in and by session restore so both produce
  /// the same [UserModel] for the same account.
  Future<UserModel> _buildUserFromProfile(
    User user, {
    String? fallbackEmail,
  }) async {
    final (model, _) = await _readUserFromProfile(
      user,
      fallbackEmail: fallbackEmail,
    );
    return model;
  }

  /// [_buildUserFromProfile], also saying whether the profile read ran out
  /// of time.
  Future<(UserModel, bool)> _readUserFromProfile(
    User user, {
    String? fallbackEmail,
    Duration timeout = _profileReadTimeout,
  }) async {
    Map<String, dynamic>? profileRow;
    try {
      profileRow = await _supabase
          .from('profiles')
          .select(
            'full_name, city, date_of_birth, phone, email, profile_completed_at',
          )
          .eq('id', user.id)
          .maybeSingle()
          .timeout(timeout);
    } catch (e) {
      // A readable session with an unreadable profile is still a signed-in
      // patient. But a failed read says nothing about the row: it used to be
      // taken for "no row", which seeded the row from sign-up metadata over
      // any later edits and reported the profile incomplete, locking a
      // patient who had finished setup onto the setup screen.
      debugPrint('profile lookup failed: $e');
      return (
        await _userWhenProfileUnreadable(user, fallbackEmail),
        e is TimeoutException,
      );
    }

    // The read succeeded and there is no row yet: a signup that had to wait
    // for email confirmation never got to write one. Seed it from the auth
    // metadata captured at signup.
    profileRow ??= _isSessionUser(user.id)
        ? await _createProfileFromMetadata(user)
        : null;
    // Signup can leave an existing empty row until setup is saved. Use
    // metadata for missing prefill fields, without writing over stored edits.
    if ((profileRow?['city']?.toString().trim().isEmpty ?? true) &&
        profileRow?['profile_completed_at'] == null) {
      final metadata = _metadataRow(user);
      if (metadata != null) {
        profileRow = {...?profileRow};
        for (final field in ['full_name', 'phone', 'date_of_birth', 'email']) {
          if (profileRow[field]?.toString().trim().isNotEmpty != true) {
            profileRow[field] = metadata[field];
          }
        }
      }
    }

    final model = _userFromRow(
      user,
      profileRow,
      fallbackEmail: fallbackEmail,
      isProfileComplete: null,
    );
    await _rememberProfileComplete(user.id, model.isProfileComplete);
    return (model, false);
  }

  /// The patient as best known when their profile cannot be read: as they
  /// were a moment ago if this is the same patient, otherwise from the auth
  /// record, with setup marked done if it was the last time it was read on
  /// this device.
  Future<UserModel> _userWhenProfileUnreadable(
    User user,
    String? fallbackEmail,
  ) async {
    final previous = currentUser;
    if (previous != null && previous.id == user.id) return previous;
    return _userFromRow(
      user,
      _metadataRow(user),
      fallbackEmail: fallbackEmail,
      isProfileComplete: await _recalledProfileComplete(user.id),
    );
  }

  /// [isProfileComplete] overrides what the row says, for a row that is only
  /// a stand-in for one that could not be read.
  UserModel _userFromRow(
    User user,
    Map<String, dynamic>? profileRow, {
    required String? fallbackEmail,
    required bool? isProfileComplete,
  }) {
    final fullName = profileRow?['full_name']?.toString().trim() ?? '';
    final city = profileRow?['city']?.toString().trim() ?? '';
    final resolvedEmail =
        profileRow?['email']?.toString() ?? user.email ?? fallbackEmail ?? '';

    final dateOfBirth = _parseDate(profileRow?['date_of_birth']);

    return UserModel(
      id: user.id,
      name: fullName.isNotEmpty ? fullName : resolvedEmail,
      email: resolvedEmail,
      phone: profileRow?['phone']?.toString() ?? '',
      // Derived rather than left at 0. age and dob used to be filled only by
      // signup, so any rebuild of the session user silently zeroed them while
      // dateOfBirth carried the truth.
      age: _ageFromDateOfBirth(dateOfBirth) ?? 0,
      dob: dateOfBirth == null
          ? null
          : '${dateOfBirth.day.toString().padLeft(2, '0')}/'
                '${dateOfBirth.month.toString().padLeft(2, '0')}/'
                '${dateOfBirth.year}',
      dateOfBirth: dateOfBirth,
      isProfileComplete:
          isProfileComplete ?? (fullName.isNotEmpty && city.isNotEmpty),
    );
  }

  static String _profileCompleteKey(String userId) =>
      'auth.profile_complete.$userId';

  /// Kept on the device so an offline launch does not send a patient who has
  /// finished setup back to it. Only ever a hint: the next successful read
  /// replaces it.
  Future<void> _rememberProfileComplete(String userId, bool complete) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_profileCompleteKey(userId), complete);
    } catch (e) {
      debugPrint('could not remember profile completion: $e');
    }
  }

  Future<bool> _recalledProfileComplete(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_profileCompleteKey(userId)) ?? false;
    } catch (e) {
      return false;
    }
  }

  /// The profile row sign-up would have written, from the auth metadata.
  /// Null when the metadata holds nothing worth writing.
  Map<String, dynamic>? _metadataRow(User user) {
    final metadata = user.userMetadata ?? const <String, dynamic>{};
    final fullName = metadata['full_name']?.toString().trim() ?? '';
    final phone = metadata['phone']?.toString().trim() ?? '';
    final dateOfBirth = metadata['date_of_birth']?.toString().trim();
    if (fullName.isEmpty && phone.isEmpty && user.email == null) return null;

    return {
      'id': user.id,
      'full_name': fullName,
      'phone': phone,
      'email': user.email,
      // Signup collects this, so it belongs in the seeded row. Leaving it out
      // meant a patient whose row was seeded here had no date of birth, and
      // profile setup then wrote that null back over the real one.
      'date_of_birth': (dateOfBirth == null || dateOfBirth.isEmpty)
          ? null
          : dateOfBirth,
    };
  }

  /// Creates the patient's profile row from the metadata stored at signup.
  /// Returns null if it cannot be written.
  Future<Map<String, dynamic>?> _createProfileFromMetadata(User user) async {
    final row = _metadataRow(user);
    if (row == null) return null;
    try {
      await _supabase
          .from('profiles')
          .upsert(row, onConflict: 'id', ignoreDuplicates: true);
      return row;
    } catch (e) {
      debugPrint('could not seed profile from signup metadata: $e');
      return null;
    }
  }

  int? _ageFromDateOfBirth(DateTime? dateOfBirth) {
    if (dateOfBirth == null) return null;
    final today = DateTime.now();
    var age = today.year - dateOfBirth.year;
    if (today.month < dateOfBirth.month ||
        (today.month == dateOfBirth.month && today.day < dateOfBirth.day)) {
      age--;
    }
    return age < 0 ? null : age;
  }

  /// Parses the `dd/MM/yyyy` string the signup form produces.
  DateTime? _parseDobString(String? dob) {
    if (dob == null || dob.isEmpty) return null;
    final parts = dob.split('/');
    if (parts.length != 3) return null;
    final day = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final year = int.tryParse(parts[2]);
    if (day == null || month == null || year == null) return null;
    return DateTime(year, month, day);
  }

  /// Formats a date for a Postgres `date` column, which takes no time part.
  String? _dateOnly(DateTime? value) =>
      value?.toIso8601String().split('T').first;

  DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }

  /// Emails a password-reset link to [email]. Returns whether the request was
  /// accepted; [failure] says why not.
  ///
  /// Supabase answers the same whether or not the address has an account, so
  /// the screen must not claim one exists. The link has to be opened in the
  /// same browser or on the same device that asked for it: the reset is a
  /// code exchange whose secret half stays here.
  Future<bool> requestPasswordReset(String email) async {
    failure = AuthFailure.none;
    try {
      await _supabase.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: _mobileAuthRedirect,
      );
      return true;
    } catch (e) {
      errorMessage = e.toString();
      failure = classifyAuthError(e);
      notifyListeners();
      return false;
    }
  }

  /// Sets the signed-in patient's password, ending a reset. Returns whether
  /// it was saved; [failure] says why not.
  Future<bool> updatePassword(String password) async {
    isLoading = true;
    failure = AuthFailure.none;
    notifyListeners();
    try {
      await _supabase.auth.updateUser(UserAttributes(password: password));
      isRecoveringPassword = false;
      return true;
    } catch (e) {
      errorMessage = e.toString();
      failure = classifyAuthError(e);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Permanently deletes the signed-in patient's account and everything
  /// stored for them, then ends the session on this device. Returns whether
  /// the account was deleted; on failure nothing is removed and the patient
  /// stays signed in.
  ///
  /// The database function `delete_my_account` removes the login, and every
  /// table cascades from it.
  Future<bool> deleteAccount() async {
    if (_supabase.auth.currentUser == null) return false;
    isLoading = true;
    failure = AuthFailure.none;
    notifyListeners();
    try {
      await _supabase.rpc('delete_my_account');
    } catch (e) {
      errorMessage = e.toString();
      failure = classifyAuthError(e);
      isLoading = false;
      notifyListeners();
      return false;
    }
    // The login no longer exists, so the server may refuse the sign-out;
    // signOut() clears this device either way.
    await signOut();
    return true;
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
