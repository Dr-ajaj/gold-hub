import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import 'finger_pager.dart';

/// Hub colours: flat, no gradients or glow.
/// «لوحة التحكم» (2026-12-15): dark graphite palette of the approved dense
/// admin preview (hub-simple). Dark is the default; light keeps the cream
/// side of the earlier palette. [apply] switches; the app rebuilds.
class HubColors {
  static bool dark = true;

  /// Where the colours are: 0 = فاتح, 1 = غروب, 2 = ليلي.
  static double look = 2;

  /// Page background.
  static Color bg = Color(0xFF000000);

  /// Panel (sections, tables, cards).
  static Color card = Color(0xFF0C0D0F);

  /// Raised surface (floating bar, selected segment, hover).
  static Color card2 = Color(0xFF16181B);

  /// Thin separators and panel edges.
  static Color edge = Color(0xFF25282D);

  /// Accent (selected / highlighted). Same as [sand].
  static Color line = Color(0xFFD4C4A8);

  /// Borders of outlined controls and off switch tracks.
  static Color outline = Color(0xFF383D44);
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

  static void apply(bool isDark) => at(isDark ? 2 : 0);

  /// The colours at [t]: 0 = فاتح, 1 = غروب, 2 = ليلي, in between while the
  /// screen blends from one to the next.
  static void at(double t) {
    dark = t >= .5;
    look = t;
    Color c(int light, int dusk, int night) => t <= 1
        ? Color.lerp(Color(light), Color(dusk), t.clamp(0, 1))!
        : Color.lerp(Color(dusk), Color(night), (t - 1).clamp(0, 1))!;
    bg = c(0xFFF4F1DE, 0xFF2A0F16, 0xFF000000);
    card = c(0xFFEDE6D3, 0xFF36151E, 0xFF0C0D0F);
    card2 = c(0xFFE3DAC4, 0xFF431C26, 0xFF16181B);
    edge = c(0xFFD6CBB3, 0xFF592A34, 0xFF25282D);
    line = c(0xFF415A77, 0xFFD4C4A8, 0xFFD4C4A8);
    outline = c(0xFFB9AE96, 0xFF6A3642, 0xFF383D44);
    sage = c(0xFF4F7556, 0xFF8FC79A, 0xFF7FB38A);
    sand = c(0xFF415A77, 0xFFD4C4A8, 0xFFD4C4A8);
    text = c(0xFF0D1B2A, 0xFFF4E7E2, 0xFFE9ECEF);
    label = c(0xFF5B6B80, 0xFFC9A8A6, 0xFF8C939C);
    onSand = c(0xFFF4F1DE, 0xFF2A0F16, 0xFF0D1B2A);
    danger = c(0xFFA23B2A, 0xFFF0907A, 0xFFE07A5F);
    warn = c(0xFF8A6418, 0xFFD6AE6B, 0xFFD6AE6B);
    tagOk = c(0xFFA9BFA6, 0xFF2F4A36, 0xFF2F4A36);
    tagOkText = c(0xFF3E5A41, 0xFF8FC79A, 0xFF7FB38A);
    tagW = c(0xFFD9C08A, 0xFF5A4424, 0xFF4D3F24);
    tagB = c(0xFFD9A99A, 0xFF6A3328, 0xFF5A3328);
    tagS = c(0xFFB7AE98, 0xFF54363A, 0xFF4A4436);
  }
}

/// The system bars over the app: the page's colour with readable icons. In the
/// browser this is the page's theme-color; on a phone the bar is clear and the
/// page shows through.
SystemUiOverlayStyle hubBars() {
  final icons = HubColors.dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: kIsWeb ? HubColors.bg : Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: HubColors.dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: HubColors.bg,
    systemNavigationBarIconBrightness: icons,
  );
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
    // Every page stands on its own HubBackdrop (SlidePages).
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: HubColors.bg,
    dividerColor: HubColors.edge,
    visualDensity: VisualDensity.compact,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {for (final p in TargetPlatform.values) p: const SlidePages()},
    ),
    colorScheme: (HubColors.dark ? ColorScheme.dark : ColorScheme.light)(
      surface: HubColors.bg,
      primary: HubColors.sand,
      onPrimary: HubColors.onSand,
      secondary: HubColors.sage,
      error: HubColors.danger,
      outline: HubColors.outline,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      systemOverlayStyle: hubBars(),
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
