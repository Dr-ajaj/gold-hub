import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/alerts.dart';
import 'package:gold_hub/src/insights.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  test('health score: healthy 100, unknown when not connected', () {
    final ok = ShopSnapshot(
      shopName: 'x',
      license: {'type': 'until', 'until': '2027-06-30', 'active': true},
      presence: [
        {'last_seen': '2026-12-10T10:00:00', 'build': 25},
      ],
      latestBuild: 25,
    );
    expect(healthScore(ok, now), 100);
    expect(healthScore(ok, now, storagePct: 85), 90);
    expect(healthScore(ok, now, storagePct: 95), 80);
    expect(
      healthScore(const ShopSnapshot(shopName: 'x', connected: false), now),
      null,
    );
    final bad = ShopSnapshot(shopName: 'x', license: {'active': false});
    expect(healthScore(bad, now), 65);
  });
  test('per day + active users', () {
    final rows = [
      {'at': '2026-12-10T09:00:00', 'outcome': 'success', 'email': 'a'},
      {'at': '2026-12-10T08:00:00', 'outcome': 'success', 'email': 'a'},
      {'at': '2026-12-04T08:00:00', 'outcome': 'success', 'email': 'b'},
      {'at': '2026-11-01T08:00:00', 'outcome': 'success', 'email': 'c'},
    ];
    expect(perDay(rows, now), [1, 0, 0, 0, 0, 0, 2]);
    expect(activeUsers(rows, now), 2);
  });
  test('total in USD with missing rates', () {
    final (t, miss) = totalUsd(
      [
        {'amount': 50, 'currency': 'USD'},
        {'amount': 300, 'currency': 'SAR'},
        {'amount': 10, 'currency': 'TRY'},
      ],
      {'SAR': 0.25},
    );
    expect(t, 125);
    expect(miss, {'TRY'});
  });
  test('contract alerts inside the reminder window', () {
    final a = contractAlerts(
      [
        {'shop_id': 's', 'ends_on': '2026-12-20', 'remind_days': 30},
        {'shop_id': 't', 'ends_on': '2027-12-20', 'remind_days': 30},
        {'shop_id': 'u', 'ends_on': '2026-12-01'},
      ],
      {'s': 'S'},
      now,
    );
    expect([for (final x in a) x.title], ['العقد يقترب من الانتهاء', 'انتهى العقد']);
  });
}
