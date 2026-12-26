import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home_screen.dart';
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
    for (final k in ['serverLine', 'health', 'income', 'emergency']) {
      expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
    }
    await t.tap(find.byKey(const ValueKey('calendar')));
    await t.pumpAndSettle();
    expect(find.text('تعديلات اليوم'), findsOneWidget);
    expect(find.text('المواعيد القادمة'), findsOneWidget);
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
