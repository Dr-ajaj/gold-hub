import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home/mesh.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 29, 15);

  group('parseMesh', () {
    test('reads rows and states', () {
      final p = parseMesh([
        {
          'peer': 'hub',
          'status': 200,
          'last_ok': '2026-12-29T13:00:00Z',
          'last_call': '2026-12-29T13:00:00Z',
          'paused': false,
        },
        {
          'peer': 'dar-dahab',
          'status': 0,
          'last_ok': null,
          'last_call': '2026-12-29T13:00:00Z',
          'paused': false,
        },
        {
          'peer': 'gold-saudi',
          'status': 540,
          'last_ok': '2026-12-20T13:00:00Z',
          'paused': true,
        },
        {
          'peer': 'x',
          'status': null,
          'last_ok': null,
          'last_call': null,
          'paused': null,
        },
        {'peer': 'y', 'status': 404},
      ])!;
      expect(p.map((e) => e.state), [
        MeshState.ok,
        MeshState.noAnswer,
        MeshState.paused,
        MeshState.unmeasured,
        MeshState.noAnswer,
      ]);
      expect(p.first.lastOk, DateTime.utc(2026, 12, 29, 13));
      expect(meshWord(p[1]), 'لا يرد');
      expect(meshWord(p[4]), 'فشل (404)');
      expect(meshWorst(p), MeshState.paused);
      expect(meshWorst(p.sublist(0, 2)), MeshState.noAnswer);
    });

    test('540 without the paused flag still counts as paused', () {
      expect(
        parseMesh([
          {'peer': 'a', 'status': 540},
        ])!.single.state,
        MeshState.paused,
      );
    });

    test('not rows → null (missing function / error)', () {
      expect(parseMesh(null), isNull);
      expect(parseMesh({'code': 'PGRST202'}), isNull);
      expect(
        parseMesh([
          {'status': 200},
        ]),
        isNull,
      );
      expect(parseMesh(const []), isEmpty);
    });

    test('peer names in Arabic, shop names win', () {
      expect(meshPeerName('hub'), 'القاعدة');
      expect(meshPeerName('gold-saudi'), 'سيرفر السعودية التجريبي');
      expect(meshPeerName('dar_dahab'), 'دار دهب');
      expect(
        meshPeerName('gold-saudi', {'saudi_base': 'السعودية'}),
        'السعودية',
      );
      expect(meshPeerName('other'), 'other');
    });
  });

  group('MeshSection', () {
    String iso(Duration d) => now.subtract(d).toUtc().toIso8601String();
    late int calls;

    Future<void> pump(
      WidgetTester t,
      Map<String, Object?> answers, {
      bool expandAll = false,
    }) async {
      calls = 0;
      t.view.physicalSize = const Size(420, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: hubTheme(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: ListView(
                children: [
                  MeshSection(
                    clock: () => now,
                    expandAll: expandAll,
                    sources: [
                      for (final e in answers.entries)
                        MeshSource(e.key, meshPeerName(e.key), () async {
                          calls++;
                          final v = e.value;
                          if (v is Exception) throw v;
                          return parseMesh(v);
                        }),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final answers = <String, Object?>{
      'hub': [
        {
          'peer': 'dar-dahab',
          'status': 200,
          'last_ok': iso(const Duration(hours: 1)),
          'last_call': iso(const Duration(hours: 1)),
        },
        {
          'peer': 'gold-saudi',
          'status': 540,
          'last_ok': iso(const Duration(days: 8)),
          'paused': true,
        },
      ],
      'gold-saudi': [
        {
          'peer': 'dar-dahab',
          'status': 0,
          'last_call': iso(const Duration(hours: 1)),
        },
      ],
      'dar-dahab': null, // no mesh_status yet
    };

    testWidgets('collapsed: no call until opened, one call per server', (
      t,
    ) async {
      await pump(t, answers);
      expect(calls, 0);
      expect(find.byKey(const ValueKey('mesh_hub')), findsNothing);
      await t.tap(find.byKey(const ValueKey('mesh_toggle')));
      await t.pumpAndSettle();
      expect(calls, 3);
      // Rebuilds and closing/opening do not call again.
      await t.tap(find.byKey(const ValueKey('mesh_toggle')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('mesh_toggle')));
      await t.pumpAndSettle();
      expect(calls, 3);
      await t.tap(find.byKey(const ValueKey('mesh_refresh')));
      await t.pumpAndSettle();
      expect(calls, 6);
    });

    testWidgets('paused warning, missing line, peers on tap', (t) async {
      await pump(t, answers);
      await t.tap(find.byKey(const ValueKey('mesh_toggle')));
      await t.pumpAndSettle();
      expect(find.text(meshPausedWarning), findsOneWidget);
      expect(find.text(meshMissing), findsOneWidget);
      expect(find.text('سيرفر نائم'), findsOneWidget);
      expect(find.byKey(const ValueKey('mesh_hub_gold-saudi')), findsNothing);
      await t.tap(find.byKey(const ValueKey('mesh_hub')));
      await t.pumpAndSettle();
      expect(find.text('نائم'), findsOneWidget);
      expect(find.text('يرد'), findsOneWidget);
      expect(find.textContaining('آخر رد: اليوم 14:00'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('mesh_gold-saudi')));
      await t.pumpAndSettle();
      expect(find.text('لا يرد'), findsOneWidget);
      expect(find.text('لم يرد بعد'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a failing call shows the muted line, not an error', (t) async {
      await pump(t, {'hub': Exception('boom'), 'gold-saudi': const []});
      await t.tap(find.byKey(const ValueKey('mesh_toggle')));
      await t.pumpAndSettle();
      expect(find.text(meshMissing), findsNWidgets(2));
      expect(find.text(meshPausedWarning), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('all fine says so', (t) async {
      await pump(t, {
        'hub': [
          {
            'peer': 'dar-dahab',
            'status': 200,
            'last_ok': iso(const Duration(minutes: 5)),
          },
        ],
      }, expandAll: true);
      await t.tap(find.byKey(const ValueKey('mesh_toggle')));
      await t.pumpAndSettle();
      expect(find.text('كلها ترد'), findsOneWidget);
      expect(find.text('دار دهب'), findsOneWidget);
    });
  });

  testWidgets('home preview shows «شبكة النداء» with sample data', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 3200);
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
          preview: [
            HubShop('dar_dahab', 'دار دهب', 'SY', '', ''),
            HubShop('saudi_base', 'سيرفر السعودية التجريبي', 'SA', '', ''),
          ],
          onSignOut: () {},
          initialSection: 0,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('fold_servers')));
    await t.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('mesh_toggle'));
    await t.ensureVisible(toggle);
    await t.pumpAndSettle();
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(find.text(meshPausedWarning), findsOneWidget);
    expect(find.byKey(const ValueKey('mesh_saudi_base')), findsOneWidget);
    expect(find.byKey(const ValueKey('mesh_dar_dahab')), findsOneWidget);
  });
}
