import '../../l10n/app_localizations.dart';
import 'auth_notifier.dart';

/// A message a patient can act on, for the kind of failure that occurred.
String authFailureMessage(AuthFailure failure, AppLocalizations l10n) {
  switch (failure) {
    case AuthFailure.invalidCredentials:
      return l10n.invalidCredentials;
    case AuthFailure.emailNotConfirmed:
      return l10n.emailNotConfirmed;
    case AuthFailure.weakPassword:
      return l10n.weakPassword;
    case AuthFailure.rateLimited:
      return l10n.tooManyAttempts;
    case AuthFailure.emailAlreadyRegistered:
      return l10n.emailAlreadyRegistered;
    case AuthFailure.samePassword:
      return l10n.samePassword;
    case AuthFailure.network:
      return l10n.networkUnavailable;
    case AuthFailure.none:
    case AuthFailure.unknown:
      return l10n.somethingWentWrong;
  }
}

/// The sign-up rule for a new password, or null when [value] meets it. Shared
/// by sign-up and the password reset, so a reset cannot set a password that
/// sign-up would have refused.
String? validateNewPassword(String? value, AppLocalizations l10n) {
  final password = value ?? '';
  if (password.isEmpty) return l10n.enterPassword;
  if (password.length < 8) return l10n.passwordMinEight;
  if (!RegExp(r'[!@#$%^&*(),.?":{}|<>_\-+=\[\]\\;/`~]').hasMatch(password)) {
    return l10n.passwordNeedsSpecial;
  }
  return null;
}

/// Null when [value] looks like an email address, otherwise the message.
String? validateEmailAddress(String? value, AppLocalizations l10n) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return l10n.enterYourEmail;
  if (!email.contains('@') || !email.contains('.')) return l10n.enterValidEmail;
  return null;
}
