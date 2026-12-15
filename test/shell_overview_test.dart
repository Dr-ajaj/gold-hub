import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/alerts.dart';
import 'package:gold_hub/src/shell/overview.dart';
import 'package:gold_hub/src/shell/sections.dart';
import 'package:gold_hub/src/tools_section.dart';

void main() {
  final now = DateTime(2026, 12, 15, 10);
  ShopSnapshot lic(Map<String, dynamic> l) =>
      ShopSnapshot(shopName: 'x', license: l);

  test('shop state from the license', () {
    expect(shopState(null, now), ShopState.loading);
    expect(
      shopState(const ShopSnapshot(shopName: 'x', connected: false), now),
      ShopState.offline,
    );
    expect(
      shopState(
        lic({'type': 'until', 'until': '2027-06-30', 'active': true}),
        now,
      ),
      ShopState.active,
    );
    expect(
      shopState(
        lic({'type': 'until', 'until': '2027-01-10', 'active': true}),
        now,
      ),
      ShopState.ending,
    );
    expect(
      shopState(
        lic({'type': 'until', 'until': '2026-12-01', 'active': true}),
        now,
      ),
      ShopState.stopped,
    );
    expect(
      shopState(lic({'type': 'forever', 'active': false}), now),
      ShopState.stopped,
    );
  });

  test(
    'four pages, and every hub tool has a place or is hidden on purpose',
    () {
      expect(hubPages.length, 4);
      for (final (_, tools) in hubToolGroups) {
        for (final t in tools) {
          expect(toolPlaces[t.label], isNotNull, reason: t.label);
        }
      }
      expect(toolPlaces['خريطة المحلات'], ToolPlace.hidden);
      expect(toolPlaces['قفل تلقائي'], ToolPlace.settings);
      for (final (_, tool) in advancedTools) {
        expect(toolPlaces[tool], ToolPlace.advanced, reason: tool);
      }
    },
  );

  test('Syrian counts and dates', () {
    expect(shopsCountAr(1), 'محل واحد');
    expect(shopsCountAr(2), 'محلين');
    expect(shopsCountAr(6), '6 محلات');
    expect(dayAr(DateTime(2026, 12, 14)), 'الاثنين 14 كانون الأول');
  });
}
