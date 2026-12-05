import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/tr.dart';
import '../settings/app_settings.dart';

/// Language (English / العربية) and light / dark switches, shown in every top bar and on the sign-in pages.
class AppearanceButtons extends ConsumerWidget {
  const AppearanceButtons({super.key, this.color});

  /// Icon/text colour when shown on a dark or brand background.
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final controller = ref.read(appSettingsProvider.notifier);
    final dark = settings.themeMode == ThemeMode.dark;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      TextButton(
        style: TextButton.styleFrom(foregroundColor: color, minimumSize: const Size(44, 40), padding: const EdgeInsets.symmetric(horizontal: 10)),
        onPressed: controller.toggleLanguage,
        // Each language is named in its own script so people can find it whatever the current language is.
        child: Text(settings.isArabic ? 'English' : 'العربية',
            semanticsLabel: settings.isArabic ? 'Switch to English' : 'التبديل إلى العربية', style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      IconButton(
        color: color,
        tooltip: dark ? tr('Switch to light mode') : tr('Switch to dark mode'),
        onPressed: controller.toggleTheme,
        icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
      ),
    ]);
  }
}
