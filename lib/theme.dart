import 'package:flutter/material.dart';

class BloomColors {
  BloomColors._();

  static const rose = Color(0xFFE84A76);
  static const roseDeep = Color(0xFFC72F5E);
  static const roseSoft = Color(0xFFFCE3EB);
  static const blush = Color(0xFFFFF6F8);
  static const teal = Color(0xFF2BB3C0);
  static const tealDeep = Color(0xFF12808C);
  static const tealSoft = Color(0xFFDDF3F5);
  static const plum = Color(0xFF34213F);
  static const muted = Color(0xFF8C7B92);
  static const line = Color(0xFFF0E2E8);
  static const lavender = Color(0xFF8E7CF0);
  static const amber = Color(0xFFF2A23A);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: BloomColors.rose,
    primary: BloomColors.rose,
    onSurface: BloomColors.plum,
    surface: Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: BloomColors.blush,
    appBarTheme: const AppBarThemeData(
      backgroundColor: BloomColors.blush,
      foregroundColor: BloomColors.plum,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: BloomColors.plum,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BloomColors.rose,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 52),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BloomColors.rose,
        minimumSize: const Size(64, 48),
        shape: const StadiumBorder(),
        side: const BorderSide(color: BloomColors.rose, width: 1.4),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: BloomColors.roseDeep,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: BloomColors.roseSoft,
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? BloomColors.roseDeep
              : BloomColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? BloomColors.roseDeep
              : BloomColors.muted,
        ),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dividerTheme: const DividerThemeData(color: BloomColors.line, space: 1),
  );
}
