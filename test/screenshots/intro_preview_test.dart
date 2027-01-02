/// The opening intro, frame by frame (30 a second) and still on wide screens.
///
///   flutter test --run-skipped --tags screenshots test/screenshots/intro_preview_test.dart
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
import 'package:gold_hub/src/intro.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/velvet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final out = Platform.environment['PREVIEW_DIR'] ?? '/home/claude/hubpv';
  const root = ValueKey('shot');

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
    await (FontLoader('Great Vibes')
          ..addFont(read('assets/fonts/GreatVibes-Regular.ttf')))
        .load();
  });

  Widget app(Key key) => RepaintBoundary(
    key: root,
    child: MaterialApp(
      key: key,
      debugShowCheckedModeBanner: false,
      theme: hubTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => IntroGate(child: child ?? const SizedBox()),
      home: HomeScreen(
        hub: null,
        preview: [
          for (final (i, n) in const ['دار دهب', 'مجوهرات الجود'].indexed)
            HubShop('s$i', n, i == 1 ? 'SA' : 'SY', '', ''),
        ],
        onSignOut: () async {},
      ),
    ),
  );

  Future<void> save(WidgetTester t, String name, double ratio) async {
    final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: ratio);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('$out/$name.png').writeAsBytes(png!.buffer.asUint8List());
      img.dispose();
    });
  }

  void screen(WidgetTester t, Size size) {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
  }

  testWidgets('the intro of each look', (t) async {
    await t.runAsync(Velvet.instance.load);
    homeMotion = true;
    addTearDown(() => homeMotion = false);
    for (final look in AppLook.values) {
      HubPrefs.look = look;
      HubColors.at(look.index.toDouble());
      screen(t, const Size(390, 844));
      IntroGate.reset();
      await t.pumpWidget(app(ValueKey(look)));
      for (var i = 0; i < 105; i++) {
        await save(t, '${look.name}-${i.toString().padLeft(3, '0')}', 1.5);
        await t.pump(const Duration(microseconds: 33333));
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(const SizedBox());
      for (final MapEntry(key: device, value: size) in const {
        'tablet': Size(1180, 820),
        'wide': Size(844, 390),
      }.entries) {
        screen(t, size);
        IntroGate.reset();
        await t.pumpWidget(app(ValueKey((look, device))));
        for (var i = 0; i < 48; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
        await save(t, 'still-$device-${look.name}', 1);
        await t.pumpWidget(const SizedBox());
      }
    }
    HubPrefs.look = AppLook.night;
    HubColors.apply(true);
  });
}
