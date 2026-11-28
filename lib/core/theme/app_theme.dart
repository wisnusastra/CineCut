import 'package:flutter/material.dart';

class AppTheme {
  static const Color backgroundBlack = Color(0xFF08080A);
  static const Color surfaceDark = Color(0xFF111115);
  static const Color cardDark = Color(0xFF17171D);
  static const Color hairline = Color(0xFF282832);
  static const Color cinemaAmber = Color(0xFFE5A93B);
  static const Color cinemaCyan = Color(0xFF39B8BE);
  static const Color cinemaGreen = Color(0xFF45C486);
  static const Color cinemaRed = Color(0xFFE5534B);
  static const Color textPrimary = Color(0xFFF4F3EF);
  static const Color textSecondary = Color(0xFF9E9DA6);
  static const Color textMuted = Color(0xFF6B6A74);

  static TextStyle monoStyle({
    Color color = textPrimary,
    double fontSize = 11.5,
    FontWeight fontWeight = FontWeight.w600,
    double letterSpacing = 0.4,
  }) {
    return TextStyle(
      fontFamily: 'Menlo',
      fontFamilyFallback: const ['Courier', 'monospace'],
      color: color,
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static ThemeData darkTheme() {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: backgroundBlack,
      colorScheme: const ColorScheme.dark(
        primary: cinemaAmber,
        secondary: cinemaCyan,
        surface: surfaceDark,
        error: cinemaRed,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: backgroundBlack,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: hairline, width: 0.9),
        ),
      ),
      dividerColor: hairline,
      sliderTheme: SliderThemeData(
        activeTrackColor: cinemaAmber,
        inactiveTrackColor: hairline,
        thumbColor: cinemaAmber,
        overlayColor: cinemaAmber.withValues(alpha: 0.18),
        trackHeight: 2.5,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: cardDark,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
