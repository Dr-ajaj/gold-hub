import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/plans.dart';
import 'package:gold_hub/src/shell/ui.dart';
import 'package:gold_hub/src/shop_tools_tab.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

/// The switches of a shop's page are the ones its app obeys (2026-12-26).
void main() {
  /// Every tool of a Saudi shop's server (v188), nothing decided yet.
  const keys = [
    'scrap', 'workshop', 'custom_orders', 'repairs', 'price_alerts', 'auto_prices', 'pma_prices', 'settings_tools', //
    'cashbox', 'expenses', 'customers', 'reports', 'zakat', 'whatsapp', 'zatca', 'shop_limits', 'staff_confirm',
    'display_pieces', 'piece_barcode', 'photo_webp', 'sale_drafts', 'staff_chat',
    'phone_landscape', 'app_language',
    'wealth', 'shield', 'expert_eye', 'opportunity', 'vip', 'showcase', 'album', 'stickers', 'piece_qr',
    'seasons', 'price_screen', 'branches', 'branch_transfer', 'owner_panel',
  ];
  Map<String, dynamic> server({Map<String, String> states = const {}}) => {
    'features': [
      for (final k in keys) {'key': k, 'title_ar': k, 'state': states[k] ?? 'auto', 'released': true, 'open': states[k] == 'on'},
    ],
  };
  Widget app(Widget child) => MaterialApp(
    theme: hubTheme(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  test('a package sets every switch it decides, on or off, and none else', () {
    final basic = ShopPlan.of(previewPlans.first);
    final c = planSwitchChanges(basic, server());
    expect(c.keys.toSet(), packageServerKeys);
    for (final (_, list) in planFeatureGroups) {
      for (final f in list) {
        if (f.server != null) expect(c[f.server], basic.features.contains(f.key) ? 'on' : 'off', reason: f.key);
      }
    }
    // Once sent, nothing is left to change.
    expect(planSwitchChanges(basic, server(states: c)), isEmpty);
  });

  testWidgets('on a shop page: no switch without an effect', (t) async {
    t.view.physicalSize = const Size(430, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final asked = <String>[];
    await t.pumpWidget(
      app(
        Column(
          children: featureSections(shopPage: true, valueOf: (_) => false, onChanged: (f, v) => asked.add(f.key)),
        ),
      ),
    );
    for (final (_, list) in planFeatureGroups) {
      for (final f in list) {
        final real = f.built && !f.always && f.server != null;
        expect(find.byKey(ValueKey('featureSwitch_${f.key}')), real ? findsOneWidget : findsNothing, reason: f.key);
      }
    }
    await t.tap(find.byKey(const ValueKey('featureSwitch_expenses')));
    expect(asked, ['expenses']);
  });

  testWidgets('tools no package decides have their own switches', (t) async {
    t.view.physicalSize = const Size(430, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final asked = <String>[];
    await t.pumpWidget(
      app(
        ShopToolsTab(
          features: server(),
          featuresError: null,
          minBuild: null,
          latestBuild: 0,
          busy: false,
          onSetFeature: (k, s) => asked.add('$k=$s'),
          onSetPlan: (_) {},
          onSetUpdate: (_) {},
          parts: const {ShopToolsPart.tools},
          embedded: true,
          country: 'SA',
          outsidePackages: true,
        ),
      ),
    );
    final shown = [
      for (final k in keys)
        if (find.byKey(ValueKey('switch_$k')).evaluate().isNotEmpty) k,
    ];
    expect(shown.toSet(), {'staff_confirm', 'piece_barcode', 'photo_webp', 'staff_chat', 'phone_landscape', 'app_language', 'price_screen'});
    await t.tap(find.byKey(const ValueKey('switch_staff_chat')));
    expect(asked, ['staff_chat=on']);
    expect(find.byType(MiniSwitch), findsNWidgets(7));
  });
}
