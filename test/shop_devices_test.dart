import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shell/ui.dart';
import 'package:gold_hub/src/shop_devices.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/tool_screens_4.dart';
import 'package:material_ui/material_ui.dart';

/// «حماية الأجهزة» (v157): the switch, the limits and the decisions.
void main() {
  Widget app(Widget child) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: hubTheme(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: Scaffold(body: child),
      ),
    ),
  );

  test('server answer', () {
    final r = DeviceRules.fromJson({
      'enabled': true,
      'staff_limit': 1,
      'without_device': 2,
      'devices': [
        {'id': 'a', 'platform': 'web'},
      ],
    });
    expect((r.enabled, r.staff, r.shop, r.withoutDevice), (true, 1, null, 2));
    expect(deviceLabel(r.devices.single), 'متصفح (ويب)');
    expect(r.copyWith(staff: (null,)).staff, isNull);
    expect(r.copyWith(shop: (4,)).staff, 1);
  });

  test('withoutDeviceEmail drops the developer own devices', () {
    final rows = [
      {'id': 'a', 'email': 'dev@dr-ajaj.com'},
      {'id': 'b', 'email': 'owner@shop.com'},
      {'id': 'c', 'email': 'Dev@Dr-Ajaj.com'},
      {'id': 'd'},
    ];
    expect(
      [for (final d in withoutDeviceEmail(rows, 'dev@dr-ajaj.com')) d['id']],
      ['b', 'd'],
    );
    // No developer e-mail known: keep everything.
    expect(withoutDeviceEmail(rows, null).length, 4);
    expect(withoutDeviceEmail(rows, '  ').length, 4);
  });

  testWidgets('decisions, limits and the switch reach the callbacks', (
    t,
  ) async {
    t.view.physicalSize = const Size(430, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final calls = <String>[];
    await t.pumpWidget(
      app(
        ShopDevicesCard(
          name: 's',
          rules: previewDevices().first.rules,
          onRules: (r) => calls.add('${r.enabled} ${r.shop} ${r.staff}'),
          onDecide: (d, ok) => calls.add('${d['id']} $ok'),
          onBlock: (_) {},
        ),
      ),
    );
    await t.tap(find.text('موافقة'));
    await t.tap(find.text('رفض'));
    await t.tap(find.text('فك الحظر'));
    await t.tap(find.text('حظر').first);
    await t.tap(find.byType(MiniSwitch));
    await t.tap(find.text('أجهزة الموظف'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('staffPlus')));
    await t.tap(find.byKey(const ValueKey('staffSave')));
    await t.pumpAndSettle();
    expect(calls, [
      '1 true',
      '1 false',
      '4 true',
      '2 false',
      'false 5 1',
      'true 5 2',
    ]);
  });

  testWidgets('off: no limits, only the developer block', (t) async {
    await t.pumpWidget(app(DevicesScreen(preview: [previewDevices().last])));
    await t.pumpAndSettle();
    expect(find.text('أجهزة المحل'), findsNothing);
    expect(find.text('حظر'), findsNWidgets(2));
  });

  testWidgets('screen', (t) async {
    t.view.physicalSize = const Size(430, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final out = Platform.environment['PREVIEW_DIR'];
    if (out != null) await t.runAsync(_fonts);
    HubColors.apply(true);
    await t.pumpWidget(app(DevicesScreen(preview: previewDevices())));
    await t.pumpAndSettle();
    expect(find.text('دار دهب'), findsOneWidget);
    if (out == null) return;
    final b = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    await t.runAsync(() async {
      final ui.Image im = await b.toImage(pixelRatio: 2);
      final png = await im.toByteData(format: ui.ImageByteFormat.png);
      File('$out/hub_devices.png').writeAsBytesSync(png!.buffer.asUint8List());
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
