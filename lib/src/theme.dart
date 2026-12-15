import 'package:material_ui/material_ui.dart';

/// Hub colours (approved 2026-12-06): flat, no gradients or glow.
/// «اللوحة الجديدة» (2026-12-15): palette of the approved preview of the new
/// panel. Dark is the default; light is the same palette's cream side.
/// [apply] switches; the app rebuilds.
class HubColors {
  static bool dark = true;
  static Color bg = Color(0xFF0D1B2A);
  static Color card = Color(0xFF1B263B);

  /// Raised surface inside a card (hover, plain tags).
  static Color card2 = Color(0xFF213049);

  /// Thin separators and card edges.
  static Color edge = Color(0xFF2B3B57);

  /// Accent (selected / highlighted). Same as [sand].
  static Color line = Color(0xFFD4C4A8);
  static Color outline = Color(0xFF415A77);
  static Color sage = Color(0xFF8FA592);
  static Color sand = Color(0xFFD4C4A8); // filled button
  static Color text = Color(0xFFF4F1DE);
  static Color label = Color(0xFFA9B4C2);
  static Color onSand = Color(0xFF0D1B2A);
  static Color danger = Color(0xFFE07A5F);
  static Color warn = Color(0xFFD6AE6B);

  /// Tag backgrounds (and the ok tag's text).
  static Color tagOk = Color(0xFF22382F);
  static Color tagOkText = Color(0xFFA9C9AE);
  static Color tagW = Color(0xFF3A3222);
  static Color tagB = Color(0xFF3D2622);
  static Color tagS = Color(0xFF33302A);

  static void apply(bool isDark) {
    dark = isDark;
    Color c(int d, int l) => Color(isDark ? d : l);
    bg = c(0xFF0D1B2A, 0xFFF4F1DE);
    card = c(0xFF1B263B, 0xFFE6DDCB);
    card2 = c(0xFF213049, 0xFFDCD2BD);
    edge = c(0xFF2B3B57, 0xFFD2C6AE);
    line = c(0xFFD4C4A8, 0xFF415A77);
    outline = c(0xFF415A77, 0xFF8C9AAB);
    sage = c(0xFF8FA592, 0xFF778D7A);
    sand = c(0xFFD4C4A8, 0xFF415A77);
    text = c(0xFFF4F1DE, 0xFF0D1B2A);
    label = c(0xFFA9B4C2, 0xFF5B6B80);
    onSand = c(0xFF0D1B2A, 0xFFF4F1DE);
    danger = c(0xFFE07A5F, 0xFFA23B2A);
    warn = c(0xFFD6AE6B, 0xFF8A6418);
    tagOk = c(0xFF22382F, 0xFFD3DCCD);
    tagOkText = c(0xFFA9C9AE, 0xFF3E5A41);
    tagW = c(0xFF3A3222, 0xFFEEDDB8);
    tagB = c(0xFF3D2622, 0xFFEFD3C9);
    tagS = c(0xFF33302A, 0xFFD6D9DE);
  }
}

ThemeData hubTheme() {
  const font = 'IBM Plex Sans Arabic';
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(22),
    borderSide: BorderSide(color: c, width: w),
  );
  return ThemeData(
    brightness: HubColors.dark ? Brightness.dark : Brightness.light,
    fontFamily: font,
    scaffoldBackgroundColor: HubColors.bg,
    canvasColor: HubColors.bg,
    dividerColor: HubColors.edge,
    colorScheme: (HubColors.dark ? ColorScheme.dark : ColorScheme.light)(
      surface: HubColors.bg,
      primary: HubColors.sand,
      onPrimary: HubColors.onSand,
      secondary: HubColors.sage,
      error: HubColors.danger,
      outline: HubColors.outline,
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dividerTheme: DividerThemeData(color: HubColors.edge, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: HubColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: HubColors.text,
      contentTextStyle: TextStyle(
        fontFamily: font,
        color: HubColors.onSand,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: HubColors.bg,
      hintStyle: TextStyle(color: HubColors.label),
      contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      border: border(HubColors.outline),
      enabledBorder: border(HubColors.outline),
      focusedBorder: border(HubColors.sand, 1.6),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStatePropertyAll(
        HubColors.dark ? HubColors.text : HubColors.bg,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? HubColors.sage
            : HubColors.outline,
      ),
      trackOutlineColor: WidgetStatePropertyAll(Colors.transparent),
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
        minimumSize: Size.fromHeight(46),
        shape: pill,
        textStyle: TextStyle(
          fontFamily: font,
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
        ),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: HubColors.text,
        side: BorderSide(color: HubColors.outline),
        shape: pill,
        minimumSize: Size(0, 44),
        padding: EdgeInsets.symmetric(horizontal: 22),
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
