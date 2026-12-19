import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/tool_screens_5.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('new = first seen in the last 24h; sorted by last seen', () {
    final rows = [for (final m in previewCrashes()) CrashRow(m)];
    final now = DateTime.now();
    expect(crashIsNew(rows[0], now), isTrue);
    expect(crashIsNew(rows[1], now), isFalse);
    expect(sortCrashes(rows).first.id, 'c1');
  });

  testWidgets('open tab lists open errors; «انحلّت» moves one', (t) async {
    await t.pumpWidget(
      MaterialApp(home: CrashReportsScreen(preview: previewCrashes())),
    );
    await t.pumpAndSettle();
    expect(find.text('مفتوحة (2)'), findsOneWidget);
    expect(find.text('RangeError'), findsOneWidget);
    expect(find.text('FormatException'), findsNothing);
    await t.tap(find.text('انحلّت').first);
    await t.pumpAndSettle();
    expect(find.text('مفتوحة (1)'), findsOneWidget);
    expect(find.text('انحلّت (2)'), findsOneWidget);
  });
}
