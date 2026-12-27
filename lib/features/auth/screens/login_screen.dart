import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/patient_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../auth_feedback.dart';
import '../auth_notifier.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    // Back from a sign-up that is waiting on email confirmation: the patient
    // has just typed this address, so they should not have to again.
    final pending = context.read<AuthNotifier>().pendingConfirmationEmail;
    if (pending != null) _emailController.text = pending;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Asks for the account's email and sends it a password-reset link.
  Future<void> _showForgotPassword(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.read<AuthNotifier>();
    final messenger = ScaffoldMessenger.of(context);
    final email = TextEditingController(text: _emailController.text.trim());
    final formKey = GlobalKey<FormState>();
    var sending = false;

    final message = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> send() async {
            if (!formKey.currentState!.validate()) return;
            setDialogState(() => sending = true);
            final sent = await auth.requestPasswordReset(email.text);
            if (!dialogContext.mounted) return;
            Navigator.of(dialogContext).pop(
              sent
                  ? l10n.resetLinkSent
                  : authFailureMessage(auth.failure, l10n),
            );
          }

          return AlertDialog(
            scrollable: true,
            title: Text(l10n.resetPasswordTitle),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.resetPasswordIntro),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('reset-email'),
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: InputDecoration(
                      labelText: l10n.email,
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) => validateEmailAddress(value, l10n),
                    onFieldSubmitted: (_) => send(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: sending
                    ? null
                    : () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: sending ? null : send,
                child: Text(l10n.sendResetLink),
              ),
            ],
          );
        },
      ),
    );
    email.dispose();
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _signIn(AuthNotifier auth, AppLocalizations l10n) async {
    if (auth.isLoading || !_formKey.currentState!.validate()) return;
    await auth.login(_emailController.text, _passwordController.text);
    if (!mounted) return;
    final user = auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(authFailureMessage(auth.failure, l10n))),
      );
      return;
    }
    context.go(user.isProfileComplete ? '/dashboard' : '/profile-setup');
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthNotifier>();
    final l10n = AppLocalizations.of(context)!;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: PatientColors.mint,
                        foregroundColor: PatientColors.forest,
                        child: Icon(Icons.favorite_outline),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text('RV Physio', style: textTheme.titleLarge),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: AutofillGroup(
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                l10n.welcomeBack,
                                style: textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.signInToContinue,
                                style: textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 24),
                              TextFormField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.email],
                                textInputAction: TextInputAction.next,
                                decoration: InputDecoration(
                                  labelText: l10n.email,
                                  prefixIcon: const Icon(Icons.email_outlined),
                                ),
                                validator: (value) {
                                  final email = value?.trim() ?? '';
                                  if (email.isEmpty) return l10n.enterYourEmail;
                                  if (!email.contains('@') ||
                                      !email.contains('.')) {
                                    return l10n.enterValidEmail;
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                autofillHints: const [AutofillHints.password],
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _signIn(auth, l10n),
                                validator: (value) => (value ?? '').isEmpty
                                    ? l10n.enterPassword
                                    : null,
                                decoration: InputDecoration(
                                  labelText: l10n.password,
                                  prefixIcon: const Icon(Icons.lock_outlined),
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword
                                        ? l10n.showPassword
                                        : l10n.hidePassword,
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                    onPressed: () => setState(
                                      () =>
                                          _obscurePassword = !_obscurePassword,
                                    ),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton(
                                  onPressed: () => _showForgotPassword(context),
                                  child: Text(l10n.forgotPassword),
                                ),
                              ),
                              const SizedBox(height: 8),
                              ElevatedButton(
                                onPressed: auth.isLoading
                                    ? null
                                    : () => _signIn(auth, l10n),
                                child: auth.isLoading
                                    ? const SizedBox.square(
                                        dimension: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(l10n.login),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => context.go('/signup'),
                    child: Text(
                      l10n.dontHaveAccount,
                      textAlign: TextAlign.center,
                    ),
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
