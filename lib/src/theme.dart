import 'package:material_ui/material_ui.dart';

import 'shop_themes.dart';

/// Hub colours: flat, no gradients or glow.
/// «لوحة التحكم» (2026-12-15): dark graphite palette of the approved dense
/// admin preview (hub-simple). Dark is the default; light keeps the cream
/// side of the earlier palette. [apply] switches; the app rebuilds.
class HubColors {
  static bool dark = true;

  /// Page background.
  static Color bg = Color(0xFF121417);

  /// Panel (sections, tables, cards).
  static Color card = Color(0xFF191C20);

  /// Raised surface (floating bar, selected segment, hover).
  static Color card2 = Color(0xFF1F2328);

  /// Thin separators and panel edges.
  static Color edge = Color(0xFF2A2F36);

  /// Accent (selected / highlighted). Same as [sand].
  static Color line = Color(0xFFD4C4A8);

  /// Borders of outlined controls and off switch tracks.
  static Color outline = Color(0xFF3A4048);
  static Color sage = Color(0xFF7FB38A);
  static Color sand = Color(0xFFD4C4A8); // filled button
  static Color text = Color(0xFFE9ECEF);
  static Color label = Color(0xFF8C939C);
  static Color onSand = Color(0xFF0D1B2A);
  static Color danger = Color(0xFFE07A5F);
  static Color warn = Color(0xFFD6AE6B);

  /// Tag edges (and the ok tag's text).
  static Color tagOk = Color(0xFF2F4A36);
  static Color tagOkText = Color(0xFF7FB38A);
  static Color tagW = Color(0xFF4D3F24);
  static Color tagB = Color(0xFF5A3328);
  static Color tagS = Color(0xFF4A4436);

  static void apply(bool isDark, [ShopTheme? shop]) {
    dark = isDark;
    Color c(int d, int l) => Color(isDark ? d : l);
    bg = c(0xFF121417, 0xFFF4F1DE);
    card = c(0xFF191C20, 0xFFEDE6D3);
    card2 = c(0xFF1F2328, 0xFFE3DAC4);
    edge = c(0xFF2A2F36, 0xFFD6CBB3);
    line = c(0xFFD4C4A8, 0xFF415A77);
    outline = c(0xFF3A4048, 0xFFB9AE96);
    sage = c(0xFF7FB38A, 0xFF4F7556);
    sand = c(0xFFD4C4A8, 0xFF415A77);
    text = c(0xFFE9ECEF, 0xFF0D1B2A);
    label = c(0xFF8C939C, 0xFF5B6B80);
    onSand = c(0xFF0D1B2A, 0xFFF4F1DE);
    danger = c(0xFFE07A5F, 0xFFA23B2A);
    warn = c(0xFFD6AE6B, 0xFF8A6418);
    tagOk = c(0xFF2F4A36, 0xFFA9BFA6);
    tagOkText = c(0xFF7FB38A, 0xFF3E5A41);
    tagW = c(0xFF4D3F24, 0xFFD9C08A);
    tagB = c(0xFF5A3328, 0xFFD9A99A);
    tagS = c(0xFF4A4436, 0xFFB7AE98);
    if (shop != null) _shop(isDark, shop);
  }

  /// «ثيم المحل»: the shop's own colours on top. Light = the shop app's
  /// palette as-is; dark = the hub's dark surfaces with the shop's accent.
  static void _shop(bool isDark, ShopTheme t) {
    Color k(String n) => Color(t.colors[n]!);
    Color mix(Color a, Color b, double f) => Color.lerp(a, b, f)!;
    final p = k('primary');
    sand = p;
    line = p;
    warn = k('primary_press');
    if (isDark) {
      onSand = k('text');
      tagW = mix(card, p, .35);
      return;
    }
    bg = k('bg');
    card = k('card');
    card2 = k('soft');
    edge = k('line');
    outline = mix(k('line'), k('label'), .35);
    text = k('text');
    label = k('label');
    onSand = k('text');
    sage = k('ok');
    danger = k('danger');
    tagOk = mix(card, sage, .35);
    tagOkText = sage;
    tagW = mix(card, p, .45);
    tagB = mix(card, danger, .35);
    tagS = mix(card, label, .3);
  }
}

/// Numbers line up in columns (tables, KPIs).
const tabular = [FontFeature.tabularFigures()];

ThemeData hubTheme() {
  const font = 'IBM Plex Sans Arabic';
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: c, width: w),
  );
  final base = ThemeData(
    brightness: HubColors.dark ? Brightness.dark : Brightness.light,
    fontFamily: font,
  );
  // Every text style: IBM Plex + numbers that line up.
  final text = base.textTheme
      .apply(
        fontFamily: font,
        bodyColor: HubColors.text,
        displayColor: HubColors.text,
      )
      .copyWith(
        bodyMedium: base.textTheme.bodyMedium?.copyWith(
          fontFamily: font,
          fontSize: 14,
          color: HubColors.text,
          fontFeatures: tabular,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(
          fontFamily: font,
          fontSize: 14.5,
          color: HubColors.text,
          fontFeatures: tabular,
        ),
      );
  return ThemeData(
    brightness: HubColors.dark ? Brightness.dark : Brightness.light,
    fontFamily: font,
    textTheme: text,
    scaffoldBackgroundColor: HubColors.bg,
    canvasColor: HubColors.bg,
    dividerColor: HubColors.edge,
    visualDensity: VisualDensity.compact,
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
      titleTextStyle: TextStyle(
        fontFamily: font,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: HubColors.text,
      ),
    ),
    cardTheme: CardThemeData(
      color: HubColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: HubColors.edge),
      ),
    ),
    dividerTheme: DividerThemeData(color: HubColors.edge, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: HubColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: HubColors.edge),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: HubColors.card,
      modalBackgroundColor: HubColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: HubColors.sand,
      linearTrackColor: HubColors.edge,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: HubColors.text,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentTextStyle: TextStyle(
        fontFamily: font,
        color: HubColors.onSand,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: HubColors.bg,
      isDense: true,
      hintStyle: TextStyle(color: HubColors.label, fontSize: 13.5),
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: border(HubColors.edge),
      enabledBorder: border(HubColors.edge),
      focusedBorder: border(HubColors.sand, 1.4),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? HubColors.onSand
            : HubColors.label,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? HubColors.sand : HubColors.edge,
      ),
      trackOutlineColor: WidgetStatePropertyAll(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: BorderSide(color: HubColors.outline, width: 1.4),
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? HubColors.sand : null,
      ),
      checkColor: WidgetStatePropertyAll(HubColors.onSand),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: HubColors.sand,
        foregroundColor: HubColors.onSand,
        minimumSize: Size.fromHeight(40),
        shape: pill,
        textStyle: TextStyle(
          fontFamily: font,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: HubColors.text,
        side: BorderSide(color: HubColors.edge),
        shape: pill,
        minimumSize: Size(0, 38),
        padding: EdgeInsets.symmetric(horizontal: 16),
        textStyle: TextStyle(fontFamily: font, fontSize: 13.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: HubColors.sand,
        textStyle: TextStyle(
          fontFamily: font,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );
}
