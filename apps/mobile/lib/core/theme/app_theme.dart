import 'package:flutter/material.dart';

class AppTheme {
  static const brand = Color(0xFF087F5B);
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);
  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: brightness);
    return ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness,
      scaffoldBackgroundColor: brightness == Brightness.light ? const Color(0xFFF5F8F6) : const Color(0xFF101916),
      fontFamily: 'Roboto', cardTheme: const CardThemeData(elevation: 0, margin: EdgeInsets.zero),
      inputDecorationTheme: InputDecorationTheme(filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
    );
  }
}
