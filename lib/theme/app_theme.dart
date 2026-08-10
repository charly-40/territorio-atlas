import 'package:flutter/material.dart';

class AppTheme {
  static const Color primary = Color(0xFF2D6A4F);
  static const Color accent = Color(0xFFCA7A2A);
  static const Color background = Color(0xFFF5F7F1);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF17231B);
  static const Color border = Color(0xFFD9E0D3);

  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: background,
    colorScheme: const ColorScheme.light(
      primary: primary,
      secondary: accent,
      surface: surface,
      error: Color(0xFFB42318),
      outline: border,
      onPrimary: Colors.white,
      onSecondary: Colors.white,
      onSurface: ink,
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      elevation: 0,
      backgroundColor: Colors.transparent,
      foregroundColor: ink,
    ),
  );
}