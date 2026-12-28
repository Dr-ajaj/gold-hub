import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/shell/overview.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_screen.dart';
import 'package:gold_hub/src/shop_tools_tab.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Hub fixes of 2026-12-28 (first Syrian trial): trial length, the plan
/// column, moving a shop between sections.
void main() {
  test('«الخطة» in the shops table', () {
    expect(shopPlanLabel(), isNull);
    expect(
      shopPlanLabel(package: 'ماسية', serverPlan: 'trial'),
      'ماسية · تجربة',
    );
    expect(
      shopPlanLabel(package: 'ماسية', billKind: 'monthly'),
      'ماسية · شهري',
    );
    expect(shopPlanLabel(package: 'ماسية', billKind: 'once'), 'ماسية · دائم');
    expect(shopPlanLabel(package: 'الأساسية'), 'الأساسية');
    // No package: the shop server's older plan, as before.
    expect(shopPlanLabel(serverPlan: 'trial'), 'تجربة');
    expect(shopPlanLabel(serverPlan: 'full', billKind: 'once'), 'كاملة · دائم');
    expect(shopPlanLabel(serverPlan: 'annual'), 'كاملة');
  });

  test('Arabic day counts', () {
    expect(daysAr(3), '3 أيام');
    expect(daysAr(7), '7 أيام');
    expect(daysAr(14), '14 يوماً');
    expect(daysAr(30), '30 يوماً');
  });

  Widget app(Widget child) => MaterialApp(
    theme: hubTheme(),
    home: Directionality(textDirection: TextDirection.rtl, child: child),
  );

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final shop = HubShop('joud', 'مجوهرات الجود', 'SY', '', '');
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null)));
    await t.pumpAndSettle();
  }

  testWidgets('«تجربة» asks how long', (t) async {
    await open(t);
    final trial = find.byKey(const ValueKey('planTrial'));
    await t.ensureVisible(trial);
    await t.tap(trial);
    await t.pumpAndSettle();
    expect(find.text('مدة التجربة'), findsOneWidget);
    for (final n in ShopToolsTab.trialChoices) {
      expect(find.text(daysAr(n)), findsOneWidget);
    }
    expect(find.text('لتاريخ…'), findsOneWidget);
  });

  testWidgets('«نقل للقسم» moves the shop to the other section', (t) async {
    await open(t);
    final row = find.byKey(const ValueKey('data_country'));
    await t.ensureVisible(row);
    expect(
      find.descendant(of: row, matching: find.text('سوريا')),
      findsOneWidget,
    );
    await t.tap(find.byKey(const ValueKey('moveCountry')));
    await t.pumpAndSettle();
    expect(find.text('نقل للقسم'), findsWidgets);
    await t.tap(find.text('السعودية').last);
    await t.pumpAndSettle();
    // The question says the code folder on GitHub does not move.
    expect(find.textContaining('GitHub'), findsOneWidget);
    await t.tap(find.text('تأكيد').last);
    await t.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('data_country')),
        matching: find.text('السعودية'),
      ),
      findsOneWidget,
    );
  });
}
