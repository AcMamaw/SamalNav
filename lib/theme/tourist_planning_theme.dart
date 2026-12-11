import 'package:flutter/material.dart';

import 'palette.dart';

/// Shared, presentation-only theme for the tourist planning and itinerary flow.
abstract final class TouristPlanningTheme {
  static final ThemeData light = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppPalette.blue,
      primary: AppPalette.blue,
      surface: AppPalette.white,
      onSurface: AppPalette.deepNavy,
      onSurfaceVariant: AppPalette.inkSoft,
    ),
    scaffoldBackgroundColor: const Color(0xFFF5F8FD),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppPalette.white,
      foregroundColor: AppPalette.deepNavy,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: AppPalette.deepNavy,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppPalette.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: AppPalette.iceBlue),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: AppPalette.iceBlue),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: AppPalette.blue, width: 1.5),
      ),
    ),
    cardTheme: CardThemeData(
      color: AppPalette.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppPalette.iceBlue),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppPalette.blue,
        foregroundColor: AppPalette.white,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}
