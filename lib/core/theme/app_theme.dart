import 'package:flutter/material.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/data/local/reader_preferences.dart';

/// Premium Obsidian, Champagne Gold & Emerald Aurora palette used across the
/// entire dark glassmorphic UI.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.canvas,
    required this.cardSurface,
    required this.cardHoverSurface,
    required this.cardBorder,
    required this.spineStart,
    required this.spineEnd,
    required this.goldAccent,
    required this.emeraldAccent,
    required this.successBg,
    required this.successFg,
    required this.draftBg,
    required this.draftFg,
    required this.mutedInk,
  });

  final Color canvas;
  final Color cardSurface;
  final Color cardHoverSurface;
  final Color cardBorder;
  final Color spineStart;
  final Color spineEnd;
  final Color goldAccent;
  final Color emeraldAccent;
  final Color successBg;
  final Color successFg;
  final Color draftBg;
  final Color draftFg;
  final Color mutedInk;

  static const AppPalette dark = AppPalette(
    canvas: Color(0xFF070A0F),
    cardSurface: Color(0xFF10161D),
    cardHoverSurface: Color(0xFF161E27),
    cardBorder: Color(0x24FFFFFF),
    spineStart: Color(0xFF1D6B57),
    spineEnd: Color(0xFF0D2E26),
    goldAccent: Color(0xFFE7C278),
    emeraldAccent: Color(0xFF34D399),
    successBg: Color(0x2634D399),
    successFg: Color(0xFF6EE7B7),
    draftBg: Color(0x26E7C278),
    draftFg: Color(0xFFF3D596),
    mutedInk: Color(0xFF9BA8B7),
  );

  static AppPalette of(BuildContext context) {
    return Theme.of(context).extension<AppPalette>() ?? dark;
  }

  @override
  AppPalette copyWith({
    Color? canvas,
    Color? cardSurface,
    Color? cardHoverSurface,
    Color? cardBorder,
    Color? spineStart,
    Color? spineEnd,
    Color? goldAccent,
    Color? emeraldAccent,
    Color? successBg,
    Color? successFg,
    Color? draftBg,
    Color? draftFg,
    Color? mutedInk,
  }) {
    return AppPalette(
      canvas: canvas ?? this.canvas,
      cardSurface: cardSurface ?? this.cardSurface,
      cardHoverSurface: cardHoverSurface ?? this.cardHoverSurface,
      cardBorder: cardBorder ?? this.cardBorder,
      spineStart: spineStart ?? this.spineStart,
      spineEnd: spineEnd ?? this.spineEnd,
      goldAccent: goldAccent ?? this.goldAccent,
      emeraldAccent: emeraldAccent ?? this.emeraldAccent,
      successBg: successBg ?? this.successBg,
      successFg: successFg ?? this.successFg,
      draftBg: draftBg ?? this.draftBg,
      draftFg: draftFg ?? this.draftFg,
      mutedInk: mutedInk ?? this.mutedInk,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      cardHoverSurface:
          Color.lerp(cardHoverSurface, other.cardHoverSurface, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      spineStart: Color.lerp(spineStart, other.spineStart, t)!,
      spineEnd: Color.lerp(spineEnd, other.spineEnd, t)!,
      goldAccent: Color.lerp(goldAccent, other.goldAccent, t)!,
      emeraldAccent: Color.lerp(emeraldAccent, other.emeraldAccent, t)!,
      successBg: Color.lerp(successBg, other.successBg, t)!,
      successFg: Color.lerp(successFg, other.successFg, t)!,
      draftBg: Color.lerp(draftBg, other.draftBg, t)!,
      draftFg: Color.lerp(draftFg, other.draftFg, t)!,
      mutedInk: Color.lerp(mutedInk, other.mutedInk, t)!,
    );
  }
}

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
          background: Color(0xFFF5EEDB),
          surface: Color(0xFFFCF8EE),
          cardBorder: Color(0xFFE3D5B7),
          urduInk: Color(0xFF23190F),
          hindiInk: Color(0xFF33271B),
          mutedInk: Color(0xFF7B6B56),
          accent: Color(0xFF7E511D),
          hintUnderline: Color(0xFFB38B59),
          brightness: Brightness.light,
        );
      case ReaderThemeMode.light:
        return const ReaderColorPalette(
          background: Color(0xFFF8FAFC),
          surface: Color(0xFFFFFFFF),
          cardBorder: Color(0xFFE2E8F0),
          urduInk: Color(0xFF0F172A),
          hindiInk: Color(0xFF1E293B),
          mutedInk: Color(0xFF64748B),
          accent: Color(0xFF18604C),
          hintUnderline: Color(0xFF5D8F82),
          brightness: Brightness.light,
        );
      case ReaderThemeMode.dark:
        return const ReaderColorPalette(
          background: Color(0xFF070A0F),
          surface: Color(0xFF10161D),
          cardBorder: Color(0xFF232E3A),
          urduInk: Color(0xFFF6F1E6),
          hindiInk: Color(0xFFE0DBD0),
          mutedInk: Color(0xFF9BA8B7),
          accent: Color(0xFFE7C278),
          hintUnderline: Color(0xFF34D399),
          brightness: Brightness.dark,
        );
    }
  }
}

