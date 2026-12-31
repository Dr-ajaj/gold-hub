/// «الشكل»: the hub's settings in the three looks. Skipped normally:
///
///   flutter test --run-skipped --tags screenshots test/screenshots
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/snow.dart';
import 'package:gold_hub/src/plans.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final out = Platform.environment['PREVIEW_DIR'] ?? '/home/claude/hubpv';
  const root = ValueKey('shot');

  setUpAll(() async {
    Directory(out).createSync(recursive: true);
    SharedPreferences.setMockInitialValues({});
    final sdk = File(
      Platform.resolvedExecutable,
    ).parent.parent.parent.parent.parent.parent.path;
    for (final fam in ['IBM Plex Sans Arabic', 'Roboto', 'FlutterTest']) {
      final l = FontLoader(fam);
      for (final w in ['Regular', 'Medium', 'Bold']) {
        l.addFont(
          File(
            'assets/fonts/IBMPlexSansArabic-$w.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        );
      }
      await l.load();
    }
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        File(
          '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    await icons.load();
  });

  testWidgets('settings in the three looks', (t) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    Future<void> save(String name) async {
      final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
      await t.runAsync(() async {
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        await File('$out/$name.png').writeAsBytes(png!.buffer.asUint8List());
      });
    }

    for (final look in AppLook.values) {
      HubPrefs.look = look;
      HubColors.at(look.index.toDouble());
      await t.pumpWidget(
        RepaintBoundary(
          key: root,
          child: MaterialApp(
            key: ValueKey(look),
            debugShowCheckedModeBanner: false,
            theme: hubTheme(),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (c, w) =>
                Directionality(textDirection: TextDirection.rtl, child: w!),
            home: HomeScreen(
              hub: null,
              preview: [HubShop('a', 'محل تجريبي', 'SA', '', '')],
              initialSection: 3,
              onSignOut: () async {},
            ),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      await t.ensureVisible(find.byKey(const ValueKey('lookRow')));
      await t.pump(const Duration(seconds: 7));
      await save('hub_${look.name}_settings');
      await t.tap(find.text('الشكل'));
      await t.pumpAndSettle();
      await save('hub_${look.name}_sync');
      await t.tapAt(const Offset(20, 20));
      await t.pumpAndSettle();
    }
    HubPrefs.look = AppLook.night;
    HubColors.apply(true);
  });

  /// The ground of the pages, and the snow lying flat or run to one side.
  testWidgets('home in the three looks, phone and iPad', (t) async {
    addTearDown(t.view.reset);
    final snow = SnowField();
    for (final (device, size) in const [('phone', Size(390, 844)), ('ipad', Size(1180, 820))]) {
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      for (final look in AppLook.values) {
        HubPrefs.look = look;
        HubColors.at(look.index.toDouble());
        for (final (page, tilt) in const [('home', 0.0), ('settings', .35), ('plans', null)]) {
          snow
            ..heap = Float64List(0)
            ..width = 0
            ..flakes.clear()
            ..resize(size.width, size.height);
          for (var i = 0; i < 30 * 200; i++) {
            snow.step(1 / 30, i > 30 * 194 ? tilt ?? 0 : 0);
          }
          await t.pumpWidget(
            RepaintBoundary(
              key: root,
              child: MaterialApp(
                key: ValueKey((device, look, page)),
                debugShowCheckedModeBanner: false,
                theme: hubTheme(),
                locale: const Locale('ar'),
                supportedLocales: const [Locale('ar')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                builder: (c, w) => Stack(
                  children: [
                    w!,
                    if (tilt != null)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: SnowPainter(snow, HubColors.look, Ping()),
                          ),
                        ),
                      ),
                  ],
                ),
                home: page == 'plans'
                    ? const PlansScreen()
                    : HomeScreen(
                        hub: null,
                        preview: [for (final (i, n) in const ['دار دهب', 'مجوهرات الجود', 'الياسمين'].indexed) HubShop('s$i', n, i == 1 ? 'SA' : 'SY', '', '')],
                        initialSection: page == 'home' ? 0 : 3,
                        onSignOut: () async {},
                      ),
              ),
            ),
          );
          await t.pumpAndSettle();
          if (page == 'settings') {
            await t.ensureVisible(find.byKey(const ValueKey('snowRow')));
            await t.pumpAndSettle();
          }
          expect(t.takeException(), isNull);
          final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
          await t.runAsync(() async {
            final img = await b.toImage(pixelRatio: 2);
            final png = await img.toByteData(format: ui.ImageByteFormat.png);
            await File('$out/ground-$device-${look.name}-$page.png').writeAsBytes(png!.buffer.asUint8List());
          });
        }
      }
    }
    HubPrefs.look = AppLook.night;
    HubColors.apply(true);
  });
}
