import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home/widgets.dart' show homeMotion;
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('an open list: its edge throws it shut, the rest scrolls', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    HubPrefs.openFolds.clear();
    await t.pumpWidget(
      MaterialApp(
        theme: hubTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: HomeScreen(
          hub: null,
          preview: [HubShop('a', 'دار دهب', 'SY', '', '')],
          onSignOut: () {},
          initialSection: 0,
        ),
      ),
    );
    await t.pumpAndSettle();
    homeMotion = true;
    addTearDown(() => homeMotion = false);
    Future<void> run() async {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    final row = find.byKey(const ValueKey('work_leads'));
    // Up out of the way of the floating bar.
    Future<void> lift(Finder f) async {
      await Scrollable.ensureVisible(t.element(f), alignment: .4);
      await run();
    }

    await lift(find.byKey(const ValueKey('fold_work')));
    await t.tap(find.byKey(const ValueKey('fold_work')));
    await run();
    expect(row, findsOneWidget);
    await lift(find.byKey(const ValueKey('grip')));

    // A finger on the list itself scrolls the page and closes nothing.
    final before = t.getTopLeft(row).dy;
    await t.drag(row, const Offset(0, 120));
    await run();
    expect(t.getTopLeft(row).dy, greaterThan(before));
    expect(HubPrefs.openFolds, contains('work'));

    // A small push on the edge comes back.
    await lift(find.byKey(const ValueKey('grip')));
    await t.timedDrag(
      find.byKey(const ValueKey('grip')),
      const Offset(0, -30),
      const Duration(milliseconds: 600),
    );
    await run();
    expect(HubPrefs.openFolds, contains('work'));

    // Thrown up, it goes back under its box.
    await t.fling(
      find.byKey(const ValueKey('grip')),
      const Offset(0, -80),
      900,
    );
    await run();
    expect(HubPrefs.openFolds, isNot(contains('work')));
    expect(row, findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
