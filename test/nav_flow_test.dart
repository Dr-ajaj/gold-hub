import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/app_back.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> open(WidgetTester t, int page) async {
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
          initialSection: page,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder page(String name) => find.byKey(ValueKey(name));

  testWidgets('a finger slid along the bar opens the pages as it passes', (
    t,
  ) async {
    await open(t, 0);
    final from = t.getCenter(page('nav_0')), to = t.getCenter(page('nav_3'));
    expect(from.dx, greaterThan(to.dx)); // Arabic: the first is on the right
    final g = await t.startGesture(from);
    for (var i = 1; i <= 12; i++) {
      await g.moveTo(Offset.lerp(from, to, i / 12)!);
      await t.pump(const Duration(milliseconds: 16));
      expect(t.takeException(), isNull);
    }
    await t.pump(const Duration(milliseconds: 500));
    expect(page('page_settings'), findsOneWidget); // while still held
    await g.moveTo(from);
    await t.pump(const Duration(milliseconds: 500));
    expect(page('page_home'), findsOneWidget);
    await g.up();
    await t.pumpAndSettle();
    expect(page('page_home'), findsOneWidget);
    // A plain tap still works, and the mark comes to rest.
    await t.tap(page('nav_3'));
    await t.pumpAndSettle();
    expect(page('page_settings'), findsOneWidget);
  });

  testWidgets('back: what is open, then home, then out of the app', (t) async {
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(appChannel, (
      call,
    ) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        appChannel,
        null,
      ),
    );
    Future<void> back() async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }

    await open(t, 3);
    await t.tap(page('plansRow'));
    await t.pumpAndSettle();
    await back();
    expect(page('page_settings'), findsOneWidget);
    await back();
    expect(page('page_home'), findsOneWidget);
    expect(calls, isEmpty);
    await back();
    expect(calls, ['toBack']);
    expect(page('page_home'), findsOneWidget);
  });
}
