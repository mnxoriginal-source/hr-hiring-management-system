// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'HR Hiring Management System';

  @override
  String get signInTitle => 'Sign in';

  @override
  String get signInSubtitle => 'Use the email and password for your account.';

  @override
  String get email => 'Email';

  @override
  String get password => 'Password';

  @override
  String get fullName => 'Full name';

  @override
  String get phoneOptional => 'Phone (optional)';

  @override
  String get signInButton => 'Sign in';

  @override
  String get createAccountButton => 'Create account';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get noAccount => 'New here? Create a candidate account';

  @override
  String get haveAccount => 'Already have an account? Sign in';

  @override
  String get registerTitle => 'Create your candidate account';

  @override
  String get registerSubtitle =>
      'Apply to vacancies, upload your CV and follow every application in one place.';

  @override
  String get staffNote =>
      'HR and admin accounts are created by your administrator.';

  @override
  String get browseJobs => 'Browse open vacancies';

  @override
  String get passwordRules =>
      'At least 8 characters with an uppercase letter, a lowercase letter and a number.';

  @override
  String get requiredField => 'Required';

  @override
  String get invalidEmail => 'Enter a valid email address';

  @override
  String get passwordsDontMatch => 'Passwords do not match';

  @override
  String get confirmPassword => 'Confirm password';

  @override
  String get brandLine =>
      'Every hire, from request to first day, in one connected workflow.';
}
