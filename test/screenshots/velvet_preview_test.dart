/// «العصر» alive, and the raised boxes in the three looks. Skipped normally:
///
///   flutter test --run-skipped --tags screenshots test/screenshots/velvet_preview_test.dart
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home/widgets.dart' show homeMotion;
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/alerts_screen.dart';
import 'package:gold_hub/src/plans.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/support_inbox.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/velvet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final out = Platform.environment['PREVIEW_DIR'] ?? '/home/claude/hubpv';
  const root = ValueKey('shot');
  const sizes = {'phone': Size(390, 844), 'ipad': Size(1180, 820)};

  setUpAll(() async {
    Directory(out).createSync(recursive: true);
    SharedPreferences.setMockInitialValues({});
    final sdk = File(Platform.resolvedExecutable)
        .parent
        .parent
        .parent
        .parent
        .parent
        .parent
        .path;
    Future<ByteData> read(String p) =>
        File(p).readAsBytes().then(ByteData.sublistView);
    for (final fam in ['IBM Plex Sans Arabic', 'Roboto', 'FlutterTest']) {
      final l = FontLoader(fam);
      for (final w in ['Regular', 'Medium', 'Bold']) {
        l.addFont(read('assets/fonts/IBMPlexSansArabic-$w.ttf'));
      }
      await l.load();
    }
    await (FontLoader('MaterialIcons')..addFont(
          read(
            '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ))
        .load();
  });

  Widget app(Key key, Widget home) => RepaintBoundary(
    key: root,
    child: MaterialApp(
      key: key,
      debugShowCheckedModeBanner: false,
      theme: hubTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: home,
    ),
  );

  Widget page(String name) => name == 'plans'
      ? const PlansScreen()
      // Pages with words outside the boxes.
      : name == 'support'
      ? SupportInboxScreen(
          preview: previewSupport(),
          previewPeople: previewSupportPeople,
        )
      : name == 'alerts'
      ? AlertsScreen(preview: previewSnapshots)
      : HomeScreen(
          hub: null,
          preview: [
            for (final (i, n) in const [
              'دار دهب',
              'مجوهرات الجود',
              'الياسمين',
            ].indexed)
              HubShop('s$i', n, i == 1 ? 'SA' : 'SY', '', ''),
          ],
          initialSection: const [
            'home',
            'shops',
            'chats',
            'settings',
          ].indexOf(name),
          onSignOut: () async {},
        );

  Future<void> save(WidgetTester t, String name) async {
    final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('$out/$name.png').writeAsBytes(png!.buffer.asUint8List());
    });
  }

  void screen(WidgetTester t, Size size) {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
  }

  testWidgets('pages in the three looks', (t) async {
    await t.runAsync(Velvet.instance.load);
    expect(Velvet.instance.failed, isFalse);
    for (final MapEntry(key: device, value: size) in sizes.entries) {
      screen(t, size);
      for (final look in AppLook.values) {
        HubPrefs.look = look;
        HubColors.at(look.index.toDouble());
        for (final name in const [
          'home',
          'shops',
          'chats',
          'settings',
          'plans',
          'support',
          'alerts',
        ]) {
          await t.pumpWidget(app(ValueKey((device, look, name)), page(name)));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          await save(t, '$device-${look.name}-$name');
        }
      }
    }
    HubPrefs.look = AppLook.night;
    HubColors.apply(true);
  });

  testWidgets('«العصر» as it moves', (t) async {
    await t.runAsync(Velvet.instance.load);
    homeMotion = true;
    addTearDown(() => homeMotion = false);
    HubPrefs.look = AppLook.dusk;
    HubColors.at(1);
    for (final MapEntry(key: device, value: size) in sizes.entries) {
      screen(t, size);
      await t.pumpWidget(app(ValueKey(device), const PlansScreen()));
      for (final at in const [2, 6, 10]) {
        for (var i = 0; i < 4 * 20; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
        await save(t, '$device-live-${at.toString().padLeft(2, '0')}');
      }
      await t.pumpWidget(const SizedBox());
    }
    HubPrefs.look = AppLook.night;
    HubColors.apply(true);
  });

  testWidgets('a page opening, and a finger on a box', (t) async {
    await t.runAsync(Velvet.instance.load);
    homeMotion = true;
    addTearDown(() => homeMotion = false);
    HubPrefs.look = AppLook.night;
    HubColors.at(2);
    screen(t, sizes['ipad']!);
    await t.pumpWidget(app(const ValueKey('open'), const PlansScreen()));
    await t.pump(const Duration(milliseconds: 60));
    await save(t, 'ipad-night-opening');
    await t.pump(const Duration(seconds: 1));
    final finger = await t.startGesture(const Offset(960, 280));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 200));
    await save(t, 'ipad-night-pressed');
    await finger.cancel();
    await t.pumpWidget(const SizedBox());
  });
}
