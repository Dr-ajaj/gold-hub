import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'swipe between sections; bar stays on opened pages and goes back',
    (t) async {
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
            preview: [HubShop('a', 'محل تجريبي', 'SA', '', '')],
            onSignOut: () {},
            initialSection: 0,
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> swipe(double dx) async {
        await t.flingFrom(const Offset(195, 300), Offset(dx, 0), 1500);
        await t.pumpAndSettle();
      }

      await swipe(250); // Arabic: the next section is on the left
      expect(find.byKey(const ValueKey('page_settings')), findsNothing);
      // The countries of the shops page go first, then messages, settings.
      for (var i = 0; i < 4; i++) {
        expect(find.byKey(const ValueKey('page_settings')), findsNothing);
        await swipe(250);
      }
      expect(find.byKey(const ValueKey('page_settings')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('plansRow')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('floatingNav')), findsOneWidget);
      expect(find.byKey(const ValueKey('page_settings')), findsNothing);
      await t.tap(find.byKey(const ValueKey('nav_3')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('page_settings')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('plansRow')));
      await t.pumpAndSettle();
      await swipe(-250);
      expect(find.byKey(const ValueKey('page_settings')), findsOneWidget);
    },
  );
}
