import 'package:flutter/material.dart';

/// Brand palette of the approved "Connection H" identity.
class AppColors {
  AppColors._();

  // Brand
  static const navy = Color(0xFF0A1F44);
  static const navyLight = Color(0xFF12306B);
  static const blue = Color(0xFF1E6BFF);
  static const teal = Color(0xFF14C8A8);

  // On dark surfaces
  static const blueOnDark = Color(0xFF4D8DFF);
  static const tealOnDark = Color(0xFF2DD4BF);

  // Neutrals
  static const ink = Color(0xFF0F172A);
  static const slate = Color(0xFF64748B);
  static const cloud = Color(0xFFE2E8F0);
  static const mist = Color(0xFFF4F7FB);
  static const white = Color(0xFFFFFFFF);

  // Status
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFDC2626);
  static const info = Color(0xFF7C3AED);

  /// Dark theme surfaces derived from navy.
  static const darkBg = Color(0xFF07152F);
  static const darkSurface = Color(0xFF0D2148);
  static const darkLine = Color(0xFF1C3566);
}
