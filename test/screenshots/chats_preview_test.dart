/// Preview pictures of «رسائل الدعم», made-up people. Skipped normally:
///
///   PREVIEW_DIR=… PHOTO=<jpg> flutter test --run-skipped --tags screenshots test/screenshots/chats_preview_test.dart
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
  static double _s(int i) => const [.2, .7, .4, 1.0, .8, .3, .9, .5, .75, .15, .6, .95, .35][i % 13];
  @override
  Future<bool> start() async => true;
  @override
  Stream<double> get levels => Stream.periodic(const Duration(milliseconds: 90), _s);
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

  testWidgets('chats', (t) async {
    t.view.physicalSize = const Size(824, 1700);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final photo = File(Platform.environment['PHOTO']!).readAsBytesSync();
    String at(int minutes) => DateTime.now().subtract(Duration(minutes: minutes)).toIso8601String();
    Map<String, dynamic> m(String id, String? who, bool dev, int minutes, String body, [Map<String, dynamic> more = const {}]) => {
      'id': id, 'shop_id': 'u1', 'shop_name': 'العميل رقم 1', 'member_id': who, 'member_name': who == null ? null : 'maria', 'member_role': who == null ? null : 'sales',
      'from_developer': dev, 'created_at': at(minutes), 'read_at': dev || minutes > 30 ? at(1) : null, 'body': body, ...more,
    };
    final rows = [
      m('o', null, false, 180, 'تم، شكراً لك'),
      m('1', 'm2', true, 24, 'مرحباً ماريا، كيف يمكنني مساعدتك؟'),
      m('2', 'm2', false, 21, 'صورة الخاتم لا تظهر في التطبيق', {'media_kind': 'image', 'bytes': photo}),
      m('3', 'm2', true, 18, 'أرسلي لي رقم القطعة من فضلك', {'reply_to': '2'}),
      m('4', 'm2', false, 12, '', {'media_kind': 'voice', 'bytes': Uint8List(4), 'seconds': 7, 'media_wave': '3a5fc279b13d6e8f4a2c97b5e1486da3'}),
      m('5', 'm2', false, 11, 'رقمها 1042', {'reply_to': '3'}),
    ];
    final people = [
      for (final (id, name, role) in [(null, null, 'owner'), ('m1', 'salem', 'manager'), ('m2', 'maria', 'sales'), ('m3', 'raju', 'sales')])
        {'shop_id': 'u1', 'shop_name': 'العميل رقم 1', 'member_id': id, 'name': name, 'role': role},
    ];
    await t.pumpWidget(RepaintBoundary(
      key: root,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: hubTheme(),
        builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: SupportInboxScreen(preview: [ServerRows(HubShop('a', 'العميل رقم 1', 'SA', '', ''), rows)], previewPeople: people, mic: _Mic()),
      ),
    ));
    await t.pumpAndSettle();
    Future<void> snap(String name) async {
      await t.runAsync(() async {
        for (final e in find.byType(Image).evaluate().toList()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await t.pump(const Duration(milliseconds: 60));
      await t.runAsync(() async {
        final img = await t.renderObject<RenderRepaintBoundary>(find.byKey(root)).toImage(pixelRatio: 2);
        File('$out/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    await snap('hub_1list');
    await t.tap(find.byKey(const ValueKey('person_m2')));
    await t.pumpAndSettle();
    await snap('hub_2chat');
    await t.tap(find.byKey(const ValueKey('supMic')));
    await t.pump();
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await snap('hub_3record');
    await t.tap(find.byKey(const ValueKey('supDiscard')));
    await t.pumpAndSettle();
    Navigator.of(t.element(find.byType(SupportChatScreen))).pop();
    await t.pumpAndSettle();
    for (final (name, size) in [('hub_4laptop', const Size(1366, 800)), ('hub_5land', const Size(915, 412))]) {
      t.view.physicalSize = size * 2;
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('person_m2')));
      await t.pumpAndSettle();
      await snap(name);
    }
  });
}
