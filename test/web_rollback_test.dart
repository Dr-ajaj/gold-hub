import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/web_rollback.dart';
import 'package:material_ui/material_ui.dart';

Widget app(Widget child) => MaterialApp(
  theme: hubTheme(),
  home: Scaffold(
    body: Directionality(textDirection: TextDirection.rtl, child: child),
  ),
);

void main() {
  const cur = (version: '1.3.34', build: 48),
      prev = (version: '1.3.33', build: 47);

  test('the previous build sits next to the published one', () {
    expect(
      previousFolder('https://x/saudibase/app/'),
      'https://x/saudibase/app-prev/',
    );
  });

  testWidgets('goes back and forward', (t) async {
    await t.pumpWidget(
      app(
        WebRollbackPanel(
          appUrl: 'https://x/a/app/',
          link: null,
          minBuild: 0,
          onChanged: () {},
          preview: (current: cur, previous: prev, skip: 0),
        ),
      ),
    );
    await t.tap(find.text('الرجوع إلى النسخة 1.3.33'));
    await t.pumpAndSettle();
    await t.tap(find.text('رجوع'));
    await t.pumpAndSettle();
    expect(find.text('العودة إلى النسخة 1.3.34'), findsOneWidget);
  });

  testWidgets('a newer publish ends the rollback', (t) async {
    await t.pumpWidget(
      app(
        WebRollbackPanel(
          appUrl: 'https://x/a/app/',
          link: null,
          minBuild: 0,
          onChanged: () {},
          preview: (
            current: (version: '1.3.35', build: 49),
            previous: cur,
            skip: 48,
          ),
        ),
      ),
    );
    expect(find.text('الرجوع إلى النسخة 1.3.34'), findsOneWidget);
  });

  testWidgets('says so when nothing was kept', (t) async {
    await t.pumpWidget(
      app(
        WebRollbackPanel(
          appUrl: 'https://x/a/app/',
          link: null,
          minBuild: 0,
          onChanged: () {},
          preview: (current: cur, previous: null, skip: 0),
        ),
      ),
    );
    expect(find.textContaining('لا توجد نسخة سابقة'), findsOneWidget);
  });
}
