import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

/// The owner (2026-12-26): sections, option rows and opened screens move with
/// the finger, slow or fast; an inner row goes first, then the one around it.
void main() {
  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> open(WidgetTester t, int section) async {
    t.view.physicalSize = const Size(390, 844);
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
          preview: [
            HubShop('dar_dahab', 'دار دهب', 'SY', '', ''),
            HubShop('test_shop', 'محل تجريبي', 'SA', '', ''),
          ],
          onSignOut: () {},
          initialSection: section,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester t, double dx, [double y = 300]) async {
    await t.flingFrom(Offset(195, y), Offset(dx, 0), 1500);
    await t.pumpAndSettle();
  }

  testWidgets('a section follows the finger, and goes back if left early', (
    t,
  ) async {
    await open(t, 3);
    final before = t.getTopLeft(key('plansRow')).dx;
    final g = await t.startGesture(const Offset(100, 300));
    await g.moveBy(const Offset(-30, 0));
    await g.moveBy(const Offset(-60, 0));
    await t.pump();
    final dx = t.getTopLeft(key('plansRow')).dx - before;
    expect(dx, closeTo(-90, 31));
    await g.moveBy(const Offset(-20, 0));
    await t.pump();
    expect(t.getTopLeft(key('plansRow')).dx - before, closeTo(dx - 20, 1));
    await t.pump(const Duration(milliseconds: 300));
    await g.up();
    await t.pumpAndSettle();
    expect(t.getTopLeft(key('plansRow')).dx, before);
  });

  testWidgets('shops: the country row first, then the next section', (t) async {
    await open(t, 1);
    expect(key('shop_dar_dahab'), findsOneWidget);
    final y = t.getCenter(key('shop_dar_dahab')).dy;
    await swipe(t, 250, y); // الكل -> السعودية
    expect(key('shop_dar_dahab'), findsNothing);
    expect(key('shop_test_shop'), findsOneWidget);
    await swipe(t, 250, y); // -> سوريا
    expect(key('shop_dar_dahab'), findsOneWidget);
    expect(key('shop_test_shop'), findsNothing);
    await swipe(t, 250, y); // no more countries: the section moves
    expect(key('page_shops'), findsNothing);
  });

  testWidgets('a shop: its tabs, then back to the list', (t) async {
    await open(t, 1);
    await t.tap(key('shop_dar_dahab'));
    await t.pumpAndSettle();
    expect(key('shopTabs'), findsOneWidget);
    final y = t.getTopLeft(key('shopTabs')).dy + 40;
    Rect tabs() => t.getRect(key('shopTabs'));
    expect(tabs().left, greaterThanOrEqualTo(0));
    await swipe(t, 250, y);
    expect(key('shopTabs'), findsOneWidget, reason: 'the next tab');
    await swipe(t, -250, y);
    expect(key('shopTabs'), findsOneWidget, reason: 'the first tab again');
    await swipe(t, -250, y);
    expect(key('shopTabs'), findsNothing);
    expect(key('page_shops'), findsOneWidget);
  });

  testWidgets('an opened screen goes back under the finger', (t) async {
    await open(t, 3);
    await t.tap(key('plansRow'));
    await t.pumpAndSettle();
    final g = await t.startGesture(const Offset(300, 300));
    await g.moveBy(const Offset(-40, 0));
    await g.moveBy(const Offset(-120, 0));
    await t.pump();
    expect(key('plansRow'), findsOneWidget, reason: 'the page under it');
    await g.moveBy(const Offset(-120, 0));
    await t.pump(const Duration(milliseconds: 300));
    await g.up();
    await t.pumpAndSettle();
    expect(key('page_settings'), findsOneWidget);
  });
}
