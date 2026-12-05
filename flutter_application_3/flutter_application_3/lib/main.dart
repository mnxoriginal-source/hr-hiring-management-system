import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'core/config/server_settings.dart';
import 'core/router/app_router.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/app_theme.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting(); // month and day names for English and Arabic
  await ServerSettings.load(); // the server link saved in the phone app
  runApp(const ProviderScope(child: HrHiringApp()));
}

class HrHiringApp extends ConsumerWidget {
  const HrHiringApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final settings = ref.watch(appSettingsProvider);
    Intl.defaultLocale = settings.isArabic ? 'ar' : 'en';
    return MaterialApp.router(
      onGenerateTitle: (c) => AppLocalizations.of(c).appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(arabic: settings.isArabic),
      darkTheme: AppTheme.dark(arabic: settings.isArabic),
      themeMode: settings.themeMode,
      locale: settings.locale,
      routerConfig: router,
      // Rebuild every screen when the language changes, so text that is not tied to Localizations updates too.
      builder: (context, child) => KeyedSubtree(key: ValueKey(settings.languageCode), child: child ?? const SizedBox()),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
