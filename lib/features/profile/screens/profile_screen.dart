import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/locale/digits.dart';
import '../../../core/locale/locale_notifier.dart';
import '../../../core/theme/patient_colors.dart';
import '../../../core/theme/theme_preference.dart';
import '../../../l10n/app_localizations.dart';
import '../../assessment/notifiers/assessment_summary_notifier.dart';
import '../../auth/auth_notifier.dart';
import '../../dashboard/dashboard_notifier.dart';
import '../profile_labels.dart';
import '../profile_notifier.dart';
import '../profile_validators.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProfileNotifier>().loadProfile();
      // The three stat cards read DashboardNotifier.data, which only the
      // dashboard ever loaded. Opening the profile without visiting the
      // dashboard first showed dashes, and opening it afterwards showed
      // whatever was true when the dashboard was last built.
      final summary = context.read<AssessmentSummaryNotifier>();
      context.read<DashboardNotifier>().loadDashboard(
        protocol: summary.protocol,
        iciqScorePre: summary.iciq?.iciqScore,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final profileNotifier = context.watch<ProfileNotifier>();
    final profile = profileNotifier.profile;
    // Nothing to show rather than nothing filled in: say so and offer a
    // retry, instead of "Not provided" against every field.
    final loadFailed = profileNotifier.loadFailed && profile == null;
    final currentUser = context.watch<AuthNotifier>().currentUser;
    final l10n = AppLocalizations.of(context)!;
    final displayEmail = (profile?.email ?? currentUser?.email)?.trim() ?? '';
    final displayName = _displayName(
      profile?.fullName,
      currentUser?.name,
      displayEmail,
      l10n,
    );
    final displayAge = _ageFromDateOfBirth(profile?.dateOfBirth);
    // Real figures, or nothing. These three were hardcoded to 1, 0% and 0
    // regardless of what the patient had actually done.
    final dashboard = context.watch<DashboardNotifier>().data;

    return Scaffold(
      backgroundColor: palette.page,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(title: Text(l10n.profile), pinned: true),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: PatientColors.forest,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        backgroundColor: PatientColors.mint,
                        foregroundColor: PatientColors.forest,
                        child: Text(
                          displayName.isEmpty
                              ? 'U'
                              : displayName.characters.first.toUpperCase(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        displayName,
                        style: Theme.of(
                          context,
                        ).textTheme.titleLarge?.copyWith(color: Colors.white),
                      ),
                      if (displayEmail.isNotEmpty)
                        Text(
                          displayEmail,
                          style: const TextStyle(color: Colors.white70),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Stats row
                  Row(
                    children: [
                      _StatCard(
                        label: l10n.weekLabel,
                        value: dashboard == null
                            ? '--'
                            : localDigits(context, dashboard.currentWeek),
                      ),
                      const SizedBox(width: 12),
                      _StatCard(
                        label: l10n.adherence,
                        value: dashboard == null
                            ? '--'
                            : localDigits(
                                context,
                                '${dashboard.adherencePercentage.toStringAsFixed(0)}%',
                              ),
                      ),
                      const SizedBox(width: 12),
                      _StatCard(
                        // Whole training days this week, not exercises.
                        label: l10n.daysDone,
                        value: dashboard == null
                            ? '--'
                            : localDigits(
                                context,
                                '${dashboard.exercisesCompletedThisWeek}/'
                                '${dashboard.exercisesTargetThisWeek}',
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  if (loadFailed) ...[
                    _LoadFailedCard(
                      message: l10n.profileLoadFailed,
                      detail: profileFailureMessage(
                        profileNotifier.failure,
                        l10n,
                      ),
                      retryLabel: l10n.retry,
                      onRetry: profileNotifier.isLoading
                          ? null
                          : () => context.read<ProfileNotifier>().loadProfile(),
                    ),
                    const SizedBox(height: 24),
                  ] else ...[
                    // Profile details
                    //
                    // Every answer the patient gives during setup is shown
                    // back here. The screen used to render six of them and
                    // silently drop the rest, so most of what was asked for
                    // after signing up appeared nowhere in the app.
                    _SectionTitle(l10n.profileDetails),
                    _InfoCard(
                      children: [
                        _InfoRow(
                          icon: Icons.cake_outlined,
                          label: l10n.age,
                          value: displayAge == null
                              ? l10n.notProvided
                              : localDigits(context, displayAge),
                        ),
                        _InfoRow(
                          icon: Icons.person_outline,
                          label: l10n.gender,
                          value: _orNotProvided(
                            profile?.gender == null
                                ? null
                                : genderLabel(profile!.gender!, l10n),
                            l10n,
                          ),
                        ),
                        _InfoRow(
                          icon: Icons.phone_outlined,
                          label: l10n.phone,
                          value: _orNotProvided(profile?.phone, l10n),
                        ),
                        _InfoRow(
                          icon: Icons.email_outlined,
                          label: l10n.email,
                          value: _orNotProvided(profile?.email, l10n),
                        ),
                        _InfoRow(
                          icon: Icons.work_outline,
                          label: l10n.occupation,
                          value: _orNotProvided(profile?.occupation, l10n),
                        ),
                        _InfoRow(
                          icon: Icons.location_on_outlined,
                          label: l10n.city,
                          value: _orNotProvided(profile?.city, l10n),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    _SectionTitle(l10n.healthInfo),
                    _InfoCard(
                      children: [
                        _InfoRow(
                          icon: Icons.medical_information_outlined,
                          label: l10n.incontinenceType,
                          value: _orNotProvided(
                            profile?.incontinenceType == null
                                ? null
                                : incontinenceLabel(
                                    profile!.incontinenceType,
                                    l10n,
                                  ),
                            l10n,
                          ),
                        ),
                        _InfoRow(
                          icon: Icons.timer_outlined,
                          label: l10n.symptomDuration,
                          value: profile == null
                              ? l10n.notProvided
                              : localDigits(
                                  context,
                                  '${profile.symptomDurationMonths} ${l10n.months}',
                                ),
                        ),
                        _InfoRow(
                          icon: Icons.local_hospital_outlined,
                          label: l10n.soughtTreatment,
                          value: _yesNo(profile?.hasSoughtTreatment, l10n),
                        ),
                        _InfoRow(
                          icon: Icons.bloodtype_outlined,
                          label: l10n.diabetes,
                          value: _yesNo(profile?.hasDiabetes, l10n),
                        ),
                        _InfoRow(
                          icon: Icons.monitor_heart_outlined,
                          label: l10n.hypertension,
                          value: _yesNo(profile?.hasHypertension, l10n),
                        ),
                        _InfoRow(
                          icon: Icons.height_outlined,
                          label: l10n.heightCm,
                          value: localDigits(
                            context,
                            _orNotProvided(
                              _formatMeasurement(profile?.heightCm),
                              l10n,
                            ),
                          ),
                        ),
                        _InfoRow(
                          icon: Icons.monitor_weight_outlined,
                          label: l10n.weightKg,
                          value: localDigits(
                            context,
                            _orNotProvided(
                              _formatMeasurement(profile?.weightKg),
                              l10n,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    _SectionTitle(l10n.personalHistory),
                    _InfoCard(
                      children: [
                        _InfoRow(
                          icon: Icons.favorite_outline,
                          label: l10n.maritalStatus,
                          value: _orNotProvided(
                            profile?.maritalStatus == null
                                ? null
                                : maritalLabel(profile!.maritalStatus!, l10n),
                            l10n,
                          ),
                        ),
                        _InfoRow(
                          icon: Icons.child_care_outlined,
                          label: l10n.children,
                          value: _yesNo(profile?.hasChildren, l10n),
                        ),
                        // The three rows below only mean anything for a patient
                        // who has children, and setup does not collect them
                        // otherwise.
                        if (profile?.hasChildren == true) ...[
                          _InfoRow(
                            icon: Icons.pregnant_woman_outlined,
                            label: l10n.deliveryTypeLabel,
                            value: _orNotProvided(
                              profile?.deliveryType == null
                                  ? null
                                  : deliveryLabel(profile!.deliveryType!, l10n),
                              l10n,
                            ),
                          ),
                          _InfoRow(
                            icon: Icons.escalator_warning_outlined,
                            label: l10n.childrenAgesLabel,
                            // Ages, so shown in the locale's digits like the
                            // patient's own age above.
                            value: localDigits(
                              context,
                              _orNotProvided(profile?.childrenAges, l10n),
                            ),
                          ),
                          if (profile?.childbirthPainLevel != null)
                            _InfoRow(
                              icon: Icons.healing_outlined,
                              label: l10n.childbirthPain,
                              value: localDigits(
                                context,
                                '${profile!.childbirthPainLevel} / 10',
                              ),
                            ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Language
                  Text(
                    l10n.language,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const _LanguagePicker(),
                  const SizedBox(height: 24),
                  const _AppearancePicker(),

                  // Edit button
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/profile-setup'),
                      icon: const Icon(Icons.edit_outlined),
                      label: Text(l10n.editProfile),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.accent,
                        side: BorderSide(color: palette.accent),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final auth = context.read<AuthNotifier>();
                        await auth.signOut();
                        if (!context.mounted) return;
                        context.go('/login');
                      },
                      icon: const Icon(Icons.logout),
                      label: Text(l10n.logOut),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.error,
                        side: BorderSide(color: palette.error),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton.icon(
                      key: const ValueKey('delete-account'),
                      onPressed: () => _confirmDeleteAccount(context),
                      icon: const Icon(Icons.delete_forever_outlined),
                      label: Text(l10n.deleteAccount),
                      style: TextButton.styleFrom(
                        foregroundColor: palette.error,
                      ),
                    ),
                  ),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Asks before deleting the account for good, then deletes it.
  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final auth = context.read<AuthNotifier>();
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.deleteAccountTitle),
        content: Text(l10n.deleteAccountBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.deleteAccountConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final deleted = await auth.deleteAccount();
    if (!deleted) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.deleteAccountFailed)));
      return;
    }
    router.go('/login');
  }

  /// The patient's name for the header.
  ///
  /// AuthNotifier falls back to the email address when the profile row has no
  /// full name, so taking it unconditionally printed the address twice: once
  /// as the name and again as the subtitle beneath it.
  String _displayName(
    String? profileName,
    String? sessionName,
    String email,
    AppLocalizations l10n,
  ) {
    for (final candidate in [profileName, sessionName]) {
      final name = candidate?.trim();
      if (name != null && name.isNotEmpty && name != email) return name;
    }
    return l10n.user;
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
}

/// Shows a value, or "Not provided" when the patient left it blank.
///
/// Blank and absent are the same thing to a reader, so an empty string is
/// treated as missing rather than rendered as an empty row.
String _orNotProvided(String? value, AppLocalizations l10n) {
  final trimmed = value?.trim();
  return (trimmed == null || trimmed.isEmpty) ? l10n.notProvided : trimmed;
}

String _yesNo(bool? value, AppLocalizations l10n) => switch (value) {
  true => l10n.yes,
  false => l10n.no,
  null => l10n.notProvided,
};

/// Trims a trailing ".0" so a height entered as 165 does not read "165.0".
String? _formatMeasurement(double? value) {
  if (value == null) return null;
  return value == value.roundToDouble()
      ? value.round().toString()
      : value.toStringAsFixed(1);
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: palette.ink,
        ),
      ),
    );
  }
}

/// Lets the patient choose the app language.
///
/// The Kannada translation shipped complete and unreachable: MaterialApp set
/// no locale, so it appeared only if the whole device was in Kannada.
///
/// Until the patient chooses, the app follows the device, and the language it
/// is actually showing is the one marked here.
class _LanguagePicker extends StatelessWidget {
  const _LanguagePicker();

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final notifier = context.watch<LocaleNotifier>();
    final current =
        notifier.locale?.languageCode ??
        Localizations.localeOf(context).languageCode;

    return RadioGroup<String>(
      groupValue: current,
      onChanged: (value) {
        if (value != null) notifier.setLocale(Locale(value));
      },
      child: _InfoCard(
        children: [
          for (final option in <(String, String)>[
            ('en', l10n.languageEnglish),
            ('kn', l10n.languageKannada),
          ])
            RadioListTile<String>(
              value: option.$1,
              activeColor: palette.accent,
              contentPadding: EdgeInsets.zero,
              title: Text(option.$2, style: TextStyle(fontSize: 13)),
            ),
        ],
      ),
    );
  }
}

class _AppearancePicker extends StatelessWidget {
  const _AppearancePicker();

  @override
  Widget build(BuildContext context) {
    final preference = context.watch<ThemePreference?>();
    if (preference == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final labels = {
      ThemeMode.system: l10n.themeFollowDevice,
      ThemeMode.light: l10n.themeLight,
      ThemeMode.dark: l10n.themeDark,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(l10n.appearance),
          RadioGroup<ThemeMode>(
            groupValue: preference.mode,
            onChanged: (mode) {
              if (mode != null) preference.setMode(mode);
            },
            child: _InfoCard(
              children: [
                for (final option in labels.entries)
                  RadioListTile<ThemeMode>(
                    value: option.key,
                    contentPadding: EdgeInsets.zero,
                    title: Text(option.value),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  const _StatCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: palette.accent,
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final List<Widget> children;
  const _InfoCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(children: children),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      // The label takes the free space and the value sits against the right
      // edge, capped at 60% of the row so a long answer wraps instead of
      // running off the card. Splitting the row half-and-half between label
      // and value made each value start right after its own label, so the
      // values zig-zagged down the card on a wide screen.
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            Icon(icon, size: 20, color: palette.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 13, color: palette.muted),
              ),
            ),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
              child: Text(
                value,
                textAlign: TextAlign.end,
                softWrap: true,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: palette.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown in place of the profile details when they could not be loaded.
class _LoadFailedCard extends StatelessWidget {
  const _LoadFailedCard({
    required this.message,
    required this.detail,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String detail;
  final String retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return _InfoCard(
      children: [
        const SizedBox(height: 8),
        Icon(Icons.cloud_off_outlined, color: palette.accent),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: palette.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: palette.muted),
        ),
        TextButton(onPressed: onRetry, child: Text(retryLabel)),
      ],
    );
  }
}
