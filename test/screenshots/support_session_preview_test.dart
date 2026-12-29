/// Preview pictures of «رسائل الدعم» as a session (shop v201), made-up shops
/// and people: the waiting requests, then an accepted chat with «إنهاء المحادثة».
///
///   PREVIEW_DIR=… flutter test --run-skipped --tags screenshots test/screenshots/support_session_preview_test.dart
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/support_inbox.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/tool_screens_4.dart';
import 'package:gold_hub/src/voice.dart';
import 'package:material_ui/material_ui.dart';

class _Mic extends Mic {
  @override
  Future<bool> start() async => true;
  @override
  Stream<double> get levels => const Stream.empty();
  @override
  Future<Uint8List?> stop() async => Uint8List(4);
  @override
  Future<void> cancel() async {}
}

void main() {
  final out = Platform.environment['PREVIEW_DIR'] ?? '/home/claude/hubpv';
  const root = ValueKey('shot');

  setUpAll(() async {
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

  Future<void> save(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
    await t.runAsync(() async {
      final ui.Image img = await b.toImage(pixelRatio: 2);
      File('$out/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      img.dispose();
    });
  }

  testWidgets('hub: pending requests → accept → chat', (t) async {
    t.view.physicalSize = const Size(780, 1520);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    String ago(int minutes) => DateTime.now().subtract(Duration(minutes: minutes)).toIso8601String();
    final people = [
      for (final (shop, name, id, who, role) in [
        ('s1', 'محل تجريبي ١', null, null, 'owner'),
        ('s1', 'محل تجريبي ١', 'm1', 'sami', 'sales'),
        ('s2', 'محل تجريبي ٢', null, null, 'owner'),
      ])
        {'shop_id': shop, 'shop_name': name, 'member_id': id, 'name': who, 'role': role},
    ];
    final sessions = [
      {'id': 'r1', 'status': 'pending', 'shop_id': 's1', 'shop_name': 'محل تجريبي ١', 'member_id': null, 'subject': 'سعر عيار 21 ما عم يتحدث', 'requested_at': ago(6)},
      {'id': 'r2', 'status': 'pending', 'shop_id': 's2', 'shop_name': 'محل تجريبي ٢', 'member_id': null, 'subject': null, 'requested_at': ago(2)},
      {'id': 'r3', 'status': 'active', 'shop_id': 's1', 'shop_name': 'محل تجريبي ١', 'member_id': 'm1', 'accepted_at': ago(9)},
    ];
    final rows = [
      {'id': 'x1', 'shop_id': 's1', 'shop_name': 'محل تجريبي ١', 'member_id': 'm1', 'member_name': 'sami', 'member_role': 'sales', 'from_developer': false, 'created_at': ago(8), 'read_at': ago(7), 'body': 'كيف بضيف موظف جديد؟'},
      {'id': 'x2', 'shop_id': 's1', 'shop_name': 'محل تجريبي ١', 'member_id': 'm1', 'member_name': 'sami', 'member_role': 'sales', 'from_developer': true, 'created_at': ago(7), 'body': 'من الإعدادات ← الفريق ← إضافة'},
    ];
    await t.pumpWidget(RepaintBoundary(
      key: root,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: hubTheme(),
        builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: SupportInboxScreen(preview: [ServerRows(HubShop('a', 'محلات تجريبية', 'SY', '', ''), rows)], previewPeople: people, previewSessions: sessions, mic: _Mic()),
      ),
    ));
    await save(t, 'hub_1_pending');
    await t.tap(find.byKey(const ValueKey('accept_r1')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('supText')), 'أهلاً وسهلاً، معك الدعم الفني. كيف فيني ساعدك؟');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('supSend')));
    await save(t, 'hub_2_chat');
    await t.tap(find.byKey(const ValueKey('endSession')));
    await save(t, 'hub_3_end');
  });
}
