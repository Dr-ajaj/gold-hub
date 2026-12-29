// «الرسائل» (2026-12-30): the head counts what is listed (messages and chat
// requests apart), «تم القراءة» / «قراءة الكل» / opening clear the dot (on
// every server, v182 or not), chat and device requests show on home, a tap on
// a notification opens that chat, the pulse is light (no overlap, quiet in the
// background, no redraw when nothing changed), «طلبات الأجهزة» decide.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/push_open.dart';
import 'package:gold_hub/src/shell/sections.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/support_inbox.dart';
import 'package:gold_hub/src/support_pulse.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/tool_screens_4.dart';
import 'package:material_ui/material_ui.dart';

final _shop = HubShop('trial', 'محل تجريبي', 'SY', '', '');

Map<String, dynamic> _msg(String id, String body, int minutesAgo, {String? member, bool dev = false}) => {
  'id': id,
  'shop_id': 's1',
  'shop_name': 'محل تجريبي',
  'member_id': member,
  'member_name': member == null ? null : 'sami',
  'member_role': member == null ? 'owner' : 'sales',
  'body': body,
  'from_developer': dev,
  'created_at': DateTime.now().subtract(Duration(minutes: minutesAgo)).toUtc().toIso8601String(),
};

const _people = [
  {'shop_id': 's1', 'shop_name': 'محل تجريبي', 'member_id': null, 'name': null, 'role': 'owner'},
  {'shop_id': 's1', 'shop_name': 'محل تجريبي', 'member_id': 'm1', 'name': 'sami', 'role': 'sales'},
];

Widget _app(Widget home) =>
    MaterialApp(theme: hubTheme(), locale: const Locale('ar'), supportedLocales: const [Locale('ar')], localizationsDelegates: GlobalMaterialLocalizations.delegates, home: home);

