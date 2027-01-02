/// The bar's mark on the way between two pages. Skipped normally.
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/shell/nav.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final out = Platform.environment['PREVIEW_DIR']!;
  const root = ValueKey('shot');

  testWidgets('the mark', (t) async {
    Directory(out).createSync(recursive: true);
    final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
    Future<ByteData> read(String p) => File(p).readAsBytes().then(ByteData.sublistView);
    await t.runAsync(() async {
      final text = FontLoader('IBM Plex Sans Arabic')..addFont(read('assets/fonts/IBMPlexSansArabic-Regular.ttf'));
      await text.load();
      await (FontLoader('MaterialIcons')..addFont(read('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'))).load();
    });
    t.view.physicalSize = const Size(320, 100) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    HubColors.at(1);
    var index = 0;
    await t.pumpWidget(RepaintBoundary(
      key: root,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: hubTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (context, set) => FloatingNav(index: index, onTap: (i) => set(() => index = i)),
            ),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    var n = 0;
    Future<void> shot() async {
      final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
      await t.runAsync(() async {
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        await File('$out/mark-${(n++).toString().padLeft(2, '0')}.png').writeAsBytes(png!.buffer.asUint8List());
      });
    }

    await shot();
    await t.tap(find.byKey(const ValueKey('nav_2')));
    await t.pump();
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 33));
      await shot();
    }
    await t.pumpAndSettle();
    final from = t.getCenter(find.byKey(const ValueKey('nav_2'))), to = t.getCenter(find.byKey(const ValueKey('nav_0')));
    final g = await t.startGesture(from);
    for (var i = 1; i <= 12; i++) {
      await g.moveTo(Offset.lerp(from, to, i / 12)!);
      await t.pump(const Duration(milliseconds: 33));
      await shot();
    }
    await g.up();
    await t.pumpAndSettle();
    await shot();
    expect(t.takeException(), isNull);
  });
}
