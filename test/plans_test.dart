import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/plans.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_screen.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Packages, a shop's package and its data (2026-12-25).
void main() {
  final shop = HubShop('dar_dahab', 'مثال', 'SA', '', '');
  Widget app(Widget child) => MaterialApp(
    theme: hubTheme(),
    home: Directionality(textDirection: TextDirection.rtl, child: child),
  );
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(400, 6000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    HubPrefs.readOnly = false;
  }

  Plan plan(String id) => previewPlans.firstWhere((p) => p.id == id);

  test('the seed of v012 matches the sample packages', () {
    final sql = File(
      'supabase/migrations/20261231000000_v012_plans_and_reminders.sql',
    ).readAsStringSync();
    for (final p in previewPlans) {
      final row = RegExp(
        "\\('${p.id}', '${p.name}'.*?\\n.*?\\n\\s+'\\{(.*?)\\}'",
      ).firstMatch(sql)!;
      expect(row.group(1)!.split(',').toSet(), p.features, reason: p.id);
      expect(
        row.group(0),
        contains(
          '${p.monthBase!.toInt()}, ${p.month!.toInt()}, '
          '${p.lifeBase!.toInt()}, ${p.life!.toInt()}',
        ),
      );
      for (final MapEntry(:key, :value) in p.limits.entries) {
        expect(row.group(0), contains('"$key":$value'));
      }
    }
  });

  test('switches: only keys the shop server knows, only what differs', () {
    final server = {
      'features': [
        {'key': 'scrap', 'state': 'on'},
        {'key': 'workshop', 'state': 'on'},
        {'key': 'settings_tools', 'state': 'auto'},
        {'key': 'pma_prices', 'state': 'on'},
      ],
    };
    expect(planSwitchChanges(ShopPlan.of(plan('basic')), server), {
      'scrap': 'off',
      'workshop': 'off',
      'settings_tools': 'off',
    });
    expect(planSwitchChanges(ShopPlan.of(plan('pro')), server), {
      'workshop': 'off',
      'settings_tools': 'on',
    });
    expect(planSwitchChanges(ShopPlan.of(plan('pro')), null), isEmpty);
  });

  test('limits: only what the shop server knows; its other numbers stay', () {
    final server = {
      'features': [
        {
          'key': 'display_pieces',
          'limit_keys': ['categories', 'pieces', 'designs'],
          'limits': {
            'values': {'categories': 5, 'pieces': 1000, 'designs': 40},
          },
        },
        {
          'key': 'workshop',
          'limit_keys': ['workshops'],
          'limits': null,
        },
        {
          'key': 'shop_limits',
          'limit_keys': ['karats'],
          'limits': {
            'values': {'karats': 2},
          },
        },
      ],
    };
    expect(planLimitChanges(ShopPlan.of(plan('basic')), server), {
      'workshop': {'workshops': 5},
    });
    expect(planLimitChanges(ShopPlan.of(plan('complete')), server), {
      'display_pieces': {'categories': 20, 'pieces': 5000, 'designs': 40},
      'workshop': {'workshops': 20},
      'shop_limits': <String, int?>{},
    });
    final now = serverPlanLimits(server);
    expect(now.values, {'pieces': 1000, 'groups': 5, 'karats': 2});
    expect(now.known, {'pieces', 'groups', 'karats', 'workshops'});
    // An older shop server: nothing to change.
    expect(
      planLimitChanges(ShopPlan.of(plan('basic')), {
        'features': [
          {'key': 'workshop', 'state': 'on'},
        ],
      }),
      isEmpty,
    );
  });

  test('every feature is linked, never locked, or marked as not ready', () {
    final waiting = {
      for (final (_, l) in planFeatureGroups)
        for (final f in l)
          if (f.server == null && !f.always && f.built) f.key,
    };
    expect(waiting, {'compare', 'transfer', 'owner_panel'});
  });

  test('a shop row: follows the package, or keeps its own when custom', () {
    final p = ShopPlan.fromRow({'plan_id': 'pro'}, previewPlans)!;
    expect(p.priceFor('monthly'), 249);
    expect(p.priceFor('once'), 10320);
    expect(p.toRow('x')['features'], isNull);
    final c = p.customized(month: 220);
    final back = ShopPlan.fromRow(c.toRow('x'), previewPlans)!;
    expect(back.custom, isTrue);
    expect(back.month, 220);
    expect(back.limits, p.limits);
    expect(back.features, p.features);
    expect(ShopPlan.fromRow({'plan_id': 'gone'}, previewPlans), isNull);
    expect(ShopPlan.fromRow(null, previewPlans), isNull);
  });

  test('a month more: short months, still running, already ended', () {
    expect(addMonth(DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
    expect(addMonth(DateTime(2026, 12, 15)), DateTime(2027, 1, 15));
    final now = DateTime(2027, 3, 10, 14);
    expect(nextMonthlyEnd(DateTime(2027, 3, 12), now), DateTime(2027, 4, 12));
    expect(nextMonthlyEnd(DateTime(2027, 2, 1), now), DateTime(2027, 4, 10));
    expect(nextMonthlyEnd(null, now), DateTime(2027, 4, 10));
  });

  test('monthly: only the payments of the month that is due next', () {
    final r = paidSummary(
      {
        'kind': 'monthly',
        'amount': 249,
        'currency': 'SAR',
        'next_due': '2027-03-10',
      },
      [
        {'amount': 249, 'currency': 'SAR', 'paid_on': '2027-02-11'},
        {'amount': 249, 'currency': 'SAR', 'paid_on': '2027-02-10'},
      ],
      DateTime(2027, 2, 20),
    );
    expect(r.$2, 249);
    expect(r.$3, 0);
  });

  test('google maps links, typed limits and numbers', () {
    for (final u in [
      'https://maps.app.goo.gl/abc',
      'https://goo.gl/maps/abc',
      'https://www.google.com/maps/place/x',
      'https://maps.google.com/?q=1,2',
    ]) {
      expect(isGoogleMapsUrl(u), isTrue, reason: u);
    }
    for (final u in [
      'http://maps.app.goo.gl/abc',
      'https://evil.com/maps',
      'https://google.com.evil.io/maps',
      'https://goo.gl/abc',
      'maps',
    ]) {
      expect(isGoogleMapsUrl(u), isFalse, reason: u);
    }
    expect(parseLimit('2,000'), (2000,));
    expect(parseLimit(''), (null,));
    expect(parseLimit('كثير'), isNull);
    expect(planNumber(10320), '10,320');
    expect(limitText('users', 6), 'المالك + 6');
    expect(limitText('karats', null), 'الجميع');
  });

  testWidgets('catalog: four packages with both prices', (t) async {
    phone(t);
    await t.pumpWidget(app(const PlansScreen()));
    await t.pumpAndSettle();
    for (final x in ['149 ر.س شهرياً', '17,520 ر.س دائم']) {
      expect(find.text(x), findsOneWidget);
    }
    await t.tap(find.byKey(const ValueKey('plan_pro')));
    await t.pumpAndSettle();
    expect(find.text('الباقة الاحترافية'), findsOneWidget);
    expect(find.text('10,320'), findsOneWidget);
    expect(find.text('الأشكال'), findsNothing);
  });

  testWidgets('shop page: a feature switch makes the package custom', (
    t,
  ) async {
    phone(t);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 0)));
    await t.pump();
    expect(find.textContaining('باقة مخصصة'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('package_complete')));
    await t.pumpAndSettle();
    await t.tap(find.byType(FilledButton).last);
    await t.pumpAndSettle();
    expect(find.textContaining('الباقة الشاملة'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('featureSwitch_repairs')));
    await t.pump();
    expect(find.textContaining('باقة مخصصة'), findsOneWidget);
    expect(find.text('الشاملة'), findsNWidgets(2)); // segment + «تبدأ من»
    for (final (k, _) in shopDataFields) {
      expect(find.byKey(ValueKey('data_$k')), findsOneWidget);
    }
  });

  testWidgets('read-only mode blocks package changes', (t) async {
    phone(t);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 0)));
    await t.pump();
    HubPrefs.readOnly = true;
    await t.tap(find.byKey(const ValueKey('package_basic')));
    await t.pump();
    HubPrefs.readOnly = false;
    expect(find.textContaining('باقة مخصصة'), findsOneWidget);
    expect(previewShopData, isNotEmpty);
  });
}
