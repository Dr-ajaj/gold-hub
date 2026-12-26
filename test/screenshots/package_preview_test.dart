/// Preview picture of one package with its linked locks. Skipped normally:
///
///   flutter test --run-skipped --tags screenshots test/screenshots
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/plans.dart';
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

  Future<void> save(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  testWidgets('one package', (t) async {
    t.view.physicalSize = const Size(390, 2150) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    HubColors.apply(true);
    await t.pumpWidget(
      RepaintBoundary(
        key: root,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: hubTheme(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PlanEditScreen(plan: previewPlans[1]),
          ),
        ),
      ),
    );
    await save(t, 'hub_package');
  });
}
