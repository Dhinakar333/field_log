import 'package:flutter/material.dart';

ThemeData fieldTheme(Brightness brightness) {
  const green = Color(0xff235b45);
  final light = brightness == Brightness.light;
  final colors = ColorScheme.fromSeed(
    seedColor: green,
    brightness: brightness,
    primary: light ? green : null,
    surface: light ? const Color(0xfff6f8f5) : null,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      scrolledUnderElevation: 0,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: colors.primary,
      foregroundColor: colors.onPrimary,
      elevation: 2,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
    cardTheme: CardThemeData(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
  );
}
