/// Preview pictures of the Saudi section, made-up shops. Skipped normally:
///
///   flutter test --run-skipped --tags screenshots test/screenshots
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

final _shops = [
  HubShop('dar_dahab', 'دار دهب', 'SY', '', '', city: 'دمشق'),
  HubShop('test_shop', 'محل تجريبي', 'SA', '', '', city: 'الرياض'),
  HubShop('sample_b', 'محل جديد', 'SA', '', '', city: 'جدة'),
];

void main() {
  final out = Platform.environment['PREVIEW_DIR'] ?? '/home/claude/hubpv';
  const root = ValueKey('shot');

  setUpAll(() async {
    Directory(out).createSync(recursive: true);
    final sdk = File(Platform.resolvedExecutable)
        .parent
        .parent
        .parent
        .parent
        .parent
        .parent
        .path;
    const plex = ['Regular', 'Medium', 'Bold'];
    for (final fam in [
      'IBM Plex Sans Arabic',
      'Roboto',
      'FlutterTest',
      'Ahem',
    ]) {
      final l = FontLoader(fam);
      for (final w in plex) {
        l.addFont(
          File('assets/fonts/IBMPlexSansArabic-$w.ttf')
              .readAsBytes()
              .then(ByteData.sublistView),
        );
      }
      await l.load();
    }
    final i = FontLoader('MaterialIcons')
      ..addFont(
        File(
          '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    await i.load();
  });

  Future<void> save(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  testWidgets('Saudi section', (t) async {
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    HubColors.apply(true);
    // «المعروضات» opened for the shop in the picture.
    for (final f in previewFeatures['features'] as List) {
      if (f['key'] == 'display_pieces') f['state'] = 'on';
    }
    await t.pumpWidget(
      RepaintBoundary(
        key: root,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: hubTheme(),
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: HomeScreen(
            hub: null,
            preview: _shops,
            onSignOut: () {},
            initialSection: 1,
          ),
        ),
      ),
    );
    await save(t, '1_all');
    await t.tap(find.byKey(const ValueKey('country_SA')));
    await save(t, '2_saudi');
    await t.tap(find.byKey(const ValueKey('newShop')));
    await save(t, '4_new');
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    await t.tap(find.text('محل تجريبي'));
    await t.pumpAndSettle();
    await t.tap(find.text('الاشتراك').first);
    await t.pumpAndSettle();
    final last = find.byKey(const ValueKey('staffLimit'));
    await t.dragUntilVisible(
      last,
      find.byType(ListView).last,
      const Offset(0, -120),
    );
    await t.drag(find.byType(ListView).last, const Offset(0, -90));
    await save(t, '3_tools');
    await t.tap(find.byKey(const ValueKey('limits_display_pieces')));
    await save(t, '5_limits');
    await t.enterText(find.byKey(const ValueKey('limit_pieces')), '2000');
    await t.enterText(find.byKey(const ValueKey('limit_categories')), '');
    FocusManager.instance.primaryFocus?.unfocus();
    await save(t, '6_custom');
  });
}
