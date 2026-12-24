import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shop/tool_limits.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_tools_tab.dart';
import 'package:gold_hub/src/tool_screens_3.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('shops page: the country bar counts and filters', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          hub: null,
          initialSection: 1,
          onSignOut: () {},
          preview: [
            HubShop('dar_dahab', 'سوري', 'SY', '', ''),
            HubShop('test_shop', 'سعودي', 'SA', '', ''),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('الكل 2'), findsOneWidget);
    expect(find.text('سوري'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('country_SA')));
    await t.pumpAndSettle();
    expect(find.text('سوري'), findsNothing);
    expect(find.text('سعودي'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('country_SY')));
    await t.pumpAndSettle();
    expect(find.text('سعودي'), findsNothing);
  });

  Future<List<(String, String)>> tools(WidgetTester t, String? country) async {
    final calls = <(String, String)>[];
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShopToolsTab(
            country: country,
            features: previewFeatures,
            featuresError: null,
            minBuild: 0,
            latestBuild: 1,
            busy: false,
            onSetFeature: (k, s) => calls.add((k, s)),
            onSetPlan: (_) {},
            onSetUpdate: (_) {},
          ),
        ),
      ),
    );
    return calls;
  }

  testWidgets('a Saudi shop gets its own switches, no pound prices', (t) async {
    final calls = await tools(t, 'SA');
    expect(find.byKey(const ValueKey('group_saudi')), findsOneWidget);
    expect(find.byKey(const ValueKey('tool_pma_prices')), findsNothing);
    await t.tap(find.byKey(const ValueKey('switch_sale_drafts')));
    expect(calls, [('sale_drafts', 'on')]);
  });

  testWidgets('a Syrian shop looks as before', (t) async {
    await tools(t, 'SY');
    expect(find.byKey(const ValueKey('group_saudi')), findsNothing);
    expect(find.byKey(const ValueKey('tool_display_pieces')), findsNothing);
    expect(find.byKey(const ValueKey('tool_pma_prices')), findsOneWidget);
  });

  test('limits come from the shop server, an older one has none', () {
    Map<String, dynamic> row(Object? keys, Object? limits) => {
      'key': 'display_pieces',
      'limit_keys': ?keys,
      'limits': limits,
    };
    const keys = ['categories', 'pieces', 'designs'];
    expect(ToolLimits.of(row(null, null)), isNull);
    expect(ToolLimits.of(row(<String>[], null)), isNull);
    expect(ToolLimits.of(row(keys, null))!.line('display_pieces'), 'بلا حد');
    expect(
      ToolLimits.of(
        row(keys, {
          'version': 'basic',
          'values': {'categories': 5, 'pieces': 1000, 'designs': 1000},
        }),
      )!.line('display_pieces'),
      'الأساسية · 5 تصنيفات · 1000 قطعة · 1000 شكل',
    );
  });

  testWidgets('limits: a typed number makes the version the shop\'s own', (
    t,
  ) async {
    ToolLimits? got;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async => got = await toolLimitsSheet(
                c,
                'display_pieces',
                'x',
                ToolLimits(
                  'basic',
                  limitVersions['display_pieces']!['basic']!.$2,
                ),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('limit_pieces')), '2000');
    await t.enterText(find.byKey(const ValueKey('limit_categories')), '');
    await t.tap(find.byKey(const ValueKey('limitsSave')));
    await t.pumpAndSettle();
    expect(got!.version, isNull);
    expect(got!.values, {'categories': null, 'pieces': 2000, 'designs': 1000});
    expect(
      got!.line('display_pieces'),
      'مخصّصة · تصنيفات بلا حد · 2000 قطعة · 1000 شكل',
    );
  });

  testWidgets('new shop: the currency follows the country', (t) async {
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: NewShopScreen(country: 'SA')));
    expect(find.text('SAR'), findsOneWidget);
    await t.tap(find.text('سوريا'));
    await t.pump();
    expect(find.text('USD'), findsOneWidget);
  });
}
