import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/mfa_screens.dart';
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

Widget _qr() => Center(
  child: Container(
    width: 190, height: 190, padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
    child: GridView.count(
      crossAxisCount: 17, physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero,
      children: [for (var i = 0; i < 289; i++) ColoredBox(color: (i * 7 + i ~/ 17 * 5) % 3 == 0 ? Colors.black : Colors.white)],
    ),
  ),
);

void main() {
  testWidgets('second code screens', (t) async {
    t.view.physicalSize = const Size(780, 1500);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.runAsync(_fonts);
    final shot = Platform.environment['SHOT'];
    Future<void> show(String name, Widget home) async {
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
        key: ValueKey(name), debugShowCheckedModeBanner: false, theme: hubTheme(),
        builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
        home: home,
      )));
      await t.pumpAndSettle();
      if (shot == null) return;
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$shot/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    await show('code', MfaCard(title: 'رمز التحقق', server: 'قاعدة البيانات', children: [
      const CodeField(),
      const SizedBox(height: 22),
      FilledButton(onPressed: () {}, child: const Text('تأكيد')),
    ]));
    await show('enroll', MfaCard(title: 'تفعيل رمز التحقق', server: 'دار دهب · الجهاز الأول', children: [
      _qr(),
      const SizedBox(height: 14),
      TextButton.icon(onPressed: () {}, icon: const Icon(Icons.copy, size: 18), label: const Text('نسخ المفتاح')),
      const SizedBox(height: 14),
      const CodeField(),
      const SizedBox(height: 22),
      FilledButton(onPressed: () {}, child: const Text('تفعيل')),
    ]));
  });
}
