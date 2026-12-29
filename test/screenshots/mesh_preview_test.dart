/// Preview pictures of «شبكة النداء». Skipped normally:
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
import 'package:gold_hub/src/home/mesh.dart';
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

  testWidgets('mesh section', (t) async {
    t.view.physicalSize = const Size(780, 1500);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final now = DateTime(2026, 12, 29, 15);
    final sample = previewMesh(now);
    for (final dark in [true, false]) {
      HubColors.apply(dark);
      final name = dark ? 'mesh_view' : 'mesh_view_light';
      await t.pumpWidget(
        RepaintBoundary(
          key: root,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: hubTheme(),
            locale: const Locale('ar'),
            builder: (c, w) =>
                Directionality(textDirection: TextDirection.rtl, child: w!),
            home: Scaffold(
              key: ValueKey(name),
              body: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  MeshSection(
                    initiallyOpen: true,
                    expandAll: true,
                    clock: () => now,
                    sources: [
                      for (final (id, title) in [
                        ('hub', 'القاعدة'),
                        ('saudi_base', 'سيرفر السعودية التجريبي'),
                        ('dar_dahab', 'دار دهب'),
                        ('other', 'محل بلا شبكة'),
                      ])
                        MeshSource(
                          id,
                          title,
                          () async => parseMesh(sample[id]),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
      await t.runAsync(() async {
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        await File('$out/$name.png').writeAsBytes(png!.buffer.asUint8List());
      });
    }
    HubColors.apply(true);
  });
}
