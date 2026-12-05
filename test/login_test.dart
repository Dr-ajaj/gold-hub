import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/main.dart';

void main() {
  testWidgets('login screen shows and asks for both fields', (t) async {
    await t.pumpWidget(const HubApp());
    expect(find.text('قاعدة البيانات'), findsOneWidget);
    await t.tap(find.text('دخول'));
    await t.pump();
    expect(find.text('اكتب الإيميل وكلمة السر'), findsOneWidget);
  });
}
