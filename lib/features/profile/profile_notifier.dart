import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models/profile_model.dart';

/// Columns that signup fills in and profile setup does not ask about again.
/// A null for one of these means "not loaded", never "clear it".
const _signupOwnedColumns = {'full_name', 'phone', 'email', 'date_of_birth'};

/// Builds the row `saveProfile` upserts.
///
/// Split out of the notifier so it can be tested: the notifier itself reaches
/// through `Supabase.instance.client`, which no unit test here can stand up.
@visibleForTesting
Map<String, dynamic> buildProfileUpsertRow(
  ProfileModel p,
  DateTime completedAt,
) {
  final row = <String, dynamic>{
    'id': p.userId,
    'full_name': p.fullName,
    'city': p.city,
    'occupation': p.occupation,
    'incontinence_type': p.incontinenceType,
    'symptom_duration_months': p.symptomDurationMonths,
    'has_sought_treatment': p.hasSoughtTreatment,
    'date_of_birth': p.dateOfBirth?.toIso8601String().split('T').first,
    // toUtc() before serialising: a local DateTime's ISO string carries no
    // offset, so Postgres reads the wall-clock reading as UTC and stores a
    // timestamptz a whole timezone out.
    'profile_completed_at': completedAt.toUtc().toIso8601String(),
    'phone': p.phone,
    'email': p.email,
    'marital_status': p.maritalStatus,
    'has_children': p.hasChildren,
    'delivery_type': p.deliveryType,
    'children_ages': p.childrenAges,
    'childbirth_pain_level': p.childbirthPainLevel,
    'height_cm': p.heightCm,
    'weight_kg': p.weightKg,
    'has_diabetes': p.hasDiabetes,
    'has_hypertension': p.hasHypertension,
    'gender': p.gender,
  };

  // The childbirth answers belong to a patient with children. Written for
  // anyone else they are stale answers from before has_children was turned
  // off, so they are cleared rather than kept.
  if (p.hasChildren != true) {
    row['delivery_type'] = null;
    row['children_ages'] = null;
    row['childbirth_pain_level'] = null;
  }

  // Signup owns full_name, phone, email and date_of_birth; profile setup only
  // passes them back through. Sending them as null would blank out what
  // signup wrote, which is how patients ended up with no phone number and no
  // age on a profile they had filled in correctly. An upsert leaves alone a
  // column it is not given, so dropping the nulls keeps the stored value.
  row.removeWhere(
    (key, value) => value == null && _signupOwnedColumns.contains(key),
  );

  return row;
}

/// Why the last profile load or save failed, so the screen can say something
/// a patient can act on. [ProfileNotifier.errorMessage] used to go straight
/// to a snackbar, which put Postgres codes and RLS policy names in front of
/// patients.
enum ProfileFailure { none, network, unknown }

class ProfileNotifier extends ChangeNotifier {
  SupabaseClient get _supabase => Supabase.instance.client;

  ProfileModel? profile;
  bool isLoading = false;

  /// The raw error, for logs only. Show [failure] instead.
  String? errorMessage;

  /// Kind of the last failure, or [ProfileFailure.none].
  ProfileFailure failure = ProfileFailure.none;

  /// True when the last [loadProfile] failed, as opposed to finding no row.
  /// Screens need to tell those apart: one is worth retrying, and showing
  /// "Not provided" for every field after a failed load misled patients.
  bool loadFailed = false;

  @visibleForTesting
  static ProfileFailure classify(Object error) {
    final text = error.toString().toLowerCase();
    if (error is TimeoutException ||
        text.contains('socket') ||
        text.contains('failed host lookup') ||
        text.contains('clientexception') ||
        text.contains('connection') ||
        text.contains('timeout')) {
      return ProfileFailure.network;
    }
    return ProfileFailure.unknown;
  }

  void _fail(Object error) {
    debugPrint('profile request failed: $error');
    errorMessage = error.toString();
    failure = classify(error);
  }

  /// Clears the loaded profile. Called when the session ends so the next
  /// patient to sign in on this device does not see the previous one's data.
  int _session = 0;

  bool _isCurrent(int session, String userId) =>
      session == _session && _supabase.auth.currentUser?.id == userId;

  void reset() {
    _session++;
    profile = null;
    isLoading = false;
    errorMessage = null;
    failure = ProfileFailure.none;
    loadFailed = false;
    notifyListeners();
  }

  Future<void> loadProfile() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    final session = _session;

    isLoading = true;
    errorMessage = null;
    failure = ProfileFailure.none;
    loadFailed = false;
    notifyListeners();

    try {
      final row = await _supabase
          .from('profiles')
          .select(
            'id, full_name, city, occupation, incontinence_type, symptom_duration_months, has_sought_treatment, date_of_birth, profile_completed_at, phone, email, marital_status, has_children, delivery_type, children_ages, childbirth_pain_level, height_cm, weight_kg, has_diabetes, has_hypertension, gender',
          )
          .eq('id', user.id)
          .maybeSingle();
      if (!_isCurrent(session, user.id)) return;
      profile = row == null ? null : ProfileModel.fromJson(row);
    } catch (e) {
      if (!_isCurrent(session, user.id)) return;
      _fail(e);
      loadFailed = true;
    } finally {
      if (_isCurrent(session, user.id)) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> saveProfile(ProfileModel p) async {
    final session = _session;
    if (!_isCurrent(session, p.userId)) return false;
    isLoading = true;
    errorMessage = null;
    failure = ProfileFailure.none;
    notifyListeners();

    try {
      // Kept from the first completion when it is known, so an edit does not
      // move it. Falls back to what was loaded for this patient, then to now.
      final loaded = profile?.userId == p.userId ? profile : null;
      final completedAt =
          p.profileCompletedAt ?? loaded?.profileCompletedAt ?? DateTime.now();
      final row = buildProfileUpsertRow(p, completedAt);

      await _supabase.from('profiles').upsert(row, onConflict: 'id');
      if (!_isCurrent(session, p.userId)) return false;
      profile = ProfileModel(
        userId: p.userId,
        city: p.city,
        occupation: p.occupation,
        incontinenceType: p.incontinenceType,
        symptomDurationMonths: p.symptomDurationMonths,
        hasSoughtTreatment: p.hasSoughtTreatment,
        fullName: p.fullName,
        phone: p.phone,
        email: p.email,
        dateOfBirth: p.dateOfBirth,
        profileCompletedAt: completedAt,
        maritalStatus: p.maritalStatus,
        hasChildren: p.hasChildren,
        deliveryType: p.deliveryType,
        childrenAges: p.childrenAges,
        childbirthPainLevel: p.childbirthPainLevel,
        heightCm: p.heightCm,
        weightKg: p.weightKg,
        hasDiabetes: p.hasDiabetes,
        hasHypertension: p.hasHypertension,
        gender: p.gender,
      );
      return true;
    } catch (e) {
      if (_isCurrent(session, p.userId)) _fail(e);
      return false;
    } finally {
      if (_isCurrent(session, p.userId)) {
        isLoading = false;
        notifyListeners();
      }
    }
  }
}