void main() {
  Finder k(String key) => find.byKey(ValueKey(key));
  setUp(() {
    SupportReads.reset();
    SupportReads.memoryOnly = true;
  });

  test('the head says what waits, messages and requests apart', () {
    expect(messagesMeta(0, 0), 'لا يوجد ما ينتظر الرد');
    expect(messagesMeta(1, 1), 'رسالة غير مقروءة · طلب محادثة');
    expect(messagesMeta(2, 0), 'رسالتان غير مقروءتين');
    expect(messagesMeta(3, 2), '3 رسائل غير مقروءة · طلبا محادثة');
    expect(messagesMeta(0, 1), 'طلب محادثة');
  });

  test('read marks: up to the newest read message, per conversation', () async {
    final owner = [_msg('a', 'مرحبا', 10), _msg('b', 'السعر', 5)];
    final staff = [_msg('c', 'سؤال', 3, member: 'm1')];
    await SupportReads.mark('trial', owner);
    expect(supportUnread(owner), 0);
    // read again from the server (no read_at there: a server before v182)
    final again = [
      for (final m in [...owner, ...staff]) {...m}..remove('read_at'),
    ];
    SupportReads.apply('trial', again);
    expect(supportUnread(again.where((m) => m['member_id'] == null).toList()), 0);
    expect(supportUnread(again.where((m) => m['member_id'] == 'm1').toList()), 1, reason: 'another conversation');
    final newer = [...again, _msg('d', 'جديد', 0)];
    SupportReads.apply('trial', newer);
    expect(supportUnread(newer.where((m) => m['member_id'] == null).toList()), 1, reason: 'a message after the mark');
    expect(SupportReads.apply('other', [_msg('a', 'مرحبا', 10)]).single['read_at'], isNull, reason: 'another shop');
  });

  test('a ring says where to go; an older ring by its title', () {
    final a = hubOpenFrom({'open': 'support', 'shop': 'saudi_base', 'shop_uuid': 'u1', 'member': 'm1'})!;
    expect((a.support, a.shop, a.shopUuid, a.member), (true, 'saudi_base', 'u1', 'm1'));
    expect(hubOpenFrom({'kind': 'device', 'shop': 'x'})!.open, 'device_requests');
    final b = hubOpenFrom({}, title: 'رسالة دعم · دار دهب')!;
    expect((b.open, b.shopName), ('support', 'دار دهب'));
    expect(hubOpenFrom({}, title: 'جهاز جديد · مجوهرات الجود')!.open, 'device_requests');
    expect(hubOpenFrom({}, title: 'عطل جديد'), isNull);
    expect(hubOpenFrom({'open': 'support', 'member': 'null'})!.member, isNull);
  });

  group('the pulse', () {
    test('never two looks at once; nothing while away; one on coming back', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final gate = Completer<SupportPulseData>();
      var calls = 0, got = 0;
      final p = SupportPulse(
        read: () {
          calls++;
          return gate.future;
        },
        onData: (_) => got++,
      );
      p.start();
      final first = p.beat();
      await p.beat(); // still busy: skipped
      expect(calls, 1);
      gate.complete(const SupportPulseData());
      await first;
      expect(got, 1);
      // in the background: no look
      final b = TestWidgetsFlutterBinding.instance;
      b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await p.beat();
      expect(calls, 1);
      b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      b.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(calls, 2, reason: 'one look on coming back');
      p.stop();
      await p.beat();
      expect(calls, 2, reason: 'stopped');
    });

    test('a look that hangs gives up; the next one runs', () async {
      var calls = 0;
      final p = SupportPulse(
        read: () {
          calls++;
          return calls == 1 ? Completer<SupportPulseData>().future : Future.value(const SupportPulseData());
        },
        onData: (_) {},
        giveUp: const Duration(milliseconds: 20),
      );
      await p.beat();
      await p.beat();
      expect(calls, 2);
      p.stop();
    });

    test('the same look twice has the same signature (no redraw)', () {
      final a = SupportPulseData(
        support: [
          ServerRows(_shop, [_msg('a', 'x', 1)]),
        ],
      );
      final b = SupportPulseData(
        support: [
          ServerRows(_shop, [_msg('a', 'x', 1)]),
        ],
      );
      expect(a.signature, b.signature);
      final c = SupportPulseData(
        support: [
          ServerRows(_shop, [_msg('a', 'x', 1)..['read_at'] = 'now']),
        ],
      );
      expect(a.signature == c.signature, isFalse, reason: 'read changes it');
    });
  });

  group('«رسائل الدعم»', () {
    Future<void> open(WidgetTester t, List<Map<String, dynamic>> rows, {String? openShop, String? openMember}) async {
      t.view.physicalSize = const Size(420, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
          home: SupportInboxScreen(preview: [ServerRows(_shop, rows)], previewPeople: _people, openShop: openShop, openMember: openMember),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('«تم القراءة» clears one conversation, «قراءة الكل» the rest', (t) async {
      await open(t, [_msg('a', 'مرحبا', 10), _msg('b', 'السعر', 5), _msg('c', 'سؤال', 3, member: 'm1')]);
      expect(find.byType(Badge), findsNWidgets(2));
      expect(k('readAll'), findsOneWidget);
      await t.tap(k('read_m1'));
      await t.pumpAndSettle();
      expect(find.byType(Badge), findsOneWidget);
      await t.tap(k('readAll'));
      await t.pumpAndSettle();
      expect(find.byType(Badge), findsNothing);
      expect(k('readAll'), findsNothing, reason: 'nothing left to read');
    });

    testWidgets('opening a conversation clears its dot on the way back', (t) async {
      await open(t, [_msg('a', 'مرحبا', 10)]);
      expect(find.byType(Badge), findsOneWidget);
      await t.tap(k('person_owner'));
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byType(Badge), findsNothing);
    });

    testWidgets('a tap on a notification opens that conversation', (t) async {
      await open(
        t,
        [_msg('a', 'مرحبا', 10), _msg('c', 'سؤال من الموظف', 3, member: 'm1')],
        openShop: 'trial',
        openMember: 'm1',
      );
      expect(find.byType(SupportChatScreen), findsOneWidget);
      expect(find.text('سؤال من الموظف'), findsWidgets);
    });
  });

  group('home and «الرسائل» (preview)', () {
    Future<void> home(WidgetTester t, int section) async {
      t.view.physicalSize = const Size(390, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        _app(HomeScreen(hub: null, preview: [HubShop('dar_dahab', 'دار دهب', 'SY', '', ''), HubShop('test_shop', 'محل تجربة', 'SA', '', '')], onSignOut: () {}, initialSection: section)),
      );
      await t.pumpAndSettle();
    }

    testWidgets('the request is listed under the head that counts it', (t) async {
      await home(t, pageMessages);
      expect(k('msgRequests'), findsOneWidget);
      expect(k('msgRequest_pr1'), findsOneWidget);
      expect(find.textContaining('لا أستطيع إضافة فرع جديد'), findsOneWidget);
      expect(find.textContaining('طلب محادثة'), findsWidgets);
      expect(find.text('رسالتان غير مقروءتين · طلب محادثة'), findsOneWidget);
      expect(k('msgDevice_dr1'), findsOneWidget);
    });

    testWidgets('home: the chat request and the device request need action', (t) async {
      await home(t, pageHome);
      expect(find.textContaining('طلب محادثة · محل تجربة'), findsOneWidget);
      expect(find.textContaining('طلب موافقة جهاز · محل تجربة'), findsOneWidget);
    });

    testWidgets('a tap on a device ring opens «طلبات الأجهزة»', (t) async {
      await home(t, pageHome);
      hubOpen.value = const HubOpenTarget('device_requests', shopName: 'محل تجربة');
      await t.pumpAndSettle();
      expect(k('deviceRequests_محل تجربة'), findsOneWidget);
      expect(find.textContaining('موظف جديد، جهاز الكاشير'), findsOneWidget);
    });
  });

  testWidgets('«طلبات الأجهزة»: approve takes it off the list', (t) async {
    t.view.physicalSize = const Size(420, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(DevicesScreen(preview: previewDevices(), previewRequests: previewDeviceRequests())));
    await t.pumpAndSettle();
    expect(k('deviceRequest_dr1'), findsOneWidget);
    expect(find.textContaining('مرات اليوم'), findsOneWidget);
    await t.tap(k('approveRequest_dr1'));
    await t.pumpAndSettle();
    expect(k('deviceRequest_dr1'), findsNothing);
    expect(find.text('قُبل الجهاز'), findsOneWidget);
  });
}
