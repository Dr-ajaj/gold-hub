import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_screen.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/shell/ui.dart';
import 'package:material_ui/material_ui.dart';

/// «الأعضاء» of one shop in preview mode (approved panel 2026-12-15).
void main() {
  Widget app(Widget child) => MaterialApp(
    theme: hubTheme(),
    home: Directionality(textDirection: TextDirection.rtl, child: child),
  );
  final shop = HubShop('dar_dahab', 'دار دهب', 'SY', '', '');

  Future<void> open(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 2)));
    await t.pumpAndSettle();
  }

  testWidgets('header, the 3 tabs and the members cards', (t) async {
    await open(t, const Size(1200, 1600));
    for (final l in shopTabLabels) {
      expect(
        find.descendant(of: find.byType(LineTabs), matching: find.text(l)),
        findsOneWidget,
      );
    }
    expect(find.text('دار دهب'), findsWidgets);
    expect(find.text('طلبات دخول'), findsOneWidget);
    expect(find.text('ما أكدوا إيميلهن'), findsOneWidget);
    expect(find.text('+ إضافة موظف'), findsOneWidget);
    expect(find.text('new.staff@example.com'), findsOneWidget);
    expect(find.byKey(const ValueKey('member_2')), findsOneWidget);
  });

  test('old tab numbers land on the new tabs', () {
    expect(shopTabFor(0), (0, null));
    expect(shopTabFor(1), (0, null));
    expect(shopTabFor(2), (1, null));
    expect(shopTabFor(5), (2, 2));
  });

  testWidgets('the member sheet has the role control and the password field', (
    t,
  ) async {
    await open(t, const Size(430, 1400));
    await t.ensureVisible(find.byKey(const ValueKey('member_2')));
    await t.tap(find.byKey(const ValueKey('member_2')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('memberSheet')), findsOneWidget);
    for (final k in ['owner', 'manager', 'sales', 'viewer']) {
      expect(find.byKey(ValueKey('memberRole_$k')), findsOneWidget);
    }
    final pw = find.byKey(const ValueKey('newPassword'));
    expect(pw, findsOneWidget);
    expect(t.widget<TextField>(pw).obscureText, isTrue);
    // The real e-mail state (not in «ما أكدوا إيميلهن» = confirmed), and a
    // confirmed one cannot be switched off.
    expect(find.byKey(const ValueKey('mailState')), findsOneWidget);
    expect(find.text('مؤكَّد'), findsOneWidget);
    expect(
      t.widget<Switch>(find.byKey(const ValueKey('confirmMail'))).onChanged,
      isNull,
    );
    expect(find.text('شيلو من المحل'), findsOneWidget);

    // A short password is refused in the sheet before anything is sent.
    await t.enterText(pw, '123');
    await t.ensureVisible(find.text('غيّر كلمة السر'));
    await t.tap(find.text('غيّر كلمة السر'));
    await t.pump();
    expect(find.textContaining('6 أحرف'), findsWidgets);

    // Preview refuses writes.
    await t.tap(find.byKey(const ValueKey('memberRole_viewer')));
    await t.pump();
    await t.tap(find.text('احفظ الدور'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('memberSheet')), findsNothing);
    expect(find.text('هذه معاينة، لا يوجد خادم'), findsOneWidget);
  });

  testWidgets('owner: «مدة الدخول» with a note, saved on its own', (t) async {
    await open(t, const Size(430, 1600));
    await t.ensureVisible(find.byKey(const ValueKey('member_1')));
    await t.tap(find.byKey(const ValueKey('member_1')));
    await t.pumpAndSettle();
    expect(find.text('مدة الدخول'), findsOneWidget);
    expect(find.byKey(const ValueKey('saveAccess')), findsNothing);

    // «حتى تاريخ» asks the day; then «احفظ المدة» shows.
    await t.ensureVisible(find.byKey(const ValueKey('accessKind_until')));
    await t.tap(find.byKey(const ValueKey('accessKind_until')));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.textContaining('آخر يوم:'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('accessNote')), 'تجربة');
    await t.pump();
    final save = find.byKey(const ValueKey('saveAccess'));
    await t.ensureVisible(save);
    await t.tap(save);
    await t.pumpAndSettle();
    // Preview: the sheet closes and the write is refused.
    expect(find.byKey(const ValueKey('memberSheet')), findsNothing);
    expect(find.text('هذه معاينة، لا يوجد خادم'), findsOneWidget);
  });

  testWidgets('the last owner cannot be removed', (t) async {
    await open(t, const Size(430, 1400));
    await t.ensureVisible(find.byKey(const ValueKey('member_1')));
    await t.tap(find.byKey(const ValueKey('member_1')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('شيلو من المحل'));
    await t.tap(find.text('شيلو من المحل'));
    await t.pump();
    expect(find.textContaining('آخر مالك'), findsOneWidget);
    expect(find.byKey(const ValueKey('memberSheet')), findsOneWidget);
  });

  for (final size in const [Size(600, 1400), Size(1200, 1600)]) {
    testWidgets('every old tab number renders in preview at ${size.width}', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (var i = 0; i < 8; i++) {
        await t.pumpWidget(
          app(
            ShopScreen(key: ValueKey(i), shop: shop, hub: null, initialTab: i),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'tab $i');
      }
    });
  }
}
