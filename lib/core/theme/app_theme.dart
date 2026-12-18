import 'package:flutter/material.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/data/local/reader_preferences.dart';

class ReaderColorPalette {
  const ReaderColorPalette({
    required this.background,
    required this.surface,
    required this.cardBorder,
    required this.urduInk,
    required this.hindiInk,
    required this.mutedInk,
    required this.accent,
    required this.hintUnderline,
    required this.brightness,
  });

  final Color background;
  final Color surface;
  final Color cardBorder;
  final Color urduInk;
  final Color hindiInk;
  final Color mutedInk;
  final Color accent;
  final Color hintUnderline;
  final Brightness brightness;

  static ReaderColorPalette forMode(ReaderThemeMode mode) {
    switch (mode) {
      case ReaderThemeMode.sepia:
        return const ReaderColorPalette(
          background: Color(0xFFF6EFE0),
          surface: Color(0xFFFBF6EA),
          cardBorder: Color(0xFFE4D8BE),
          urduInk: Color(0xFF23190F),
          hindiInk: Color(0xFF33271B),
          mutedInk: Color(0xFF7B6B56),
          accent: Color(0xFF7C4D1E),
          hintUnderline: Color(0xFFB38B59),
          brightness: Brightness.light,
        );
      case ReaderThemeMode.light:
        return const ReaderColorPalette(
          background: Color(0xFFFAF9F6),
          surface: Color(0xFFFFFFFF),
          cardBorder: Color(0xFFE3E4E8),
          urduInk: Color(0xFF14171A),
          hindiInk: Color(0xFF24292F),
          mutedInk: Color(0xFF656D76),
          accent: Color(0xFF1F5B4C),
          hintUnderline: Color(0xFF5D8F82),
          brightness: Brightness.light,
        );
      case ReaderThemeMode.dark:
        return const ReaderColorPalette(
          background: Color(0xFF131517),
          surface: Color(0xFF1C1F22),
          cardBorder: Color(0xFF2C3137),
          urduInk: Color(0xFFF2EDE2),
          hindiInk: Color(0xFFDCD6CA),
          mutedInk: Color(0xFF9AA0A6),
          accent: Color(0xFFD2A66D),
          hintUnderline: Color(0xFF8C7352),
          brightness: Brightness.dark,
        );
    }
  }
}

class AppTheme {
  const AppTheme._();

  static ThemeData light() {
    const seed = Color(0xFF1F5B4C);
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
      surface: const Color(0xFFFBF9F4),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: AppConstants.uiFontFamily,
      fontFamilyFallback: const [AppConstants.hindiFontFamily],
      scaffoldBackgroundColor: const Color(0xFFF7F4EC),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: Color(0xFFF7F4EC),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE6E0D2)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFDAD3C3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFDAD3C3)),
        ),
      ),
    );
  }
}
