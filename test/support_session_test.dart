// «رسائل الدعم» as a session (shop v201): pending → «قبول» → chat →
// «إنهاء المحادثة» (deleted, one line with how long); the developer opens one.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/support_inbox.dart';
import 'package:gold_hub/src/tool_screens_4.dart' show ServerRows;
import 'package:gold_hub/src/voice.dart';
import 'package:material_ui/material_ui.dart';

class _FakeMic extends Mic {
  @override
  Future<bool> start() async => true;
  @override
  Stream<double> get levels => const Stream.empty();
  @override
  String get wave => '';
  @override
  Future<Uint8List?> stop() async => Uint8List(4);
  @override
  Future<void> cancel() async {}
}

final _shop = HubShop('trial', 'محل تجريبي', 'SY', '', '');
const _people = [
  {'shop_id': 's1', 'shop_name': 'محل تجريبي', 'member_id': null, 'name': null, 'role': 'owner'},
  {'shop_id': 's1', 'shop_name': 'محل تجريبي', 'member_id': 'm1', 'name': 'sami', 'role': 'sales'},
];

void main() {
  Finder k(String key) => find.byKey(ValueKey(key));

  Future<void> open(WidgetTester t, List<Map<String, dynamic>> sessions) async {
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: SupportInboxScreen(preview: [ServerRows(_shop, [])], previewPeople: _people, previewSessions: sessions, mic: _FakeMic()),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('pending → accept → chat → end: gone, one line with how long', (t) async {
    await open(t, [
      {
        'id': 'r1',
        'status': 'pending',
        'shop_id': 's1',
        'shop_name': 'محل تجريبي',
        'member_id': null,
        'subject': 'السعر ما عم يتحدث',
        'requested_at': DateTime.now().subtract(const Duration(minutes: 4)).toIso8601String(),
      },
    ]);
    expect(k('supportRequests'), findsOneWidget);
    expect(k('requestsBadge'), findsOneWidget);
    expect(find.textContaining('السعر ما عم يتحدث'), findsOneWidget);
    expect(find.textContaining('منذ\u00a04\u00a0د'), findsOneWidget);

    await t.tap(k('accept_r1'));
    await t.pumpAndSettle();
    expect(k('endSession'), findsOneWidget, reason: 'the chat opened');
    expect(k('supText'), findsOneWidget);
    await t.enterText(k('supText'), 'أهلاً، شو المشكلة؟');
    await t.pump();
    await t.tap(k('supSend'));
    await t.pumpAndSettle();
    expect(find.text('أهلاً، شو المشكلة؟'), findsOneWidget);

    await t.tap(k('endSession'));
    await t.pumpAndSettle();
    expect(find.textContaining('انتهت الجلسة، شكراً لك'), findsOneWidget, reason: 'the dialog says what the shop sees');
    await t.tap(k('endConfirm'));
    await t.pumpAndSettle();
    expect(k('endSession'), findsNothing, reason: 'back at the list');
    expect(k('supportRequests'), findsNothing);
    expect(find.textContaining('أقل من دقيقة'), findsOneWidget, reason: 'the line keeps how long');
    expect(find.text('أنا: أهلاً، شو المشكلة؟'), findsNothing, reason: 'deleted');
  });

  testWidgets('an open session shows on its row; no session = no composer until «فتح جلسة»', (t) async {
    await open(t, [
      {'id': 'r2', 'status': 'active', 'shop_id': 's1', 'member_id': 'm1', 'accepted_at': DateTime.now().toIso8601String()},
    ]);
    expect(k('supportRequests'), findsNothing);
    expect(k('live_m1'), findsOneWidget);
    expect(k('live_owner'), findsNothing);

    await t.tap(k('person_owner'));
    await t.pumpAndSettle();
    expect(k('supText'), findsNothing);
    expect(k('openSession'), findsOneWidget);
    await t.tap(k('openSession'));
    await t.pumpAndSettle();
    expect(k('supText'), findsOneWidget);
    expect(k('endSession'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(k('live_owner'), findsOneWidget);
  });

  testWidgets('a server without sessions: as before', (t) async {
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: SupportInboxScreen(preview: [ServerRows(_shop, [])], previewPeople: _people, mic: _FakeMic()),
    ));
    await t.pumpAndSettle();
    await t.tap(k('person_owner'));
    await t.pumpAndSettle();
    expect(k('supText'), findsOneWidget);
    expect(k('openSession'), findsNothing);
  });

  test('how long', () {
    expect(supportDuration(20), 'أقل من دقيقة');
    expect(supportDuration(12 * 60), '12 د');
    expect(supportDuration(65 * 60), '1 س 5 د');
    expect(supportDuration(120 * 60), '2 س');
  });
}
