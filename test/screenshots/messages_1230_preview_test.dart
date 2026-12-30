/// Preview pictures of «الرسائل» (2026-12-30): the read controls, the chat
/// request on home and on «الرسائل», «طلبات الأجهزة». Made-up people. Skipped
/// normally:
///
///   PREVIEW_DIR=… flutter test --run-skipped --tags screenshots test/screenshots/messages_1230_preview_test.dart
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shell/sections.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/support_inbox.dart';
import 'package:gold_hub/src/support_pulse.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/tool_screens_4.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final out = Platform.environment['PREVIEW_DIR'] ?? '/home/claude/hubpv';
  const root = ValueKey('shot');
  final shops = [HubShop('dar_dahab', 'دار دهب', 'SY', '', ''), HubShop('test_shop', 'محل تجربة', 'SA', '', '')];

  setUpAll(() async {
    SupportReads.memoryOnly = true;
    Directory(out).createSync(recursive: true);
    final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
    for (final fam in ['IBM Plex Sans Arabic', 'Roboto', 'FlutterTest', 'Ahem']) {
      final l = FontLoader(fam);
      for (final w in ['Regular', 'Medium', 'Bold']) {
        l.addFont(File('assets/fonts/IBMPlexSansArabic-$w.ttf').readAsBytes().then(ByteData.sublistView));
      }
      await l.load();
    }
    await (FontLoader('MaterialIcons')..addFont(File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytes().then(ByteData.sublistView))).load();
  });

  Widget app(Widget home) => RepaintBoundary(
    key: root,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: hubTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
      home: home,
    ),
  );

  Future<void> save(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
    await t.runAsync(() async {
      final ui.Image img = await b.toImage(pixelRatio: 2);
      File('$out/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      img.dispose();
    });
  }

  void phone(WidgetTester t, [double h = 900]) {
    t.view.physicalSize = Size(390 * 2, h * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
  }

  String ago(int m) => DateTime.now().subtract(Duration(minutes: m)).toUtc().toIso8601String();
  Map<String, dynamic> msg(String id, String body, int m, {String? member}) => {
    'id': id,
    'shop_id': 'u2',
    'shop_name': 'محل تجربة',
    'member_id': member,
    'member_name': member == null ? null : 'sami',
    'member_role': member == null ? 'owner' : 'sales',
    'body': body,
    'from_developer': false,
    'created_at': ago(m),
  };

  testWidgets('1 messages list with «قراءة الكل» and «تم القراءة»', (t) async {
    phone(t, 760);
    SupportReads.reset();
    await t.pumpWidget(app(SupportInboxScreen(
      preview: [ServerRows(shops[1], [msg('a', 'السعر لا يتحدّث منذ الصباح', 12), msg('b', 'وأريد إضافة موظف', 9), msg('c', 'لا أرى الفاتورة', 4, member: 'm1')])],
      previewPeople: const [
        {'shop_id': 'u2', 'shop_name': 'محل تجربة', 'member_id': null, 'name': null, 'role': 'owner'},
        {'shop_id': 'u2', 'shop_name': 'محل تجربة', 'member_id': 'm1', 'name': 'sami', 'role': 'sales'},
      ],
      previewSessions: [previewChatRequests().single.x],
    )));
    await save(t, 'hub_1_messages_read_controls');
    await t.tap(find.byKey(const ValueKey('read_m1')));
    await save(t, 'hub_2_messages_one_read');
  });

  testWidgets('3 «الرسائل» page: the head counts what is listed', (t) async {
    phone(t, 1100);
    await t.pumpWidget(app(HomeScreen(hub: null, preview: shops, onSignOut: () {}, initialSection: pageMessages)));
    await save(t, 'hub_3_messages_page_requests');
  });

  testWidgets('4 home: chat and device requests need action', (t) async {
    phone(t, 1500);
    await t.pumpWidget(app(HomeScreen(hub: null, preview: shops, onSignOut: () {}, initialSection: pageHome)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('attention')));
    await save(t, 'hub_4_home_requests');
  });

  testWidgets('5 «طلبات الأجهزة»', (t) async {
    phone(t, 1150);
    await t.pumpWidget(app(DevicesScreen(preview: previewDevices(), previewRequests: previewDeviceRequests())));
    await save(t, 'hub_5_device_requests');
  });
}
