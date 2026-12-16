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
    expect(find.text('ما في تعديل على أي محل وهو شغّال'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('readOnly')));
    await t.pump();
    expect(HubPrefs.readOnly, isTrue);

    await home(t, 0);
    expect(find.byKey(const ValueKey('readOnlyBanner')), findsOneWidget);
    expect(find.text('وضع قراءة بس شغّال، ما في تعديل'), findsOneWidget);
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

  testWidgets('payment type: three segments, header shows the pick', (t) async {
    await phone(t);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 0)));
    await t.pump();
    expect(find.byKey(const ValueKey('payKindRow')), findsOneWidget);
    for (final k in ['once', 'monthly', 'yearly']) {
      expect(find.byKey(ValueKey('payKind_$k')), findsOneWidget);
    }
    // Sample shop: «دفعة وحدة».
    expect(find.textContaining('دفعة وحدة'), findsNWidgets(2));
    await t.tap(find.byKey(const ValueKey('payKind_yearly')));
    await t.pump();
    expect(find.textContaining('· اشتراك سنوي'), findsOneWidget);

    // Read-only mode blocks the change.
    HubPrefs.readOnly = true;
    await t.tap(find.byKey(const ValueKey('payKind_monthly')));
    await t.pump();
    expect(find.textContaining('· اشتراك شهري'), findsNothing);
    expect(find.textContaining('· اشتراك سنوي'), findsOneWidget);
  });
}
