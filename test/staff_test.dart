import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_screen.dart';
import 'package:gold_hub/src/staff/perms.dart';
import 'package:gold_hub/src/staff/staff_home.dart';
import 'package:gold_hub/src/staff/staff_screen.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _a = HubShop('dar_dahab', 'محل أ', 'SY', 'https://shop.test', 'k', city: 'دمشق');
final _b = HubShop('shop_b', 'محل ب', 'SA', 'https://b.test', 'k', city: 'الرياض');

void _as(Set<String> perms) {
  HubPrefs.admin = false;
  HubPrefs.known = true;
  HubPrefs.name = 'موظف';
  HubPrefs.perms = perms;
}

Future<void> _show(WidgetTester t, Widget w, {Size size = const Size(420, 1800)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: hubTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: w),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(appName: 'x', packageName: 'x', version: '1', buildNumber: '1', buildSignature: '');
  });
  tearDown(() {
    HubPrefs.admin = true;
    HubPrefs.perms = const {};
    HubPrefs.readOnly = false;
    ShopLink.forgetTickets();
  });

  test('the buttons are the ones the server knows', () {
    final sql = File('supabase/migrations/20270118000000_v023_staff_permissions.sql').readAsStringSync();
    final list = RegExp(r'check \(perms <@ array\[(.*?)\]\)', dotAll: true).firstMatch(sql)!.group(1)!;
    expect(staffKeys, {for (final m in RegExp("'([a-z.]+)'").allMatches(list)) m.group(1)!});
    expect(staffKeys, hasLength(27));
    for (final (_, _, set) in staffKinds) {
      expect(staffKeys.containsAll(set), isTrue);
      for (final k in set) {
        expect(staffNeeds[k] == null || set.contains(staffNeeds[k]), isTrue, reason: k);
      }
    }
  });

  test('a button takes what it needs with it, both ways', () {
    expect(staffToggle({}, 'money.pay', true), {'money.pay', 'money.view'});
    expect(staffToggle({'chat.read', 'chat.reply', 'shop.notes'}, 'chat.read', false), {'shop.notes'});
    expect(staffKindOf({'chat.read', 'chat.reply', 'shop.status', 'shop.notes'}), 'support');
    expect(staffKindOf({'chat.read'}), 'custom');
  });

  testWidgets('support only: chats, shops and the account, nothing else', (t) async {
    _as(staffKinds.first.$3);
    await _show(t, StaffHome(hub: null, shops: [_a, _b], onSignOut: () {}), size: const Size(420, 900));
    for (final x in ['الرسائل', 'المحلات', 'حسابي']) {
      expect(find.text(x), findsWidgets, reason: x);
    }
    expect(find.text('الأعمال'), findsNothing);
    await t.tap(find.byKey(const ValueKey('nav_1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('staffShop_dar_dahab')));
    await t.pumpAndSettle();
    expect(find.text('الاشتراك'), findsNothing);
    expect(find.text('الموظفين'), findsNothing);
    expect(find.text('النشاط'), findsOneWidget);
    expect(find.text('ملاحظات الدعم'), findsOneWidget);
    for (final x in ['ملاحظة داخلية', 'الثيم', 'الفواتير', 'الصيانة والنسخة', 'إجراءات حساسة', 'رسالة لصاحب المحل']) {
      expect(find.text(x), findsNothing, reason: x);
    }
    expect(find.byKey(const ValueKey('undoArrow')), findsNothing);
  });

  testWidgets('each button alone opens something and draws without errors', (t) async {
    for (final k in staffKeys) {
      _as({k, ?staffNeeds[k]});
      await _show(t, StaffHome(key: ValueKey(k), hub: null, shops: [_a], onSignOut: () {}));
      expect(find.byKey(const ValueKey('nav_1')), findsOneWidget, reason: '$k opens a page');
      await _show(t, ShopScreen(key: ValueKey('s$k'), shop: _a, hub: null));
      expect(t.takeException(), isNull, reason: k);
      expect(find.byKey(const ValueKey('sensitiveCard')), findsNothing, reason: k);
      expect(find.text('دائم'), findsNothing, reason: k);
    }
  });

  testWidgets('no buttons: only the account page', (t) async {
    _as({});
    await _show(t, StaffHome(hub: null, shops: [_a], onSignOut: () {}));
    expect(find.byKey(const ValueKey('nav_1')), findsNothing);
    expect(find.text('لم تُفتح لك صلاحيات بعد، راجع المدير'), findsOneWidget);
  });

  testWidgets('the admin chooses the buttons of a person', (t) async {
    await _show(t, StaffScreen(shops: [_a, _b], preview: previewStaff()));
    expect(find.textContaining('دعم فقط · كل المحلات'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('person_support@example.com')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('perm_chat.close')));
    await t.pumpAndSettle();
    expect(find.text('3 من 4'), findsOneWidget);
    expect(find.textContaining('أختار بنفسي ·'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('perm_chat.read')));
    await t.pumpAndSettle();
    expect(find.text('0 من 4'), findsWidgets);
  });

  testWidgets('a new person gets a code to pass on', (t) async {
    await _show(t, StaffScreen(shops: [_a, _b], preview: previewStaff()));
    await t.tap(find.byKey(const ValueKey('addStaff')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('saveStaff')));
    await t.pumpAndSettle();
    expect(find.text('اكتب اسمه'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('staffField_الاسم')), 'سالم');
    await t.enterText(find.byKey(const ValueKey('staffField_البريد')), 'Salem@Example.com');
    await t.tap(find.byKey(const ValueKey('staffKind_tech')));
    await t.tap(find.byKey(const ValueKey('saveStaff')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('staffCodeDialog')), findsOneWidget);
    await t.tap(find.text('تم'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('addStaff')), findsOneWidget);
  });

  testWidgets('tablet: the buttons beside the list', (t) async {
    await _show(t, StaffScreen(shops: [_a, _b], preview: previewStaff(), open: 'support@example.com'), size: const Size(1180, 820));
    expect(find.byKey(const ValueKey('staffList')), findsOneWidget);
    expect(find.byKey(const ValueKey('perm_chat.read')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  group('a shop\'s server', () {
    late List<(String, Map<String, dynamic>)> calls;
    late SupabaseClient hub;
    var expireOnce = false;
    http.Response say(http.Request r, int code, Object? b) => http.Response(jsonEncode(b), code, request: r, headers: {'content-type': 'application/json; charset=utf-8'});
    final web = MockClient((r) async {
      final fn = r.url.pathSegments.last, body = r.body.isEmpty ? <String, dynamic>{} : (jsonDecode(r.body) as Map).cast<String, dynamic>();
      calls.add(('${r.url.host}/$fn', body));
      if (fn == 'shop_ticket') return say(r, 200, {'ticket': 't${calls.length}', 'sig': 's', 'seconds': 600});
      if (fn == 'staff_call' && expireOnce) {
        expireOnce = false;
        return say(r, 403, {'code': '42501', 'message': 'ticket ended', 'details': 'expired'});
      }
      if (body['p_do'] == 'admin_shops') return say(r, 200, [{'shop_id': 'u1', 'name_ar': 'أ'}]);
      return say(r, 200, []);
    });
    setUp(() {
      calls = [];
      hub = SupabaseClient('https://hub.test', 'k', httpClient: web, authOptions: const AuthClientOptions(autoRefreshToken: false));
      _as({'shop.status'});
    });

    test('an employee goes through the ticket, never straight', () => http.runWithClient(() async {
      final l = ShopLink(_a, hub);
      expect(await l.restore(), isTrue);
      expect((await l.license())!['shop_id'], 'u1');
      await l.presence();
      expect([for (final c in calls) c.$1], ['hub.test/shop_ticket', 'shop.test/staff_call', 'shop.test/staff_call']);
      expect(calls.last.$2, {'p_ticket': 't1', 'p_sig': 's', 'p_do': 'admin_presence', 'p_args': {}});
    }, () => web));

    test('an ended ticket is asked for again once', () => http.runWithClient(() async {
      final l = ShopLink(_a, hub);
      await l.restore();
      expireOnce = true;
      await l.presence();
      expect([for (final c in calls) c.$1], ['hub.test/shop_ticket', 'shop.test/staff_call', 'hub.test/shop_ticket', 'shop.test/staff_call']);
    }, () => web));
  });
}
