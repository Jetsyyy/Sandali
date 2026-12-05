import 'package:material_ui/material_ui.dart';

/// Space-inspired palette: deep navy, purple, warm amber accents.
class SandaliColors {
  static const navy = Color(0xFF0E1233);
  static const navy2 = Color(0xFF181D4A);
  static const indigo = Color(0xFF2A2F6E);
  static const purple = Color(0xFF6C4CF1);
  static const lavender = Color(0xFFA99BFF);
  static const amber = Color(0xFFFFB547);
  static const coral = Color(0xFFFF7A6B);
  static const mint = Color(0xFF6FDDB0);
  static const sky = Color(0xFF7CC4FF);
  static const cream = Color(0xFFFFF6E8);
  static const lightBg = Color(0xFFEDEBFF);
  static const lightBg2 = Color(0xFFDCE6FF);
}

const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: SandaliColors.purple,
    brightness: b,
    primary: dark ? SandaliColors.lavender : SandaliColors.purple,
    secondary: SandaliColors.amber,
    tertiary: SandaliColors.mint,
    surface: dark ? SandaliColors.navy2 : const Color(0xFFF7F6FF),
  );
  final base = ThemeData(colorScheme: scheme, brightness: b, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: base.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w900, color: scheme.onSurface, letterSpacing: 0.2),
    ),
    textTheme: base.textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      elevation: 0,
      height: 72,
      indicatorColor: SandaliColors.amber.withValues(alpha: dark ? 0.85 : 0.9),
      labelTextStyle: WidgetStatePropertyAll(
          TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: scheme.onSurface)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: SandaliColors.amber.withValues(alpha: 0.9),
      selectedLabelTextStyle: TextStyle(fontWeight: FontWeight.w800, color: scheme.onSurface),
      unselectedLabelTextStyle: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? Colors.white.withValues(alpha: 0.06) : Colors.white.withValues(alpha: 0.8),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? SandaliColors.navy2 : const Color(0xFFF7F6FF),
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? SandaliColors.navy2 : const Color(0xFFF7F6FF),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? SandaliColors.lavender : SandaliColors.navy2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
