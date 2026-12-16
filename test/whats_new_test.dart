import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/whats_new.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// «شو الجديد» (shop server v147).
void main() {
  Widget app(Widget child) => MaterialApp(
    theme: hubTheme(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: ListView(children: [child])),
    ),
  );

  test('missing functions read as «needs update»', () {
    expect(
      isMissingRpc(PostgrestException(message: 'x', code: 'PGRST202')),
      isTrue,
    );
    expect(
      isMissingRpc(PostgrestException(message: 'x', code: '42883')),
      isTrue,
    );
    expect(
      isMissingRpc(PostgrestException(message: 'x', code: '42501')),
      isFalse,
    );
    expect(isMissingRpc(Exception()), isFalse);
  });

  test('updates merge across servers, newest first', () {
    final list = mergeWhatsNew(previewWhatsNewServers());
    expect(list.map((w) => w.version), ['1.3.19', '1.3.18', '1.3.17']);
    final w18 = list[1];
    expect(w18.show.length, 2); // the third server needs the update
    expect(w18.mixed, isTrue);
    expect(w18.allOn, isFalse);
    expect(list[2].allOn, isTrue);
    expect(wnFailures(3, []), isNull);
    expect(wnFailures(3, ['دار دهب']), 'زبط على 2 من 3 · ما زبط: دار دهب');
  });

  testWidgets('shop panel: one row per update with its three choices', (
    t,
  ) async {
    await t.pumpWidget(
      app(
        ShopWhatsNewPanel(link: null, shopId: 'u1', preview: previewWhatsNew),
      ),
    );
    for (final v in ['1.3.19', '1.3.18', '1.3.17']) {
      expect(find.byKey(ValueKey('wn_$v')), findsOneWidget);
    }
    expect(find.text('تلقائي'), findsNWidgets(3));
    expect(find.text('شغّال'), findsNWidgets(3));
    expect(find.text('مطفي'), findsNWidgets(3));
  });

  testWidgets('shop panel: empty state', (t) async {
    await t.pumpWidget(
      app(ShopWhatsNewPanel(link: null, shopId: 'u1', preview: const [])),
    );
    expect(find.text(wnEmpty), findsOneWidget);
  });

  testWidgets('settings: global switches, add form, servers left out', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: hubTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: WhatsNewScreen(preview: previewWhatsNewServers()),
        ),
      ),
    );
    await t.pump();
    expect(find.byKey(const ValueKey('wnShow_1.3.19')), findsOneWidget);
    expect(find.textContaining('شغّال ببعض المحلات'), findsOneWidget);
    expect(find.text(wnNeedsUpdate), findsOneWidget);

    await t.tap(find.text('إضافة تحديث'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('wnAddSheet')), findsOneWidget);
    // Only published versions not added yet; no free version/build fields.
    expect(find.byKey(const ValueKey('wnVer_1.3.20')), findsOneWidget);
    expect(find.byKey(const ValueKey('wnVer_1.3.19')), findsNothing);
    expect(find.byKey(const ValueKey('wnVer_1.3.18')), findsNothing);
    expect(find.byKey(const ValueKey('wnVersion')), findsNothing);
    expect(find.byKey(const ValueKey('wnBuild')), findsNothing);
    expect(find.byType(TextField), findsOneWidget); // the title only
    await t.tap(find.byKey(const ValueKey('wnAddSave')));
    await t.pump();
    expect(find.text('اكتب العنوان'), findsOneWidget);
  });

  test(
    'published versions: distinct pairs, newest first, added ones left out',
    () {
      const json = '''{"version":"1.3.19","build":33,
      "platforms":{"android":{"version":"1.3.19","build":33},
        "windows":{"version":"1.3.18","build":32},
        "web":{"version":"2000","build":"x"}}}''';
      final p = wnPublishedVersions(json);
      expect(p, [('1.3.19', 33), ('1.3.18', 32)]);
      expect(wnOfferable(p, ['1.3.19']), [('1.3.18', 32)]);
      expect(wnOfferable(p, ['1.3.19', '1.3.18']), isEmpty);
    },
  );

  testWidgets('add sheet: nothing published → a line and no way to add', (
    t,
  ) async {
    await t.pumpWidget(
      app(WnAddSheet(versions: Future.value(const <(String, int)>[]))),
    );
    await t.pump();
    expect(find.text(wnNoNewVersion), findsOneWidget);
    expect(find.byKey(const ValueKey('wnAddSave')), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('add sheet: picks a published version and returns it', (t) async {
    (String, int, String, String)? got;
    await t.pumpWidget(
      MaterialApp(
        theme: hubTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  got = await showModalBottomSheet(
                    context: c,
                    isScrollControlled: true,
                    builder: (_) => WnAddSheet(
                      versions: Future.value(const [
                        ('1.3.19', 33),
                        ('1.3.18', 32),
                      ]),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('wnVer_1.3.18')));
    await t.enterText(find.byKey(const ValueKey('wnTitle')), 'عنوان');
    await t.tap(find.byKey(const ValueKey('wnAddSave')));
    await t.pumpAndSettle();
    expect(got, ('1.3.18', 32, 'عنوان', 'admins'));
  });

  testWidgets('settings: every server without v147 says so', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: hubTheme(),
        home: WhatsNewScreen(
          preview: [
            WnServer([HubShop('a', 'أ', 'SY', '', '')], missing: true),
          ],
        ),
      ),
    );
    await t.pump();
    expect(find.text(wnNeedsUpdate), findsOneWidget);
    expect(find.byKey(const ValueKey('wnList')), findsNothing);
  });
}
