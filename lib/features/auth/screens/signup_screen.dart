import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/locale/digits.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/calendar.dart';
import '../../../l10n/app_localizations.dart';
import '../auth_feedback.dart';
import '../auth_notifier.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  DateTime? _selectedDob;
  int? _selectedDay;
  int? _selectedMonth;
  int? _selectedYear;
  bool _emailTaken = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authNotifier = context.watch<AuthNotifier>();
    final l10n = AppLocalizations.of(context)!;
    // Month names in the app's language. These were a fixed English list.
    final monthFormat = DateFormat.MMM(l10n.localeName);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.signUp),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: authNotifier.isLoading ? null : () => context.go('/login'),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.createAccount,
                      style: Theme.of(context).textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _nameController,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      decoration: InputDecoration(
                        labelText: l10n.name,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if ((value?.trim() ?? '').isEmpty) {
                          return l10n.enterYourName;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(
                        labelText: l10n.email,
                        border: const OutlineInputBorder(),
                        errorStyle: const TextStyle(fontSize: 14),
                      ),
                      onChanged: (_) {
                        if (_emailTaken) setState(() => _emailTaken = false);
                      },
                      validator: (value) {
                        final email = value?.trim() ?? '';
                        if (email.isEmpty) {
                          return l10n.enterYourEmail;
                        }
                        if (!email.contains('@') || !email.contains('.')) {
                          return l10n.enterValidEmail;
                        }
                        if (_emailTaken) {
                          return l10n.emailAlreadyRegistered;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: true,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: l10n.password,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final password = value ?? '';
                        if (password.isEmpty) {
                          return l10n.enterPassword;
                        }
                        if (password.length < 8) {
                          return l10n.passwordMinEight;
                        }
                        if (!RegExp(
                          r'[!@#$%^&*(),.?":{}|<>_\-+=\[\]\\;/`~]',
                        ).hasMatch(password)) {
                          return l10n.passwordNeedsSpecial;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      decoration: InputDecoration(
                        labelText: l10n.phone,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final phone = value?.trim() ?? '';
                        if (phone.isEmpty) {
                          return l10n.enterPhoneNumber;
                        }
                        if (phone.length < 10) {
                          return l10n.enterValidPhone;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    FormField<DateTime>(
                      validator: (_) {
                        if (_selectedDay == null ||
                            _selectedMonth == null ||
                            _selectedYear == null) {
                          return l10n.selectDateOfBirth;
                        }
                        final dob = _selectedDob;
                        if (dob != null && dob.isAfter(DateTime.now())) {
                          // The year list starts at the current year, so a
                          // later month in it produced a negative age.
                          return l10n.dateOfBirthInFuture;
                        }
                        return null;
                      },
                      builder: (field) {
                        final now = DateTime.now();
                        return InputDecorator(
                          decoration: InputDecoration(
                            labelText: l10n.dateOfBirth,
                            border: const OutlineInputBorder(),
                            errorText: field.errorText,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<int>(
                                    value: _selectedDay,
                                    hint: Text(l10n.dayLabel),
                                    isExpanded: true,
                                    items: [
                                      // Only the days the chosen month has.
                                      // Offering 31 for every month let
                                      // DateTime normalise 31 February into
                                      // 3 March without telling anyone.
                                      for (
                                        var day = 1;
                                        day <= _daysInSelectedMonth;
                                        day++
                                      )
                                        DropdownMenuItem<int>(
                                          value: day,
                                          child: Text(
                                            localDigits(context, day),
                                          ),
                                        ),
                                    ],
                                    onChanged: authNotifier.isLoading
                                        ? null
                                        : (value) {
                                            setState(() {
                                              _selectedDay = value;
                                              _updateSelectedDob();
                                              field.didChange(_selectedDob);
                                            });
                                          },
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<int>(
                                    value: _selectedMonth,
                                    hint: Text(l10n.monthLabel),
                                    isExpanded: true,
                                    items: [
                                      for (var month = 1; month <= 12; month++)
                                        DropdownMenuItem<int>(
                                          value: month,
                                          child: Text(
                                            monthFormat.format(
                                              DateTime(2000, month),
                                            ),
                                          ),
                                        ),
                                    ],
                                    onChanged: authNotifier.isLoading
                                        ? null
                                        : (value) {
                                            setState(() {
                                              _selectedMonth = value;
                                              _updateSelectedDob();
                                              field.didChange(_selectedDob);
                                            });
                                          },
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<int>(
                                    value: _selectedYear,
                                    hint: Text(l10n.yearLabel),
                                    isExpanded: true,
                                    items: [
                                      for (
                                        var year = now.year;
                                        year >= 1930;
                                        year--
                                      )
                                        DropdownMenuItem<int>(
                                          value: year,
                                          child: Text(
                                            localDigits(context, year),
                                          ),
                                        ),
                                    ],
                                    onChanged: authNotifier.isLoading
                                        ? null
                                        : (value) {
                                            setState(() {
                                              _selectedYear = value;
                                              _updateSelectedDob();
                                              field.didChange(_selectedDob);
                                            });
                                          },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: authNotifier.isLoading ? null : _handleSignup,
                      child: authNotifier.isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(l10n.signUp),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: authNotifier.isLoading
                          ? null
                          : () => context.go('/login'),
                      child: Text(l10n.backToLogin),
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

  Future<void> _handleSignup() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final email = _emailController.text.trim();

    final authNotifier = context.read<AuthNotifier>();
    await authNotifier.signup(
      _nameController.text.trim(),
      email,
      _passwordController.text,
      // Stored with ASCII digits, whichever the patient typed.
      toAsciiDigits(_phoneController.text.trim()),
      _ageFromDateOfBirth(_selectedDob!),
      dob: _selectedDob != null
          ? '${_selectedDob!.day.toString().padLeft(2, '0')}/${_selectedDob!.month.toString().padLeft(2, '0')}/${_selectedDob!.year}'
          : null,
    );

    if (mounted) {
      final l10n = AppLocalizations.of(context)!;
      if (authNotifier.emailAlreadyRegistered) {
        setState(() => _emailTaken = true);
        _formKey.currentState!.validate();
        return;
      }
      final pendingEmail = authNotifier.pendingConfirmationEmail;
      if (pendingEmail != null) {
        // The account exists but has no session until the address is
        // confirmed, so there is nothing to set up yet. Profile setup used to
        // open here, fail to save, and offer no way out.
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(l10n.confirmEmailTitle),
            content: Text(l10n.confirmEmailMessage(pendingEmail)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.ok),
              ),
            ],
          ),
        );
        if (mounted) context.go('/login');
        return;
      }
      if (authNotifier.currentUser == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(authFailureMessage(authNotifier.failure, l10n)),
          ),
        );
        return;
      }
      context.go('/profile-setup');
    }
  }

  /// Days in the chosen month, defaulting to 31 until one is picked.
  int get _daysInSelectedMonth {
    final month = _selectedMonth;
    if (month == null) return 31;
    // Default to a leap year so February still offers 29 before a year is
    // chosen; picking the year re-runs this and drops it if it does not apply.
    return daysInMonth(_selectedYear ?? 2024, month);
  }

  void _updateSelectedDob() {
    // Shortening the month can strand a day that no longer exists.
    if (_selectedDay != null && _selectedDay! > _daysInSelectedMonth) {
      _selectedDay = null;
    }

    if (_selectedDay == null ||
        _selectedMonth == null ||
        _selectedYear == null) {
      _selectedDob = null;
      return;
    }

    _selectedDob = DateTime(_selectedYear!, _selectedMonth!, _selectedDay!);
  }

  int _ageFromDateOfBirth(DateTime dateOfBirth) {
    final today = DateTime.now();
    var age = today.year - dateOfBirth.year;
    if (today.month < dateOfBirth.month ||
        (today.month == dateOfBirth.month && today.day < dateOfBirth.day)) {
      age--;
    }
    return age;
  }
}
