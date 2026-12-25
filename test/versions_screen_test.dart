import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/tool_screens.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('versions: the shop server is shown', (t) async {
    t.view.physicalSize = const Size(430, 620);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final out = Platform.environment['PREVIEW_DIR'];
    if (out != null) await t.runAsync(_fonts);
    HubColors.apply(true);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: hubTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: RepaintBoundary(
            key: const ValueKey('shot'),
            child: Scaffold(body: VersionsScreen(preview: previewSnapshots)),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('الخادم: 168'), findsOneWidget);
    if (out == null) return;
    final b = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    await t.runAsync(() async {
      final ui.Image im = await b.toImage(pixelRatio: 2);
      final png = await im.toByteData(format: ui.ImageByteFormat.png);
      File('$out/hub_versions.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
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
