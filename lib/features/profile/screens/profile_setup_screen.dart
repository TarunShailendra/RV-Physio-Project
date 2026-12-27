import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/locale/digits.dart';
import '../../../core/theme/patient_colors.dart';
import '../../../core/widgets/patient_slider.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/auth_notifier.dart';
import '../models/profile_model.dart';
import '../profile_labels.dart';
import '../profile_notifier.dart';
import '../profile_validators.dart';

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cityController = TextEditingController();
  final _occupationController = TextEditingController();
  final _symptomDurationController = TextEditingController();
  final _childrenAgesController = TextEditingController();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  DateTime? _dateOfBirth;
  String? _selectedIncontinenceTypeKey;
  bool _hasSoughtTreatment = false;
  String? _maritalStatus;
  bool? _hasChildren;
  String? _deliveryType;
  double _childbirthPainLevel = 0;
  bool _hasDiabetes = false;
  bool _hasHypertension = false;
  String? _gender;

  /// True when the screen opened onto an existing profile, i.e. the patient
  /// came from Edit Profile rather than from signup.
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    // Known before the profile loads, so the app bar is right from the first
    // frame. Waiting for the load meant an early tap on back took an editing
    // patient to /login as if this were first-time setup.
    _isEditing =
        context.read<AuthNotifier>().currentUser?.isProfileComplete ?? false;
    // Without this the form opens blank and saveProfile upserts the full
    // column set, so editing one field nulled out everything else.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadExisting());
  }

  Future<void> _loadExisting() async {
    if (!mounted) return;
    final auth = context.read<AuthNotifier>();
    final user = auth.currentUser;
    final notifier = context.read<ProfileNotifier>();
    await notifier.loadProfile();
    if (!mounted || auth.currentUser?.id != user?.id) return;
    final loaded = notifier.profile;
    final p = loaded?.userId == user?.id ? loaded : null;

    setState(() {
      // A row alone does not mean the patient has filled this in: signup
      // creates a stub holding only name, phone and email. Treat it as an
      // edit only once the form has actually been completed, otherwise a new
      // patient is sent to their profile instead of on to the assessment.
      _isEditing = _isEditing || (p?.city.trim().isNotEmpty ?? false);
      final storedName = (p?.fullName ?? '').trim();
      final storedEmail = (p?.email ?? user?.email ?? '').trim();
      final name =
          (storedName.isEmpty || storedName == storedEmail) && !_isEditing
          ? (user?.name ?? '').trim()
          : storedName;
      _fullNameController.text = name == storedEmail ? '' : name;
      final phone = (p?.phone ?? '').trim();
      _phoneController.text = phone.isEmpty && !_isEditing
          ? user?.phone ?? ''
          : phone;
      _dateOfBirth = p?.dateOfBirth ?? (_isEditing ? null : user?.dateOfBirth);
      if (p == null) return;
      _cityController.text = p.city;
      _occupationController.text = p.occupation;
      _symptomDurationController.text = p.symptomDurationMonths.toString();
      _selectedIncontinenceTypeKey = _keyForIncontinenceType(
        p.incontinenceType,
      );
      _hasSoughtTreatment = p.hasSoughtTreatment;
      _maritalStatus = p.maritalStatus;
      _hasChildren = p.hasChildren;
      _deliveryType = p.deliveryType;
      _childrenAgesController.text = p.childrenAges ?? '';
      _childbirthPainLevel = (p.childbirthPainLevel ?? 0)
          .clamp(0, 10)
          .toDouble();
      _heightController.text = p.heightCm?.toString() ?? '';
      _weightController.text = p.weightKg?.toString() ?? '';
      _hasDiabetes = p.hasDiabetes;
      _hasHypertension = p.hasHypertension;
      _gender = p.gender;
    });

    // The profile is finished, but AuthNotifier could not read it at sign-in
    // — a new device, offline — and so still says setup is not done. The
    // route guard reads AuthNotifier: without this, Back to /profile was
    // bounced straight back here. After the form is filled, so a slow read
    // does not hold it blank.
    if ((p?.city.trim().isNotEmpty ?? false) &&
        !(auth.currentUser?.isProfileComplete ?? false)) {
      await auth.refreshProfile();
    }
  }

  String _formatDob(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/'
      '${value.year}';

  Future<void> _pickDateOfBirth(FormFieldState<DateTime> field) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 30, now.month, now.day),
      firstDate: DateTime(now.year - 120),
      // A date of birth cannot be in the future, so the picker will not offer
      // one; the signup form has to say so in words because its three
      // dropdowns can be set to anything.
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    setState(() => _dateOfBirth = picked);
    field.didChange(picked);
  }

  /// Inverse of [_getEnglishIncontinenceType]. Returns null for anything the
  /// dropdown does not offer, so it cannot be handed a value it has no item
  /// for.
  String? _keyForIncontinenceType(String stored) {
    final key = stored.trim().toLowerCase();
    return incontinenceTypeKeys.contains(key) ? key : null;
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _cityController.dispose();
    _occupationController.dispose();
    _symptomDurationController.dispose();
    _childrenAgesController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final profileNotifier = context.watch<ProfileNotifier>();
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        // Editing goes back to the profile. First-time setup has nowhere to
        // go back to: /login bounces a signed-in patient straight here, so
        // back did nothing. Signing out is the way out instead.
        leading: _isEditing
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => context.go('/profile'),
              )
            : IconButton(
                icon: const Icon(Icons.logout),
                tooltip: l10n.logOut,
                onPressed: _signOut,
              ),
        title: Text(l10n.profileSetup),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.profileSetup,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 24),
                    if (profileNotifier.loadFailed) ...[
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.cloud_off_outlined),
                          title: Text(l10n.profileLoadFailed),
                          subtitle: Text(
                            profileFailureMessage(
                              profileNotifier.failure,
                              l10n,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: profileNotifier.isLoading
                                ? null
                                : _loadExisting,
                            child: Text(l10n.retry),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    // Signup asks for these three, but nothing asked for
                    // them again, so a patient whose row had lost them had no
                    // way to put them back and their profile showed no name,
                    // no phone number and no age.
                    TextFormField(
                      controller: _fullNameController,
                      textCapitalization: TextCapitalization.words,
                      autofillHints: const [AutofillHints.name],
                      decoration: InputDecoration(
                        labelText: l10n.name,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) => validateProfileName(value, l10n),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      decoration: InputDecoration(
                        labelText: l10n.phone,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final phone = value?.trim() ?? '';
                        if (phone.isEmpty) return l10n.enterPhoneNumber;
                        if (phone.length < 10) return l10n.enterValidPhone;
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    FormField<DateTime>(
                      initialValue: _dateOfBirth,
                      validator: (_) =>
                          _dateOfBirth == null ? l10n.selectDateOfBirth : null,
                      builder: (field) => InkWell(
                        onTap: () => _pickDateOfBirth(field),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: l10n.dateOfBirth,
                            border: const OutlineInputBorder(),
                            errorText: field.errorText,
                            suffixIcon: const Icon(Icons.calendar_today),
                          ),
                          child: Text(
                            _dateOfBirth == null
                                ? l10n.notProvided
                                : localDigits(
                                    context,
                                    _formatDob(_dateOfBirth!),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _cityController,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.city,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if ((value?.trim() ?? '').isEmpty) {
                          return l10n.enterYourCity;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _occupationController,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.occupation,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if ((value?.trim() ?? '').isEmpty) {
                          return l10n.enterYourOccupation;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedIncontinenceTypeKey,
                      decoration: InputDecoration(
                        labelText: l10n.incontinenceType,
                        border: const OutlineInputBorder(),
                      ),
                      items: incontinenceTypeKeys.map((key) {
                        return DropdownMenuItem<String>(
                          value: key,
                          child: Text(incontinenceLabel(key, l10n)),
                        );
                      }).toList(),
                      onChanged: profileNotifier.isLoading
                          ? null
                          : (value) => setState(() {
                              _selectedIncontinenceTypeKey = value;
                            }),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return l10n.selectIncontinenceType;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _symptomDurationController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: l10n.symptomDurationMonths,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) =>
                          validateSymptomDuration(value, l10n),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: SwitchListTile(
                        value: _hasSoughtTreatment,
                        activeThumbColor: palette.accent,
                        title: Text(l10n.haveYouSoughtTreatment),
                        onChanged: profileNotifier.isLoading
                            ? null
                            : (value) => setState(() {
                                _hasSoughtTreatment = value;
                              }),
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _maritalStatus,
                      decoration: InputDecoration(
                        labelText: l10n.maritalStatus,
                        border: const OutlineInputBorder(),
                      ),
                      items: maritalStatuses
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(maritalLabel(value, l10n)),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _maritalStatus = value),
                    ),
                    const SizedBox(height: 16),
                    SwitchListTile(
                      value: _hasChildren ?? false,
                      title: Text(l10n.haveChildren),
                      onChanged: (value) =>
                          setState(() => _hasChildren = value),
                    ),
                    if (_hasChildren == true) ...[
                      DropdownButtonFormField<String>(
                        initialValue: _deliveryType,
                        decoration: InputDecoration(
                          labelText: l10n.deliveryTypeLabel,
                          border: const OutlineInputBorder(),
                        ),
                        items: deliveryTypes
                            .map(
                              (value) => DropdownMenuItem(
                                value: value,
                                child: Text(deliveryLabel(value, l10n)),
                              ),
                            )
                            .toList(),
                        onChanged: (value) =>
                            setState(() => _deliveryType = value),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _childrenAgesController,
                        decoration: InputDecoration(
                          labelText: l10n.childrenAgesLabel,
                          hintText: l10n.childrenAgesHint,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      if (_deliveryType != null &&
                          _deliveryType != 'Vaginal delivery') ...[
                        const SizedBox(height: 12),
                        Text(
                          l10n.childbirthPainLevel(
                            _childbirthPainLevel.round(),
                          ),
                        ),
                        PatientSlider(
                          value: _childbirthPainLevel.round(),
                          min: 0,
                          max: 10,
                          valueLabel: l10n.childbirthPainLevel,
                          onChanged: (value) => setState(
                            () => _childbirthPainLevel = value.toDouble(),
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _heightController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: l10n.heightCmOptional,
                              border: const OutlineInputBorder(),
                              errorMaxLines: 3,
                            ),
                            validator: (value) => validateHeightCm(value, l10n),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _weightController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: l10n.weightKgOptional,
                              border: const OutlineInputBorder(),
                              errorMaxLines: 3,
                            ),
                            validator: (value) => validateWeightKg(value, l10n),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      value: _hasDiabetes,
                      title: Text(l10n.haveDiabetes),
                      onChanged: (value) =>
                          setState(() => _hasDiabetes = value),
                    ),
                    SwitchListTile(
                      value: _hasHypertension,
                      title: Text(l10n.haveHypertension),
                      onChanged: (value) =>
                          setState(() => _hasHypertension = value),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _gender,
                      decoration: InputDecoration(
                        labelText: l10n.gender,
                        border: const OutlineInputBorder(),
                      ),
                      items: genders
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(genderLabel(value, l10n)),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() => _gender = value),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: palette.onAccent,
                      ),
                      // Not after a failed load: the form is blank then, and
                      // saving it would null out every optional answer.
                      onPressed:
                          profileNotifier.isLoading ||
                              profileNotifier.loadFailed
                          ? null
                          : _handleSubmit,
                      child: profileNotifier.isLoading
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: palette.accent,
                              ),
                            )
                          : Text(l10n.continueText),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _signOut() async {
    await context.read<AuthNotifier>().signOut();
    if (mounted) context.go('/login');
  }

  Future<void> _handleSubmit() async {
    FocusScope.of(context).unfocus();
    final invalidFields = _formKey.currentState!.validateGranularly();
    if (invalidFields.isNotEmpty) {
      final firstInvalidField = invalidFields.first;
      // Wait for the form to lay out its validation messages before scrolling.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !firstInvalidField.mounted) return;
        Scrollable.ensureVisible(
          firstInvalidField.context,
          alignment: 0.2,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 250),
        );
      });
      return;
    }

    final authNotifier = context.read<AuthNotifier>();
    final currentUser = authNotifier.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.sessionExpired)),
      );
      context.go('/login');
      return;
    }
    // The form owns these now. Falling back to the session user kept a stale
    // null in play whenever the profile row had lost its date of birth.
    final parsedDob = _dateOfBirth ?? currentUser.dateOfBirth;
    // Stored with ASCII digits, whichever the patient typed.
    final phone = toAsciiDigits(_phoneController.text.trim());

    // Map selected key back to English value for storage
    final incontinenceTypeValue = _getEnglishIncontinenceType(
      _selectedIncontinenceTypeKey!,
    );

    // Delivery type, ages and pain are only asked of a patient with children.
    // Switching children off hides them but kept their values, which were
    // then saved as if answered.
    final hasChildren = _hasChildren == true;
    final childrenAges = toAsciiDigits(_childrenAgesController.text.trim());

    final profileNotifier = context.read<ProfileNotifier>();
    final loaded = profileNotifier.profile;

    final profile = ProfileModel(
      userId: currentUser.id,
      // When setup was first finished. Passing nothing made every edit
      // restamp it with the current time.
      profileCompletedAt: loaded?.userId == currentUser.id
          ? loaded?.profileCompletedAt
          : null,
      city: _cityController.text.trim(),
      occupation: _occupationController.text.trim(),
      incontinenceType: incontinenceTypeValue,
      // The validator has refused anything unreadable by now.
      symptomDurationMonths: parseSymptomDuration(
        _symptomDurationController.text,
      )!,
      hasSoughtTreatment: _hasSoughtTreatment,
      fullName: _fullNameController.text.trim(),
      phone: phone.isEmpty ? currentUser.phone : phone,
      email: currentUser.email,
      dateOfBirth: parsedDob,
      maritalStatus: _maritalStatus,
      hasChildren: _hasChildren,
      deliveryType: hasChildren ? _deliveryType : null,
      childrenAges: hasChildren && childrenAges.isNotEmpty
          ? childrenAges
          : null,
      childbirthPainLevel:
          hasChildren &&
              _deliveryType != null &&
              _deliveryType != 'Vaginal delivery'
          ? _childbirthPainLevel.round()
          : null,
      // The validators have refused anything unreadable by now, so null here
      // only ever means the patient left the field blank.
      heightCm: parseMeasurement(_heightController.text),
      weightKg: parseMeasurement(_weightController.text),
      hasDiabetes: _hasDiabetes,
      hasHypertension: _hasHypertension,
      gender: _gender,
    );

    final saved = await profileNotifier.saveProfile(profile);
    if (!mounted || authNotifier.currentUser?.id != currentUser.id) return;

    // Refresh before navigating, so the guard sees the completed profile.
    // Uses the notifier captured above rather than reading from context,
    // which is no longer safe after the await.
    if (saved) await authNotifier.refreshProfile();

    if (mounted && authNotifier.currentUser?.id == currentUser.id) {
      if (!saved) {
        // Not errorMessage: that is the raw exception, Postgres codes and all.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              profileFailureMessage(
                profileNotifier.failure,
                AppLocalizations.of(context)!,
              ),
            ),
          ),
        );
        return;
      }
      // Signup continues into the assessment; an edit goes back where it
      // came from. This always went to the ICIQ.
      context.go(_isEditing ? '/profile' : '/iciq');
    }
  }

  String _getEnglishIncontinenceType(String key) {
    switch (key) {
      case 'stress':
        return 'Stress';
      case 'urge':
        return 'Urge';
      case 'mixed':
        return 'Mixed';
      case 'unknown':
        return 'Unknown';
      default:
        return 'Unknown';
    }
  }
}
