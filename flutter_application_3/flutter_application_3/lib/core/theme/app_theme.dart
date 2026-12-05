import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Typography: Plus Jakarta Sans for headings, Inter for UI text; IBM Plex Sans Arabic when the UI is Arabic (all SIL OFL).
class AppTheme {
  AppTheme._();

  static TextTheme _text(Color ink, Color muted, bool arabic) {
    final heading = arabic ? GoogleFonts.ibmPlexSansArabicTextTheme() : GoogleFonts.plusJakartaSansTextTheme();
    final body = arabic ? GoogleFonts.ibmPlexSansArabicTextTheme() : GoogleFonts.interTextTheme();
    TextStyle? h(TextStyle? s, double size, FontWeight w, [double ls = -0.2]) =>
        s?.copyWith(fontSize: size, fontWeight: w, letterSpacing: arabic ? 0 : ls, color: ink, height: arabic ? 1.35 : 1.2);
    return body.copyWith(
      displaySmall: h(heading.displaySmall, 34, FontWeight.w800, -0.8),
      headlineMedium: h(heading.headlineMedium, 26, FontWeight.w800, -0.6),
      headlineSmall: h(heading.headlineSmall, 21, FontWeight.w700, -0.4),
      titleLarge: h(heading.titleLarge, 18, FontWeight.w700),
      titleMedium: h(heading.titleMedium, 15, FontWeight.w700, -0.1),
      titleSmall: body.titleSmall?.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: ink),
      bodyLarge: body.bodyLarge?.copyWith(fontSize: 15, height: 1.5, color: ink),
      bodyMedium: body.bodyMedium?.copyWith(fontSize: 14, height: 1.45, color: ink),
      bodySmall: body.bodySmall?.copyWith(fontSize: 12.5, height: 1.4, color: muted),
      labelLarge: body.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
      labelMedium: body.labelMedium?.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: muted),
      labelSmall: body.labelSmall?.copyWith(fontSize: 11, fontWeight: FontWeight.w600, color: muted),
    );
  }

  static ThemeData light({bool arabic = false}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.blue,
      primary: AppColors.blue,
      onPrimary: Colors.white,
      secondary: AppColors.teal,
      onSecondary: AppColors.navy,
      tertiary: AppColors.navy,
      error: AppColors.danger,
      surface: Colors.white,
      onSurface: AppColors.ink,
      outline: AppColors.cloud,
      outlineVariant: const Color(0xFFEDF1F7),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: AppColors.mist,
      surfaceContainer: const Color(0xFFEEF2F8),
    );
    return _base(scheme, _text(AppColors.ink, AppColors.slate, arabic), AppColors.mist);
  }

  static ThemeData dark({bool arabic = false}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.blue,
      brightness: Brightness.dark,
      primary: AppColors.blueOnDark,
      onPrimary: Colors.white,
      secondary: AppColors.tealOnDark,
      onSecondary: AppColors.navy,
      tertiary: Colors.white,
      error: const Color(0xFFF87171),
      surface: AppColors.darkSurface,
      onSurface: const Color(0xFFE6ECF7),
      outline: AppColors.darkLine,
      outlineVariant: const Color(0xFF16294F),
      surfaceContainerLowest: AppColors.darkSurface,
      surfaceContainerLow: AppColors.darkBg,
      surfaceContainer: const Color(0xFF112857),
    );
    return _base(scheme, _text(const Color(0xFFE6ECF7), const Color(0xFF94A3C4), arabic), AppColors.darkBg);
  }

  static ThemeData _base(ColorScheme scheme, TextTheme text, Color background) {
    final radius = BorderRadius.circular(12);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: text,
      scaffoldBackgroundColor: background,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: scheme.outline)),
      ),
      dividerTheme: DividerThemeData(color: scheme.outline, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: scheme.outline)),
        enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: scheme.outline)),
        focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: scheme.primary, width: 2)),
        errorBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: scheme.error)),
        labelStyle: text.bodyMedium?.copyWith(color: text.bodySmall?.color),
        hintStyle: text.bodyMedium?.copyWith(color: text.bodySmall?.color),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(borderRadius: radius),
          side: BorderSide(color: scheme.outline),
          foregroundColor: scheme.onSurface,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: text.labelLarge)),
      chipTheme: ChipThemeData(
        side: BorderSide(color: scheme.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: text.labelMedium?.copyWith(color: scheme.onSurface),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.navy,
        contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(8)),
        textStyle: text.bodySmall?.copyWith(color: Colors.white),
      ),
      focusColor: scheme.primary.withValues(alpha: 0.12),
    );
  }
}
