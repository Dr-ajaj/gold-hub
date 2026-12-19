import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gold_hub/src/shop/screen_theme_row.dart';
import 'package:gold_hub/src/shop/screen_themes.dart';

Widget _app(Widget c) => MaterialApp(
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: c),
  ),
);

void main() {
  test('Dar Dahab lists its screen themes (generated from shop.json)', () {
    expect(shopScreenThemes['dar_dahab'], [
      ('dark', 'الغامق'),
      ('dardahab', 'دار دهب'),
    ]);
  });

  testWidgets('picker shows the shop themes and switches in preview', (
    t,
  ) async {
    String? msg;
    await t.pumpWidget(
      _app(ScreenThemeRow(shopId: 'dar_dahab', onDone: (m) => msg = m)),
    );
    expect(find.text('ثيم شاشة الأسعار'), findsOneWidget);
    await t.tap(find.text('دار دهب'));
    await t.pump();
    expect(msg, contains('خلال دقيقة'));
  });

  testWidgets('a shop without a screen shows nothing', (t) async {
    await t.pumpWidget(_app(ScreenThemeRow(shopId: 'no_screen')));
    expect(find.text('ثيم شاشة الأسعار'), findsNothing);
  });
}
