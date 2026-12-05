import 'ar_strings.dart';

/// Current UI language ('en' or 'ar'). Set by AppSettingsController; the whole UI is rebuilt when it changes.
class I18n {
  I18n._();
  static String languageCode = 'en';
  static bool get isArabic => languageCode == 'ar';
}

/// Translates an English UI string. The English text is the key; missing translations fall back to English.
/// Placeholders {0}, {1}, … are replaced by [args] in order.
String tr(String en, [List<Object?> args = const []]) {
  var s = I18n.isArabic ? (arStrings[en] ?? en) : en;
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  return s;
}
