import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/activity_log_screen.dart' show activityText;
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/shell/ui.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_devices.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/tool_screens_2.dart' show auditActionAr;
import 'package:gold_hub/src/tool_screens_4.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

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


  // ---------- «حذف» (shop server v202 admin_delete_device) ----------
  testWidgets('delete: on every row but this very device, both lists', (t) async {
    t.view.physicalSize = const Size(430, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final deleted = <String>[];
    final on = previewDevices().first.rules!;
    final rules = DeviceRules(
      enabled: true,
      devices: [...on.devices, {'id': 'me', 'platform': 'web', 'status': 'approved', 'current': true}],
    );
    await t.pumpWidget(
      app(
        ListView(
          children: [
            ShopDevicesCard(
              name: 'on',
              rules: rules,
              onRules: (_) {},
              onDecide: (_, _) {},
              onBlock: (_) {},
              onDelete: (d) => deleted.add('${d['id']}'),
            ),
            ShopDevicesCard(
              name: 'off',
              rules: const DeviceRules(),
              plain: previewDevices().last.plain,
              onRules: (_) {},
              onDecide: (_, _) {},
              onBlock: (_) {},
              onDelete: (d) => deleted.add('${d['device_id']}'),
            ),
          ],
        ),
      ),
    );
    final n = on.devices.length + previewDevices().last.plain.length;
    expect(find.text('حذف'), findsNWidgets(n));
    expect(find.byKey(const ValueKey('delete_me')), findsNothing);
    await t.tap(find.byKey(const ValueKey('delete_2')));
    await t.tap(find.byKey(const ValueKey('delete_4')));
    await t.tap(find.byKey(const ValueKey('delete_a1')));
    expect(deleted, ['2', '4', 'a1']);
    expect(t.takeException(), isNull);
  });

  testWidgets('delete: none without the callback, none for an employee', (t) async {
    await t.pumpWidget(app(ShopDevicesCard(
      name: 's',
      rules: previewDevices().first.rules,
      onRules: (_) {},
      onDecide: (_, _) {},
      onBlock: (_) {},
    )));
    expect(find.text('حذف'), findsNothing);
    HubPrefs.admin = false;
    HubPrefs.perms = const {'devices.decide'};
    addTearDown(() {
      HubPrefs.admin = true;
      HubPrefs.perms = const {};
    });
    await t.pumpWidget(app(ShopDevicesCard(
      name: 's2',
      rules: previewDevices().first.rules,
      onRules: (_) {},
      onDecide: (_, _) {},
      onBlock: (_) {},
      onDelete: (_) {},
    )));
    expect(find.text('حذف'), findsNothing);
    expect(find.text('موافقة'), findsOneWidget);
  });

  testWidgets('delete: asks first, then nothing runs on cancel', (t) async {
    await t.pumpWidget(app(DevicesScreen(preview: [previewDevices().last])));
    await t.pumpAndSettle();
    await t.tap(find.text('حذف').first);
    await t.pumpAndSettle();
    expect(find.textContaining('احذف هذا الجهاز من القائمة؟'), findsOneWidget);
    expect(find.textContaining('كجهاز جديد'), findsOneWidget);
    await t.tap(find.text('إلغاء'));
    await t.pumpAndSettle();
    expect(find.textContaining('احذف هذا الجهاز'), findsNothing);
  });

  test('delete question warns about a block', () {
    final q = deviceDeleteQuestion(email: 'a@x.com', blocked: true);
    expect(q, startsWith('a@x.com'));
    expect(q, contains('إذا دخل مرة ثانية بيرجع يظهر كجهاز جديد'));
    expect(q, contains('يرفع الحظر'));
    expect(deviceDeleteQuestion(email: ''), isNot(contains('الحظر')));
  });

  test('delete refusals in Arabic', () {
    PostgrestException ex(String code, String msg, [String? hint]) =>
        PostgrestException(message: msg, code: code, hint: hint);
    String ar(Object e) => shopError(deleteDeviceError(e));
    expect(
      ar(ex('PGRST202', 'Could not find the function public.admin_delete_device(p_approval, p_device)')),
      'يحتاج تحديث خادم المحل v202 أولاً',
    );
    expect(ar(ex('42501', 'own device', 'own_device')), contains('جهازك أنت'));
    expect(ar(ex('P0002', 'device not found')), contains('لم أجد هذا الجهاز'));
    expect(ar(ex('42501', 'not allowed')), isNot(contains('v202')));
    expect(deleteDeviceError(StateError('x')), isA<StateError>());
    expect(auditActionAr('device_delete'), 'حذف جهاز');
    expect(activityText('device', {'label': 'Galaxy', 'email': 'a@x.com'}), 'جهاز: Galaxy · a@x.com');
    expect(activityText('device', {'label': null, 'email': 'a@x.com'}), 'جهاز: a@x.com');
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