class AppTheme {
  const AppTheme._();

  static ThemeData forReader(ReaderColorPalette palette) {
    final isDark = palette.brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: palette.brightness,
      primary: palette.accent,
      onPrimary: isDark ? const Color(0xFF1B1304) : Colors.white,
      secondary: palette.accent,
      surface: palette.surface,
      onSurface: palette.urduInk,
      onSurfaceVariant: palette.mutedInk,
      outline: palette.cardBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: palette.brightness,
      colorScheme: scheme,
      fontFamily: AppConstants.uiFontFamily,
      fontFamilyFallback: const [AppConstants.hindiFontFamily],
      scaffoldBackgroundColor: palette.background,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: palette.surface,
        foregroundColor: palette.urduInk,
        surfaceTintColor: Colors.transparent,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.urduInk,
          side: BorderSide(color: palette.cardBorder, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: isDark ? const Color(0xFF1B1304) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.accent,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return palette.accent.withValues(alpha: isDark ? 0.24 : 0.16);
            }
            return palette.background;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return palette.accent;
            }
            return palette.urduInk;
          }),
          side: WidgetStatePropertyAll(
            BorderSide(color: palette.cardBorder, width: 1.1),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark ? const Color(0xFF1B1304) : Colors.white;
          }
          return palette.mutedInk;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.accent;
          }
          return palette.cardBorder.withValues(alpha: 0.6);
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.background,
        labelStyle: TextStyle(color: palette.mutedInk),
        hintStyle: TextStyle(color: palette.mutedInk),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.accent, width: 1.4),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.cardBorder),
        ),
      ),
    );
  }

  static ThemeData dark() {
    const palette = AppPalette.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.goldAccent,
      brightness: Brightness.dark,
      primary: palette.goldAccent,
      onPrimary: const Color(0xFF1E1505),
      primaryContainer: const Color(0x2AE7C278),
      onPrimaryContainer: const Color(0xFFF8DF9F),
      secondary: palette.emeraldAccent,
      onSecondary: const Color(0xFF04241B),
      secondaryContainer: const Color(0x2634D399),
      onSecondaryContainer: const Color(0xFF6EE7B7),
      surface: palette.cardSurface,
      onSurface: const Color(0xFFF5F1E8),
      surfaceContainerHighest: const Color(0x16FFFFFF),
      onSurfaceVariant: palette.mutedInk,
      outline: const Color(0x26FFFFFF),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      extensions: const [palette],
      fontFamily: AppConstants.uiFontFamily,
      fontFamilyFallback: const [AppConstants.hindiFontFamily],
      scaffoldBackgroundColor: palette.canvas,
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Color(0xCC090D13),
        foregroundColor: Color(0xFFF5F1E8),
        surfaceTintColor: Colors.transparent,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: const Color(0xE6090D13),
        indicatorColor: const Color(0x2BE7C278),
        selectedIconTheme: IconThemeData(color: palette.goldAccent),
        unselectedIconTheme: IconThemeData(color: palette.mutedInk),
        selectedLabelTextStyle: TextStyle(
          color: palette.goldAccent,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: palette.mutedInk,
          fontWeight: FontWeight.w500,
          fontSize: 12,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xF0090D13),
        indicatorColor: const Color(0x2BE7C278),
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: palette.goldAccent);
          }
          return IconThemeData(color: palette.mutedInk);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              color: palette.goldAccent,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            );
          }
          return TextStyle(
            color: palette.mutedInk,
            fontWeight: FontWeight.w500,
            fontSize: 12,
          );
        }),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: const Color(0x12FFFFFF),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0x22FFFFFF)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xFF101721),
        surfaceTintColor: Colors.transparent,
        elevation: 24,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0x33FFFFFF)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: const Color(0xFF101822),
        surfaceTintColor: Colors.transparent,
        elevation: 20,
        shadowColor: Colors.black.withValues(alpha: 0.72),
        position: PopupMenuPosition.under,
        menuPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: palette.goldAccent.withValues(alpha: 0.30),
          ),
        ),
        textStyle: const TextStyle(
          color: Color(0xFFF5F1E8),
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.goldAccent,
          foregroundColor: const Color(0xFF1A1204),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFF5F1E8),
          side: const BorderSide(color: Color(0x2EFFFFFF)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF161F2B),
        labelStyle: TextStyle(color: palette.mutedInk),
        hintStyle: TextStyle(color: palette.mutedInk),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0x2EFFFFFF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0x2EFFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.goldAccent, width: 1.5),
        ),
      ),
      dividerTheme: const DividerThemeData(color: Color(0x1FFFFFFF)),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF16202A),
        contentTextStyle: const TextStyle(color: Color(0xFFF5F1E8)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0x24FFFFFF)),
        ),
      ),
    );
  }
}
