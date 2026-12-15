import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shop_tools_tab.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

/// The plan, tools and update panels of one shop (decision 2026-12-14).
void main() {
  Widget app(Widget child) => MaterialApp(
    theme: hubTheme(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: RepaintBoundary(key: const ValueKey('shot'), child: child),
      ),
    ),
  );

  testWidgets('every tool with its state, the plan and the update type', (
    t,
  ) async {
    t.view.physicalSize = const Size(430, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final calls = <String>[];
    final out = Platform.environment['PREVIEW_DIR'];
    if (out != null) await t.runAsync(_fonts);
    await t.pumpWidget(
      app(
        ShopToolsTab(
          features: previewFeatures,
          featuresError: null,
          minBuild: 30,
          latestBuild: 31,
          busy: false,
          onSetFeature: (k, s) => calls.add('$k=$s'),
          onSetPlan: (p) => calls.add('plan=$p'),
          onSetUpdate: (big) => calls.add('big=$big'),
        ),
      ),
    );
    for (final n in [
      'الكسر',
      'الورشة',
      'طلبات التفصيل',
      'التصليح',
      'تنبيه حركة السعر',
    ]) {
      expect(find.text(n), findsOneWidget);
    }
    expect(find.textContaining('لسا عم تنبنى'), findsNWidgets(5));
    await t.tap(find.byKey(const ValueKey('switch_scrap')));
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('planPanel')),
        matching: find.text('كاملة'),
      ),
    );
    await t.ensureVisible(find.byKey(const ValueKey('updatePanel')));
    await t.pump();
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('updatePanel')),
        matching: find.text('كبير'),
      ),
    );
    // Tapping the selected option does nothing.
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('updatePanel')),
        matching: find.text('صغير'),
      ),
    );
    expect(calls, ['scrap=on', 'plan=full', 'big=true']);

    if (out != null) {
      await t.pumpAndSettle();
      final b = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')),
      );
      await t.runAsync(() async {
        final ui.Image im = await b.toImage();
        final png = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$out/hub_tools.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
  });

  testWidgets('older shop server without the switches says so', (t) async {
    await t.pumpWidget(
      app(
        ShopToolsTab(
          features: null,
          featuresError: 'مفاتيح الأدوات مو مركّبة عسيرفر هالمحل لسا.',
          minBuild: null,
          latestBuild: 31,
          busy: false,
          onSetFeature: (_, _) {},
          onSetPlan: (_) {},
          onSetUpdate: (_) {},
        ),
      ),
    );
    expect(
      find.text('مفاتيح الأدوات مو مركّبة عسيرفر هالمحل لسا.'),
      findsOneWidget,
    );
    expect(find.text('ما قدرت إقرا إعداد التحديث من السيرفر.'), findsOneWidget);
  });
}

Future<void> _fonts() async {
  final fonts = Directory('assets/fonts').existsSync()
      ? Directory('assets/fonts')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.ttf'))
            .toList()
      : <File>[];
  for (final family in ['Roboto', 'FlutterTest', 'IBM Plex Sans Arabic']) {
    final l = FontLoader(family);
    for (final f in fonts) {
      l.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await l.load();
  }
}
