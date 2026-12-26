import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/handoff_checks.dart';
import 'package:gold_hub/src/handoff_screen.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:material_ui/material_ui.dart';

class _Fake implements HandoffChecker {
  final ran = <String>[];
  @override
  Future<Map<String, CheckResult>> check(HubShop shop) async =>
      evaluateHandoff(HandoffFacts()..backup = ran.contains('backup'));
  @override
  Future<String?> run(HubShop shop, String wire) async {
    ran.add(wire);
    return null;
  }
}

void main() {
  testWidgets('run asks first, then carries out and checks again', (t) async {
    t.view.physicalSize = const Size(400, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final fake = _Fake();
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HandoffScreen(
            shops: [HubShop('a_shop', 'محل', 'SA', '', '')],
            checker: fake,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final run = find.byKey(const ValueKey('run_backup'));
    await t.tap(run);
    await t.pumpAndSettle();
    await t.tap(find.text('إلغاء'));
    await t.pumpAndSettle();
    expect(fake.ran, isEmpty);
    await t.tap(run);
    await t.pumpAndSettle();
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(fake.ran, ['backup']);
    expect(run, findsNothing);
  });
}
