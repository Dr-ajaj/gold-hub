import 'package:material_ui/material_ui.dart';

/// Dark, flat colours (no gradients or glow). PREVIEW: awaiting approval.
class HubColors {
  static const bg = Color(0xFF14110F);
  static const card = Color(0xFF1E1A17);
  static const line = Color(0xFF3A322C);
  static const text = Color(0xFFF2ECE4);
  static const label = Color(0xFFA8998C);
  static const primary = Color(0xFFC9A44A);
  static const onPrimary = Color(0xFF14110F);
  static const danger = Color(0xFFD06A55);
}

ThemeData hubTheme() {
  const font = 'IBM Plex Sans Arabic';
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
  OutlineInputBorder box(Color c) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c));
  return ThemeData(
    brightness: Brightness.dark,
    fontFamily: font,
    scaffoldBackgroundColor: HubColors.bg,
    colorScheme: const ColorScheme.dark(
      surface: HubColors.bg,
      primary: HubColors.primary,
      onPrimary: HubColors.onPrimary,
      error: HubColors.danger,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: HubColors.bg,
      foregroundColor: HubColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
    ),
    cardTheme: CardThemeData(
      color: HubColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: HubColors.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: HubColors.card,
      labelStyle: const TextStyle(color: HubColors.label),
      border: box(HubColors.line),
      enabledBorder: box(HubColors.line),
      focusedBorder: box(HubColors.primary),
      errorBorder: box(HubColors.danger),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: HubColors.primary,
        foregroundColor: HubColors.onPrimary,
        minimumSize: const Size.fromHeight(54),
        shape: pill,
        textStyle: const TextStyle(fontFamily: font, fontSize: 17, fontWeight: FontWeight.w700),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: HubColors.text,
        minimumSize: const Size.fromHeight(54),
        shape: pill,
        side: const BorderSide(color: HubColors.line),
        textStyle: const TextStyle(fontFamily: font, fontSize: 16, fontWeight: FontWeight.w500),
      ),
    ),
  );
}
