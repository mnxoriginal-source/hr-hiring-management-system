// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'نظام إدارة التوظيف';

  @override
  String get signInTitle => 'تسجيل الدخول';

  @override
  String get signInSubtitle =>
      'استخدم البريد الإلكتروني وكلمة المرور الخاصة بحسابك.';

  @override
  String get email => 'البريد الإلكتروني';

  @override
  String get password => 'كلمة المرور';

  @override
  String get fullName => 'الاسم الكامل';

  @override
  String get phoneOptional => 'الهاتف (اختياري)';

  @override
  String get signInButton => 'تسجيل الدخول';

  @override
  String get createAccountButton => 'إنشاء حساب';

  @override
  String get forgotPassword => 'نسيت كلمة المرور؟';

  @override
  String get noAccount => 'جديد هنا؟ أنشئ حساب مرشح';

  @override
  String get haveAccount => 'لديك حساب بالفعل؟ سجّل الدخول';

  @override
  String get registerTitle => 'أنشئ حساب المرشح';

  @override
  String get registerSubtitle =>
      'قدّم على الوظائف وارفع سيرتك الذاتية وتابع كل طلباتك في مكان واحد.';

  @override
  String get staffNote =>
      'حسابات الموارد البشرية والمسؤولين ينشئها مسؤول النظام.';

  @override
  String get browseJobs => 'تصفح الوظائف المتاحة';

  @override
  String get passwordRules =>
      '8 أحرف على الأقل تتضمن حرفًا كبيرًا وحرفًا صغيرًا ورقمًا.';

  @override
  String get requiredField => 'مطلوب';

  @override
  String get invalidEmail => 'أدخل بريدًا إلكترونيًا صحيحًا';

  @override
  String get passwordsDontMatch => 'كلمتا المرور غير متطابقتين';

  @override
  String get confirmPassword => 'تأكيد كلمة المرور';

  @override
  String get brandLine =>
      'كل عملية توظيف، من الطلب حتى أول يوم عمل، في مسار واحد مترابط.';
}
