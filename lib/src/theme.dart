import 'package:material_ui/material_ui.dart';

/// Hub colours (approved 2026-12-06): flat, no gradients or glow.
class HubColors {
  static const bg = Color(0xFF0D1B2A);
  static const card = Color(0xFF1B263B);
  static const line = Color(0xFF415A77);
  static const sage = Color(0xFF778D7A);
  static const sand = Color(0xFFD4C4A8);
  static const text = Color(0xFFF4F1DE);
  static const label = Color(0xFFB9C2CF);
  static const onSand = Color(0xFF0D1B2A);
  static const danger = Color(0xFFE08A7A);
}

ThemeData hubTheme() {
  const font = 'IBM Plex Sans Arabic';
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
  return ThemeData(
    brightness: Brightness.dark,
    fontFamily: font,
    scaffoldBackgroundColor: HubColors.bg,
    colorScheme: const ColorScheme.dark(
      surface: HubColors.bg,
      primary: HubColors.sand,
      onPrimary: HubColors.onSand,
      secondary: HubColors.sage,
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      side: const BorderSide(color: HubColors.line, width: 1.6),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? HubColors.sage : null),
      checkColor: const WidgetStatePropertyAll(HubColors.text),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: HubColors.sand,
        foregroundColor: HubColors.onSand,
        minimumSize: const Size.fromHeight(58),
        shape: pill,
        textStyle: const TextStyle(fontFamily: font, fontSize: 17, fontWeight: FontWeight.w700),
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: HubColors.sand,
        textStyle: const TextStyle(fontFamily: font, fontSize: 14, fontWeight: FontWeight.w500),
      ),
    ),
  );
}
