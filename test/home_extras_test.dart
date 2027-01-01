import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home/renew.dart';
import 'package:gold_hub/src/home/records.dart';
import 'package:gold_hub/src/home/server_state.dart';
import 'package:gold_hub/src/shop/records_tabs.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final shops = [
    HubShop('dar_dahab', 'دار دهب', 'SY', '', '', city: 'دمشق'),
    HubShop('test_shop', 'محل تجريبي', 'SA', '', '', city: 'الرياض'),
  ];

  Future<void> open(WidgetTester t, int section) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: hubTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: HomeScreen(
          hub: null,
          preview: shops,
          onSignOut: () {},
          initialSection: section,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('home shows the server line, health, income and stop', (t) async {
    await open(t, 0);
    // A phone: the servers and the money start folded.
    // The server line stays outside them.
    expect(find.byKey(const ValueKey('serverLine')), findsOneWidget);
    for (final k in ['health', 'income']) {
      expect(find.byKey(ValueKey(k)), findsNothing, reason: k);
    }
    // The preview has a server near sleep and one asleep (two shops: one).
    expect(find.textContaining('يحتاج انتباهك'), findsOneWidget);
    for (final k in ['fold_servers', 'fold_money']) {
      await t.tap(find.byKey(ValueKey(k)));
      await t.pumpAndSettle();
    }
    for (final k in ['serverLine', 'health', 'income', 'emergency']) {
      expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
    }
    // What was opened stays open after the app is started again.
    HubPrefs.openFolds.clear();
    await HubPrefs.load();
    expect(HubPrefs.openFolds, {'servers', 'money'});
    await t.tap(find.byKey(const ValueKey('calendar')));
    await t.pumpAndSettle();
    expect(find.text('تعديلات اليوم'), findsOneWidget);
    expect(find.text('المواعيد القادمة'), findsOneWidget);
  });

  testWidgets('a permanent shop is not offered a renewal', (t) async {
    await open(t, 0);
    await t.ensureVisible(find.byKey(const ValueKey('renew')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('renew')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('renew_test_shop')), findsOneWidget);
    expect(find.byKey(const ValueKey('renew_dar_dahab')), findsNothing);
  });

  test('renewal adds one year from the later date', () {
    final today = DateTime(2027, 1, 10);
    expect(renewedUntil(DateTime(2027, 3, 1), today), DateTime(2028, 3, 1));
    expect(renewedUntil(DateTime(2026, 3, 1), today), DateTime(2028, 1, 10));
    expect(renewedUntil(null, today), DateTime(2028, 1, 10));
  });

  test('WhatsApp reminder uses the country code', () {
    final sa = whatsappReminder('0500 000 000', 'SA', 'محل', '10-01-2027');
    expect(sa!.path, '/966500000000');
    final sy = whatsappReminder('+963 900 000 000', 'SY', 'محل', '-');
    expect(sy!.path, '/963900000000');
    expect(whatsappReminder('', 'SY', 'محل', '-'), isNull);
  });

  test('receipt lines of a payment', () {
    final l = receiptLines('محل', {
      'id': 7,
      'amount': 50,
      'currency': 'USD',
      'paid_on': '2027-01-05',
      'period_note': '',
    });
    expect(l.first, ('رقم الفاتورة', '7'));
    expect(l.length, 4);
  });

  test('server state from the last ping', () {
    final now = DateTime.utc(2027, 1, 10);
    expect(serverState(null, now), ServerState.unknown);
    expect(serverState({'status': 540}, now), ServerState.asleep);
    expect(
      serverState({'status': 200, 'last_ok': '2027-01-09T00:00:00Z'}, now),
      ServerState.ok,
    );
    expect(
      serverState({'status': null, 'last_ok': '2027-01-05T00:00:00Z'}, now),
      ServerState.nearSleep,
    );
  });

  test('records need their required fields', () {
    expect(leadsKind.parse(['', '', '', '']), isNull);
    expect(expensesKind.parse(['خادم', '10', ''])!['currency'], 'USD');
    expect(remindersKind.parse(['دومين', 'x']), isNull);
  });

  test('a trial request waits until it is started, and messages its number', () {
    final r = {'source': 'trial', 'name': 'محل تجريبي', 'phone': '+963933111222'};
    expect(waitingTrial(r), isTrue);
    expect(waitingTrial({...r, 'started_on': '2027-01-01'}), isFalse);
    expect(waitingTrial({'name': 'x'}), isFalse);
    final u = trialMessage(r);
    expect(u.host, 'wa.me');
    expect(u.path, '/963933111222');
    expect(u.queryParameters['text'], contains('محل تجريبي'));
  });

  testWidgets('receipt is a PDF', (t) async {
    final bytes = await t.runAsync(() => receiptPdf([('المحل', 'تجريبي')]));
    expect(String.fromCharCodes(bytes!.take(4)), '%PDF');
  });

  testWidgets('shops search finds a shop by city', (t) async {
    await open(t, 1);
    await t.tap(find.byKey(const ValueKey('search')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('searchField')), 'الرياض');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('found_test_shop')), findsOneWidget);
    expect(find.byKey(const ValueKey('found_dar_dahab')), findsNothing);
  });
}
