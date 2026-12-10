import 'package:material_ui/material_ui.dart';

/// Hub colours (approved 2026-12-06): flat, no gradients or glow.
/// Light palette in the style of the approved reference: outlined pills,
/// one soft panel, slate-blue filled button. Approved 2026-12-09: cream page, beige panel.
/// «وضع ليلي» (2026-12-10): same approved palette, dark side (#0D1B2A page,
/// #1B263B panels), still flat. [apply] switches; the app rebuilds.
class HubColors {
  static bool dark = false;
  static Color bg = Color(0xFFF4F1DE);
  static Color card = Color(0xFFE6DDCB);
  static Color line = Color(0xFF415A77);
  static Color outline = Color(0xFF8A97A8);
  static Color sage = Color(0xFF778D7A);
  static Color sand = Color(0xFF415A77); // filled button
  static Color text = Color(0xFF0D1B2A);
  static Color label = Color(0xFF5B6B80);
  static Color onSand = Color(0xFFF4F1DE);
  static Color danger = Color(0xFFA23B2A);

  static void apply(bool isDark) {
    dark = isDark;
    bg = Color(isDark ? 0xFF0D1B2A : 0xFFF4F1DE);
    card = Color(isDark ? 0xFF1B263B : 0xFFE6DDCB);
    line = Color(isDark ? 0xFFD4C4A8 : 0xFF415A77);
    outline = Color(isDark ? 0xFF415A77 : 0xFF8A97A8);
    sage = Color(0xFF778D7A);
    sand = Color(isDark ? 0xFFD4C4A8 : 0xFF415A77);
    text = Color(isDark ? 0xFFF4F1DE : 0xFF0D1B2A);
    label = Color(isDark ? 0xFFA9B4C2 : 0xFF5B6B80);
    onSand = Color(isDark ? 0xFF0D1B2A : 0xFFF4F1DE);
    danger = Color(isDark ? 0xFFE07A5F : 0xFFA23B2A);
  }
}

ThemeData hubTheme() {
  const font = 'IBM Plex Sans Arabic';
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
  return ThemeData(
    brightness: HubColors.dark ? Brightness.dark : Brightness.light,
    fontFamily: font,
    scaffoldBackgroundColor: HubColors.bg,
    colorScheme: (HubColors.dark ? ColorScheme.dark : ColorScheme.light)(
      surface: HubColors.bg,
      primary: HubColors.sand,
      onPrimary: HubColors.onSand,
      secondary: HubColors.sage,
      error: HubColors.danger,
    ),
    appBarTheme: AppBarTheme(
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
      side: BorderSide(color: HubColors.line, width: 1.6),
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? HubColors.sage : null,
      ),
      checkColor: WidgetStatePropertyAll(HubColors.bg),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: HubColors.sand,
        foregroundColor: HubColors.onSand,
        minimumSize: Size.fromHeight(58),
        shape: pill,
        textStyle: TextStyle(
          fontFamily: font,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: HubColors.sand,
        textStyle: TextStyle(
          fontFamily: font,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );
}
