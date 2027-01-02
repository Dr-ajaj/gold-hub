import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/intro.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const app = Directionality(
    textDirection: TextDirection.rtl,
    child: Center(child: Text('التطبيق')),
  );

  tearDown(() => HubPrefs.look = AppLook.night);

  for (final look in AppLook.values) {
    testWidgets('the intro gives way to the app (${look.name})', (t) async {
      IntroGate.reset();
      HubPrefs.look = look;
      await t.pumpWidget(const IntroGate(child: app));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
        expect(t.takeException(), isNull);
      }
      expect(find.text('التطبيق'), findsNothing);
      for (var i = 0; i < 15; i++) {
        await t.pump(const Duration(milliseconds: 100));
        expect(t.takeException(), isNull);
      }
      expect(find.text('التطبيق'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('plays once, and not in previews', (t) async {
    IntroGate.reset();
    await t.pumpWidget(const IntroGate(play: false, child: app));
    expect(find.text('التطبيق'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(const IntroGate(child: app));
    await t.pump(const Duration(seconds: 4));
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(const IntroGate(child: app));
    expect(find.text('التطبيق'), findsOneWidget);
  });
}
