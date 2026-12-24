import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/activity_log_screen.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _fonts() async {
  final files = [
    for (final w in ['Regular', 'Medium', 'Bold'])
      File('assets/fonts/IBMPlexSansArabic-$w.ttf'),
  ];
  for (final family in ['Roboto', 'FlutterTest', 'IBM Plex Sans Arabic']) {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await l.load();
  }
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await l.load();
  }
}

void main() {
  testWidgets('delete and clear only, after confirming', (t) async {
    t.view.physicalSize = const Size(780, 1500);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final rows = previewActivity();
    final deleted = <String>[];
    final cleared = <DateTime>[];
    final key = GlobalKey();
    await t.runAsync(_fonts);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: hubTheme(),
          builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
          home: ActivityLogScreen(
            shopName: 'دار دهب',
            load: () async => rows,
            delete: (id) async => deleted.add(id),
            clear: (b) async => cleared.add(b),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('امحي'), findsNWidgets(3));
    expect(find.text('عدّل'), findsNothing);
    final shot = Platform.environment['SHOT'];
    if (shot != null) {
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File(shot).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    await t.tap(find.text('امحي').first);
    await t.pumpAndSettle();
    await t.tap(find.text('إلغاء'));
    await t.pumpAndSettle();
    expect(deleted, isEmpty);
    await t.tap(find.text('امحي').first);
    await t.pumpAndSettle();
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(deleted, ['1']);
    await t.tap(find.text('فضّي السجل كلّه'));
    await t.pumpAndSettle();
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(cleared.single.isAfter(DateTime.now()), isTrue);
  });
}
