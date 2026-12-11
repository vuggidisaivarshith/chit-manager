import 'package:flutter/material.dart';

/// Official Design System Color Tokens
class AppColors {
  // Pure Black AMOLED Dark Mode (Default)
  static const Color darkBackground = Color(0xFF000000);
  static const Color darkCard = Color(0xFF0D0D0D);
  static const Color darkElevated = Color(0xFF161616);
  static const Color darkBorder = Color(0xFF262626);
  static const Color darkPrimary = Color(0xFF22C55E); // Vibrant Emerald
  static const Color darkCta = Color(0xFFF59E0B); // Bright Amber
  static const Color darkTextPrimary = Color(0xFFFFFFFF);
  static const Color darkTextSecondary = Color(0xFFA1A1AA); // Cool Silver

  // High-Contrast Light Mode
  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightElevated = Color(0xFFF1F5F9);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightPrimary = Color(0xFF166534); // Deep Forest Green
  static const Color lightCta = Color(0xFFD97706); // Warm Saffron
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF475569);

  // Semantic Status Colors
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
}

/// Consistent Spacing & Radius Tokens
class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;

  static const double cardRadius = 14.0;
  static const double buttonRadius = 12.0;
  static const double buttonHeight = 52.0;
}
