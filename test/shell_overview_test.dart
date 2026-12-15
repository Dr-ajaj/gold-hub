import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/alerts.dart';
import 'package:gold_hub/src/shell/overview.dart';
import 'package:gold_hub/src/shell/sections.dart';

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

  test('every section tab names a tool, and tools find their tab', () {
    expect(hubSections.length, 10);
    expect(toolLocation('تقارير الأعطال'), (secReleases, 2));
    expect(toolLocation('قفل تلقائي'), (secSecurity, 4));
    expect(toolLocation('نسخ احتياطي'), (secBackup, 0));
  });

  test('Syrian counts and dates', () {
    expect(shopsCountAr(1), 'محل واحد');
    expect(shopsCountAr(2), 'محلين');
    expect(shopsCountAr(6), '6 محلات');
    expect(dayAr(DateTime(2026, 12, 14)), 'الاثنين 14 كانون الأول');
  });
}
