import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/patient_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../auth_feedback.dart';
import '../auth_notifier.dart';

/// Where a patient who opened a password-reset link chooses a new password.
///
/// The link has already signed them in. The route guard keeps them here until
/// the new password is saved, then lets them on to the app.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthNotifier>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final saved = await auth.updatePassword(_password.text);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          saved ? l10n.passwordUpdated : authFailureMessage(auth.failure, l10n),
        ),
      ),
    );
    // On success the guard moves the patient on; nothing to navigate here.
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final auth = context.watch<AuthNotifier>();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.newPasswordTitle),
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: auth.isLoading ? null : auth.signOut,
            child: Text(l10n.logOut),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(24),
                shrinkWrap: true,
                children: [
                  TextFormField(
                    key: const ValueKey('new-password'),
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: l10n.newPassword,
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) => validateNewPassword(value, l10n),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('confirm-password'),
                    controller: _confirm,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: l10n.confirmNewPassword,
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) => value == _password.text
                        ? null
                        : l10n.passwordsDoNotMatch,
                    onFieldSubmitted: (_) => _save(),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: auth.isLoading ? null : _save,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: auth.isLoading
                        ? SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: palette.accent,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(l10n.savePassword),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
