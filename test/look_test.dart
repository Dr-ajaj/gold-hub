import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the button goes فاتح, غروب, ليلي and back the same way', () async {
    SharedPreferences.setMockInitialValues({'dark': false});
    await HubPrefs.load();
    expect(HubPrefs.look, AppLook.light);
    final seen = <AppLook>[];
    for (var i = 0; i < 4; i++) {
      await HubPrefs.stepLook();
      seen.add(HubPrefs.look);
    }
    expect(seen, [AppLook.dusk, AppLook.night, AppLook.dusk, AppLook.light]);
  });

  test('a phone that had «ليلي» keeps it; the choice stays', () async {
    SharedPreferences.setMockInitialValues({'dark': true});
    await HubPrefs.load();
    expect(HubPrefs.look, AppLook.night);
    await HubPrefs.setLook(AppLook.dusk);
    await HubPrefs.load();
    expect(HubPrefs.look, AppLook.dusk);
    expect(HubPrefs.dark, isTrue);
    await HubPrefs.setFollowSystem(true);
    await HubPrefs.load();
    expect(HubPrefs.followSystem, isTrue);
  });

  double contrast(Color a, Color b) {
    final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
    return x > y ? x / y : y / x;
  }

  test('«ليلي» is truly black and readable; the other two are as they were', () {
    addTearDown(() => HubColors.at(2));
    HubColors.at(0);
    expect(HubColors.bg, const Color(0xFFF4F1DE));
    expect(HubColors.card, const Color(0xFFEDE6D3));
    HubColors.at(1);
    expect(HubColors.bg, const Color(0xFF2A0F16));
    // Deeper since the velvet (2027-01-01).
    expect(HubColors.card, const Color(0xFF2B0F16));
    HubColors.at(2);
    expect(HubColors.bg, const Color(0xFF000000));
    expect(HubColors.card.computeLuminance(), inExclusiveRange(0, .006));
    for (final ground in [HubColors.bg, HubColors.card, HubColors.card2]) {
      expect(contrast(HubColors.text, ground), greaterThan(12));
      expect(contrast(HubColors.label, ground), greaterThan(4.5));
    }
  });

  test('the bars over the app follow the look', () {
    addTearDown(() => HubColors.at(2));
    for (final (t, icons) in const [(0.0, Brightness.dark), (1.0, Brightness.light), (2.0, Brightness.light)]) {
      HubColors.at(t);
      final SystemUiOverlayStyle bars = hubBars();
      expect(bars.statusBarIconBrightness, icons);
      expect(bars.systemNavigationBarColor, HubColors.bg);
      expect(hubTheme().appBarTheme.systemOverlayStyle, bars);
    }
  });

  test('the web page starts with the same three colours', () {
    addTearDown(() => HubColors.at(2));
    final page = File('web/index.html').readAsStringSync().toUpperCase();
    for (final look in AppLook.values) {
      HubColors.at(look.index.toDouble());
      final hex = (HubColors.bg.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
      expect(page, contains('#${hex.toUpperCase()}'), reason: look.name);
    }
  });
}
