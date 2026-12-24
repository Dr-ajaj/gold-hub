import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_screen.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Read mode on الإعدادات + home banner, and «طريقة الدفع» per shop.
void main() {
  final shop = HubShop('dar_dahab', 'دار دهب', 'SY', '', '', city: 'دمشق');

  Widget app(Widget child) => MaterialApp(
    theme: hubTheme(),
    home: Directionality(textDirection: TextDirection.rtl, child: child),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HubPrefs.readOnly = false;
    HubPrefs.admin = true;
  });

  Future<void> phone(WidgetTester t) async {
    t.view.physicalSize = const Size(430, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> home(WidgetTester t, int page) async {
    await t.pumpWidget(
      app(
        HomeScreen(
          key: ValueKey('home_$page'),
          hub: null,
          preview: [shop],
          initialSection: page,
          onSignOut: () {},
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  testWidgets('settings: read-only row switches it, home banner turns it off', (
    t,
  ) async {
    await phone(t);
    await home(t, 3);
    expect(find.byKey(const ValueKey('readOnlyRow')), findsOneWidget);
    expect(find.text('لا تعديل على أي محل ما دام مفعّلاً'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('readOnly')));
    await t.pump();
    expect(HubPrefs.readOnly, isTrue);

    await home(t, 0);
    expect(find.byKey(const ValueKey('readOnlyBanner')), findsOneWidget);
    expect(find.text('وضع القراءة فقط مفعّل، لا يمكن التعديل'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('readOnlyOff')));
    await t.pump();
    expect(HubPrefs.readOnly, isFalse);
    expect(find.byKey(const ValueKey('readOnlyBanner')), findsNothing);
  });

  testWidgets('support login: no read-only row and no banner', (t) async {
    await phone(t);
    HubPrefs.admin = false;
    HubPrefs.readOnly = true;
    await home(t, 3);
    expect(find.byKey(const ValueKey('readOnlyRow')), findsNothing);
    await home(t, 0);
    expect(find.byKey(const ValueKey('readOnlyBanner')), findsNothing);
  });

  testWidgets('payment type: two segments, header shows the pick', (t) async {
    await phone(t);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 0)));
    await t.pump();
    expect(find.byKey(const ValueKey('payKindRow')), findsOneWidget);
    for (final k in ['once', 'yearly']) {
      expect(find.byKey(ValueKey('payKind_$k')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('payKind_monthly')), findsNothing);
    // Sample shop: «دفعة واحدة».
    expect(find.textContaining('دفعة واحدة'), findsNWidgets(2));
    await t.tap(find.byKey(const ValueKey('payKind_yearly')));
    await t.pump();
    expect(find.textContaining('· اشتراك سنوي'), findsOneWidget);

    // Read-only mode blocks the change.
    HubPrefs.readOnly = true;
    await t.tap(find.byKey(const ValueKey('payKind_once')));
    await t.pump();
    expect(find.textContaining('· دفعة واحدة'), findsNothing);
    expect(find.textContaining('· اشتراك سنوي'), findsOneWidget);
    HubPrefs.readOnly = false;
  });

  testWidgets('license card: price, paid, remaining and owner', (t) async {
    await phone(t);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 0)));
    await t.pump();
    for (final k in ['priceRow', 'paidRow', 'leftRow', 'ownerCard']) {
      await t.scrollUntilVisible(
        find.byKey(ValueKey(k)),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(ValueKey(k)), findsOneWidget);
    }
    expect(find.text('رقم الجوال'), findsOneWidget);
  });

  test('paidSummary: once counts all, yearly only the current year', () {
    final now = DateTime(2026, 12, 19);
    final pays = [
      {'amount': 100, 'currency': 'USD', 'paid_on': '2026-12-01'},
      {'amount': 200, 'currency': 'USD', 'paid_on': '2025-06-01'},
      {'amount': 50, 'currency': 'SAR', 'paid_on': '2026-12-02'},
    ];
    final once = paidSummary(
      {'kind': 'once', 'amount': 500, 'currency': 'USD'},
      pays,
      now,
    );
    expect(once.$2, 300);
    expect(once.$3, 200);
    final yearly = paidSummary(
      {
        'kind': 'yearly',
        'amount': 100,
        'currency': 'USD',
        'next_due': '2027-03-01',
      },
      pays,
      now,
    );
    expect(yearly.$2, 100);
    expect(yearly.$3, 0);
  });
}
