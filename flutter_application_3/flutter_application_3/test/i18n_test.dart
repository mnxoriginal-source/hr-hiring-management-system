import 'package:flutter_application_3/core/i18n/tr.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => I18n.languageCode = 'en');

  test('English returns the text with placeholders filled', () {
    I18n.languageCode = 'en';
    expect(tr('Hello, {0}', ['Mona']), 'Hello, Mona');
  });

  test('Arabic uses the dictionary and keeps placeholders', () {
    I18n.languageCode = 'ar';
    expect(tr('Sign out'), 'تسجيل الخروج');
    expect(tr('Hello, {0}', ['Mona']), 'أهلًا، Mona');
  });

  test('Arabic falls back to English for an unknown string', () {
    I18n.languageCode = 'ar';
    expect(tr('Some brand-new label'), 'Some brand-new label');
  });
}
