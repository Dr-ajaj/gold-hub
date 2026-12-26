/// Preview pictures of «صحة السيرفرات». Skipped normally:
///
///   flutter test --run-skipped --tags screenshots test/screenshots
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/server_care.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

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

  testWidgets('server care screens', (t) async {
    t.view.physicalSize = const Size(780, 1780);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final shop = previewLive().first;
    final pages = <String, Widget>{
      'care-1': ServerHealthScreen(preview: previewLive()),
      'care-2': ShopServerScreen(shop: shop, version: careVersion),
      'care-3': HubServerScreen(),
    };
    for (final e in pages.entries) {
      await t.pumpWidget(
        RepaintBoundary(
          key: root,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: hubTheme(),
            locale: const Locale('ar'),
            builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
            home: KeyedSubtree(key: ValueKey(e.key), child: e.value),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
      await t.runAsync(() async {
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        await File('$out/${e.key}.png').writeAsBytes(png!.buffer.asUint8List());
      });
    }
  });
}
