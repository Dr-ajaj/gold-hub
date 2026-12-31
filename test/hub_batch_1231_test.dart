import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/alert_store.dart';
import 'package:gold_hub/src/alerts.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/message_time.dart';
import 'package:gold_hub/src/plans.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/push_screen.dart';
import 'package:gold_hub/src/push_setup.dart';
import 'package:gold_hub/src/server_care.dart';
import 'package:gold_hub/src/shop/karats_card.dart';
import 'package:gold_hub/src/shop/records_tabs.dart';
import 'package:gold_hub/src/shop_devices.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_lists.dart';
import 'package:gold_hub/src/shop_screen.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/tool_screens.dart';
import 'package:gold_hub/src/tool_screens_2.dart';
import 'package:gold_hub/src/tool_screens_4.dart';
import 'package:material_ui/material_ui.dart';

/// The batch of 2026-12-31.
void main() {
  final now = DateTime(2027, 1, 1, 12);
  Finder key(String k) => find.byKey(ValueKey(k));
  final many = [
    for (var i = 0; i < 24; i++)
      HubShop('s$i', 'محل رقم $i', i.isEven ? 'SA' : 'SY', '', ''),
  ];

  Future<void> show(WidgetTester t, Widget w, [Size size = const Size(390, 1600)]) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: hubTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: w is Scaffold ? w : Scaffold(body: w),
      ),
    );
    await t.pumpAndSettle();
  }

  setUp(() => AlertStore.items = {});
  tearDown(() {
    HubPrefs.admin = true;
    HubPrefs.perms = const {};
  });

  group('alerts', () {
    HubAlert a(String t, [String mark = '', String detail = 'd']) =>
        HubAlert('دار', AlertLevel.warning, t, detail, mark: mark);

    test('a counting text keeps the same alert; the next due date is a new one', () {
      HubAlert bill(String due, DateTime at) => billingAlerts([
        {'shop_id': 'x', 'next_due': due},
      ], const {'x': 'دار'}, at).single;
      expect(bill('2027-01-04', now).id, bill('2027-01-04', now.add(const Duration(days: 2))).id);
      expect(bill('2027-01-04', now).id, isNot(bill('2027-02-04', DateTime(2027, 2, 1)).id));
    });

    test('deleted stays hidden, put off comes back at its time', () {
      final m = seenAlerts({}, [a('x', '1')], now, connected: (_) => true);
      final x = m.values.single;
      expect(alertShown(x, now), isTrue);
      expect(alertShown(x.marked(AlertMark.deleted, now), now), isFalse);
      final later = x.marked(AlertMark.later, now, until: now.add(const Duration(hours: 3)));
      expect(alertShown(later, now.add(const Duration(hours: 2))), isFalse);
      expect(alertShown(later, now.add(const Duration(hours: 3))), isTrue);
    });

    test('over only when its shop was read; without a mark it is new when back', () {
      var m = seenAlerts({}, [a('x')], now, connected: (_) => true);
      m = {for (final x in m.values) x.id: x.marked(AlertMark.deleted, now)};
      expect(seenAlerts(m, [], now, connected: (_) => false).values.single.over, isFalse);
      m = seenAlerts(m, [], now, connected: (_) => true);
      expect(m.values.single.over, isTrue);
      m = seenAlerts(m, [a('x')], now.add(const Duration(days: 1)), connected: (_) => true);
      expect(m.values.single.state, AlertMark.open);
    });

    test('phone and iPad: the later decision wins, both keep their own', () {
      final base = seenAlerts({}, [a('x', '1'), a('y', '1')], now, connected: (_) => true);
      final phone = {...base, a('x', '1').id: base[a('x', '1').id]!.marked(AlertMark.deleted, now.add(const Duration(minutes: 1)))};
      final pad = {...base, a('y', '1').id: base[a('y', '1').id]!.marked(AlertMark.read, now.add(const Duration(minutes: 2)))};
      final m = mergeAlerts(phone, pad);
      expect(m[a('x', '1').id]!.state, AlertMark.deleted);
      expect(m[a('y', '1').id]!.state, AlertMark.read);
      expect(AlertStore.encode(AlertStore.decode(AlertStore.encode(m))), AlertStore.encode(m));
    });

    testWidgets('swipe either way shows the three buttons; delete, history, back', (t) async {
      await show(t, AlertsScreen(preview: previewSnapshots), const Size(390, 844));
      final rows = find.byWidgetPredicate((w) => '${w.key}'.contains('alert_'));
      final n = rows.evaluate().length;
      expect(n, greaterThan(1));
      for (final dx in [-220.0, 220.0]) {
        await t.drag(rows.first, Offset(dx, 0));
        await t.pumpAndSettle();
        expect(key('swipe_later'), findsOneWidget);
        expect(key('swipe_read'), findsOneWidget);
        await t.drag(rows.first, Offset(-dx, 0));
        await t.pumpAndSettle();
      }
      await t.drag(rows.first, const Offset(220, 0));
      await t.pumpAndSettle();
      await t.tap(key('swipe_delete'));
      await t.pumpAndSettle();
      expect(rows.evaluate().length, n - 1);

      // Held: the same three in a list; 3 hours.
      await t.longPress(rows.first);
      await t.pumpAndSettle();
      await t.tap(key('opt_later'));
      await t.pumpAndSettle();
      for (final h in ['1', '3', '8']) {
        expect(key('opt_$h'), findsOneWidget);
      }
      await t.tap(key('opt_3'));
      await t.pumpAndSettle();
      expect(rows.evaluate().length, n - 2);

      await t.tap(key('alertHistory'));
      await t.pumpAndSettle();
      expect(find.text('محذوف'), findsOneWidget);
      expect(find.textContaining('مؤجّل حتى'), findsOneWidget);
      await t.tap(find.text('إرجاع').first);
      await t.pumpAndSettle();
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
      expect(rows.evaluate().length, n - 1);
      expect(t.takeException(), isNull);
    });
  });

  group('shops lists', () {
    test('search by name or city; one group per country', () {
      expect(findShops(many, '23').single.id, 's23');
      expect([for (final g in shopGroups(many)) g.$1], ['السعودية', 'سوريا']);
    });

    for (final size in [const Size(390, 1600), const Size(1180, 820)]) {
      testWidgets('24 shops as chips stay short, open and search: $size', (t) async {
        String? picked;
        await show(t, StatefulBuilder(
          builder: (c, set) => SingleChildScrollView(
            child: ShopChips(
              shops: many,
              lead: const [('all', 'كل المحلات')],
              selected: picked ?? 'all',
              onPick: (id) => set(() => picked = id),
            ),
          ),
        ), size);
        expect(find.byType(ChoicePill), findsNWidgets(1 + 2 * (8 + 1)));
        await t.tap(key('more_السعودية'));
        await t.pumpAndSettle();
        expect(find.byType(ChoicePill), findsNWidgets(1 + 13 + 9));
        await t.tap(key('shopSearch'));
        await t.pumpAndSettle();
        await t.enterText(key('shopSearchField'), 'رقم 23');
        await t.pumpAndSettle();
        await t.tap(key('pick_s23'));
        await t.pumpAndSettle();
        expect(picked, 's23');
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('messages: search, and a time for the message', (t) async {
      await show(t, BroadcastScreen(shops: many));
      expect(key('shopSearch'), findsOneWidget);
      await t.tap(key('time_120'));
      await t.pumpAndSettle();
      expect(find.textContaining('ثم تختفي وحدها'), findsOneWidget);
      await t.tap(key('time_custom'));
      await t.pumpAndSettle();
      await t.tap(key('unit_d'));
      await t.pumpAndSettle();
      expect(find.text('3 أيام'), findsOneWidget);
      await t.tap(key('timeDone'));
      await t.pumpAndSettle();
      expect(find.text('3 أيام'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('payments of 24 shops: one line each until pressed', (t) async {
      await show(t, PaymentsScreen(shops: many, preview: (const [], [
        {'id': 7, 'shop_id': 's0', 'amount': 500, 'currency': 'USD', 'paid_on': '2026-12-20', 'period_note': 'تجربة'},
      ])));
      expect(find.text('سجّل دفعة'), findsNothing);
      await t.tap(key('payCard_s0'));
      await t.pumpAndSettle();
      expect(find.text('سجّل دفعة'), findsOneWidget);
      await t.tap(key('deletePayment_7'));
      await t.pumpAndSettle();
      expect(find.textContaining('500 USD بتاريخ 2026-12-20 (تجربة)'), findsOneWidget);
    });
  });

  testWidgets('delete a payment or an invoice: the admin only', (t) async {
    final shop = HubShop('dar_dahab', 'دار دهب', 'SY', '', '');
    Finder del() => find.byWidgetPredicate((w) => '${w.key}'.contains('deletePayment_'));
    for (final admin in [true, false]) {
      HubPrefs.admin = admin;
      HubPrefs.perms = const {'money.view', 'money.pay'};
      await show(t, PaymentsScreen(key: ValueKey('p$admin'), shops: [shop], preview: previewBilling));
      expect(del(), admin ? findsWidgets : findsNothing);
      await show(t, ShopReceiptsTab(key: ValueKey('r$admin'), shop: shop, hub: null));
      expect(del(), admin ? findsWidgets : findsNothing);
    }
  });

  group('packages by market', () {
    test('an older hub server: every shop sees them all', () {
      final old = [Plan.fromRow({'id': 'a', 'name': 'A'})];
      expect(plansFor(old, 'SY'), old);
      expect(plansFor(old, 'SA'), old);
      final all = [...previewPlans, ...previewSyrianPlans];
      expect([for (final p in plansFor(all, 'SY')) p.currency], ['USD', 'USD']);
      expect(plansFor(all, 'SA').length, 4);
    });

    for (final size in [const Size(390, 1600), const Size(1180, 820)]) {
      testWidgets('two sections: $size', (t) async {
        await show(t, const PlansScreen(), size);
        expect(find.text('باقات السوق السعودي'), findsOneWidget);
        expect(find.text('باقات السوق السوري'), findsOneWidget);
        await t.tap(key('plan_sy_basic'));
        await t.pumpAndSettle();
        expect(key('planCurrency'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('a move takes the other market\'s package off and asks for one', (t) async {
      await show(t, ShopScreen(shop: HubShop('x', 'محل', 'SA', '', ''), hub: null), const Size(820, 3600));
      expect(key('package_diamond'), findsOneWidget);
      await t.ensureVisible(key('moveCountry'));
      await t.tap(key('moveCountry'));
      await t.pumpAndSettle();
      await t.tap(key('opt_SY'));
      await t.pumpAndSettle();
      expect(find.textContaining('تُزال عنه الباقة «الاحترافية»'), findsOneWidget);
      expect(find.textContaining('لا ينتقل: مجلد كود التطبيق على GitHub'), findsOneWidget);
      await t.tap(find.text('تأكيد'));
      await t.pumpAndSettle();
      expect(key('package_diamond'), findsNothing);
      expect(key('package_sy_basic'), findsOneWidget);
    });

    testWidgets('no Syrian package yet: says where to add one', (t) async {
      await show(t, ShopPlanCard(
        plans: const [],
        current: ShopPlan.of(previewPlans.first),
        country: 'SY',
        busy: false,
        pending: false,
        onPick: (_) {},
        onCustom: () {},
        onApply: () {},
        onTrial: null,
        onPrice: null,
        onLimit: (_, _) {},
      ));
      expect(key('noMarketPlans'), findsOneWidget);
      expect(key('otherMarket'), findsOneWidget);
    });
  });

  testWidgets('shop page: both dates, the message with its end, karats', (t) async {
    await show(t, ShopScreen(shop: HubShop('dar_dahab', 'دار دهب', 'SY', '', ''), hub: null), const Size(820, 3600));
    expect(find.text('تاريخ إنشاء المحل'), findsOneWidget);
    expect(find.text('02-11-2026'), findsOneWidget);
    expect(find.text('تاريخ الانضمام إلى القاعدة'), findsOneWidget);
    expect(find.text('09-12-2026'), findsOneWidget);
    // Karats: 24 on, the added 12 off after a question.
    await t.ensureVisible(key('karat_24'));
    await t.tap(key('karat_24'));
    await t.pumpAndSettle();
    expect(t.widget<ChoicePill>(key('karat_24')).selected, isTrue);
    await t.tap(key('karat_12'));
    await t.pumpAndSettle();
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(key('karat_12'), findsNothing);
    await t.ensureVisible(key('karats_auto'));
    await t.pumpAndSettle();
    await t.tap(key('karats_auto'));
    await t.pumpAndSettle();
    expect(find.textContaining('عدد العيارات في الباقة: 5'), findsOneWidget);
    expect(key('addKarat'), findsNothing);
  });

  test('karats: never none', () {
    final r = KaratRules.fromJson({'mode': 'manual', 'enabled': [21], 'plan_count': null, 'all': [21, 9]});
    expect(r.all, [24, 22, 21, 18, 14, 9]);
    expect(r.toggled(21), isNull);
    expect(r.toggled(9), [21, 9]);
  });

  test('message time in words', () {
    expect([for (final m in [60, 120, 180, 2160, 1440, 2880, 14400, 43200]) minutesAr(m)],
        ['ساعة', 'ساعتان', '3 ساعات', '36 ساعة', 'يوم', 'يومان', '10 أيام', '30 يوماً']);
    expect(untilAr(DateTime(2027, 1, 2, 9), now), 'غداً 09:00');
  });

  group('devices', () {
    Map<String, dynamic> d(int i, String email, [String status = 'approved']) => {
      'id': '$i', 'platform': 'web', 'email': email, 'status': status, 'last_seen': '2026-12-${10 + i}',
    };
    test('waiting ones and the three newest first, the rest by account', () {
      final all = [d(0, 'a', 'pending'), for (var i = 1; i < 10; i++) d(i, i < 6 ? 'a' : 'b')];
      final f = foldDevices(all);
      expect([for (final x in f.shown) x['id']], ['0', '9', '8', '7']);
      expect({for (final e in f.rest.entries) e.key: e.value.length}, {'a': 5, 'b': 1});
      expect(foldDevices(all.take(5).toList()).rest, isEmpty);
    });
    testWidgets('the long list is folded and opens', (t) async {
      await show(t, DevicesScreen(preview: previewDevices()), const Size(390, 3000));
      expect(find.text('باقي الأجهزة حسب الحساب'), findsOneWidget);
      await t.tap(find.text('باقي الأجهزة حسب الحساب'));
      await t.pumpAndSettle();
      await t.tap(find.text('staff2@example.com').first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('notifications: link all, who is linked, why some failed', (t) async {
    await show(t, PushScreen(preview: previewPush(many)), const Size(390, 3000));
    expect(find.text('ربط الكل'), findsOneWidget);
    expect(find.text('مربوطة: 23 من 24'), findsOneWidget);
    expect(find.textContaining('سبب الفشل: أجهزة حُذف منها التطبيق أو تجدّد رمزها (17)'), findsOneWidget);
    expect(pushReasonsAr('X_NEW×2'), 'X_NEW (2)');
  });

  testWidgets('cleaning: daily switch, and what the size means', (t) async {
    await show(t, ShopServerScreen(shop: previewLive().first, version: careVersion));
    expect(find.textContaining('مضروب بـ 2'), findsOneWidget);
    await t.ensureVisible(key('autoClean'));
    expect(find.textContaining('الأقدم من 30 يوماً'), findsOneWidget);
    await t.tap(key('autoKeep_90'));
    await t.pumpAndSettle();
    expect(find.textContaining('الأقدم من 90 يوماً'), findsOneWidget);
    await t.tap(key('autoClean'));
    await t.pumpAndSettle();
    expect(find.textContaining('متوقف: لا تُمسح'), findsOneWidget);
  });
}
