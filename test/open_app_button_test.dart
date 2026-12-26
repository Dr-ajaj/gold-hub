import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_screen.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> open(WidgetTester t, String id) async {
    t.view.physicalSize = const Size(600, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: hubTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ShopScreen(shop: HubShop(id, 'محل', 'SA', '', ''), hub: null),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('«فتح التطبيق» sits left of the tabs for a published shop', (t) async {
    await open(t, 'saudi_base');
    final button = find.byKey(const ValueKey('open_app'));
    expect(button, findsOneWidget);
    expect(t.getCenter(button).dx, lessThan(t.getCenter(find.byKey(const ValueKey('tab_2'))).dx));
    expect(t.takeException(), isNull);
  });

  testWidgets('no button for a shop without a published app', (t) async {
    await open(t, 'unknown_shop');
    expect(find.byKey(const ValueKey('open_app')), findsNothing);
  });
}
