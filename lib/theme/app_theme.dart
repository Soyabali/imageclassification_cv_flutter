import 'package:flutter/material.dart';

/// Central place for the app's colors, gradients and Material 3 theme so the
/// splash, home and result screens stay visually consistent.
class AppTheme {
  AppTheme._();

  // Weather-inspired palette.
  static const Color primary = Color(0xFF3A7BD5);
  static const Color secondary = Color(0xFF00D2FF);
  static const Color skyTop = Color(0xFF2E5C9E);
  static const Color skyBottom = Color(0xFF6DD5FA);

  /// Soft sky gradient used on the splash screen background.
  static const LinearGradient skyGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [skyTop, primary, skyBottom],
  );

  /// Lighter gradient used behind the home screen content.
  static const LinearGradient backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFEAF3FB), Color(0xFFF7FAFD)],
  );

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Color(0xFF1B2A41),
      ),
      cardTheme: CardThemeData(
        elevation: 6,
        shadowColor: primary.withValues(alpha: 0.18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        clipBehavior: Clip.antiAlias,
        color: Colors.white,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 2,
        ),
      ),
    );
  }
}
