import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/alerts.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  List<String> titles(ShopSnapshot s) => [
    for (final a in alertsFor(s, now)) a.title,
  ];

  test('healthy shop: no alerts', () {
    expect(
      titles(
        ShopSnapshot(
          shopName: 'x',
          license: {'type': 'until', 'until': '2027-06-30', 'active': true},
          presence: [
            {'last_seen': '2026-12-10T10:00:00', 'build': 25},
          ],
          latestBuild: 25,
        ),
      ),
      isEmpty,
    );
  });
  test('license near end, expired, stopped', () {
    expect(
      titles(
        ShopSnapshot(
          shopName: 'x',
          license: {'type': 'until', 'until': '2026-12-20', 'active': true},
        ),
      ),
      ['الترخيص يقترب من الانتهاء'],
    );
    expect(
      titles(
        ShopSnapshot(
          shopName: 'x',
          license: {'type': 'until', 'until': '2026-12-01', 'active': true},
        ),
      ),
      ['انتهى الترخيص'],
    );
    expect(
      titles(
        ShopSnapshot(
          shopName: 'x',
          license: {'type': 'forever', 'active': false},
        ),
      ),
      ['الترخيص موقّف'],
    );
  });
  test('silent 3 days, old build, pending, refused, prices', () {
    final t = titles(
      ShopSnapshot(
        shopName: 'x',
        presence: [
          {'last_seen': '2026-12-06T10:00:00', 'build': 23},
        ],
        latestBuild: 25,
        pending: [{}],
        authEvents: [
          for (var i = 0; i < 5; i++)
            {'outcome': 'denied_blocked', 'at': '2026-12-10T0$i:00:00'},
        ],
        priceHealth: [
          {'alert': true},
        ],
      ),
    );
    expect(
      t,
      containsAll([
        'المحل ما اتصل',
        'نسخة قديمة',
        'تسجيلات جديدة',
        'محاولات دخول مرفوضة كثيرة',
        'جلب الأسعار متوقف',
      ]),
    );
  });
  test('devices waiting for approval', () {
    expect(
      titles(
        ShopSnapshot(
          shopName: 'x',
          pendingDevices: [
            {'id': 'a', 'status': 'pending'},
            {'id': 'b', 'status': 'pending'},
          ],
        ),
      ),
      ['أجهزة بانتظار الموافقة'],
    );
    expect(titles(const ShopSnapshot(shopName: 'x')), isEmpty);
  });
  test('4 refused sign-ins are not an alert', () {
    expect(
      titles(
        ShopSnapshot(
          shopName: 'x',
          authEvents: [
            for (var i = 0; i < 4; i++)
              {'outcome': 'denied_blocked', 'at': '2026-12-10T0$i:00:00'},
          ],
        ),
      ),
      isEmpty,
    );
  });
  test('not connected', () {
    expect(titles(const ShopSnapshot(shopName: 'x', connected: false)), [
      'غير متصل بخادم المحل',
    ]);
  });
  test('billing: due soon and overdue', () {
    final a = billingAlerts(
      [
        {'shop_id': 'a', 'next_due': '2026-12-15'},
        {'shop_id': 'b', 'next_due': '2026-12-08'},
        {'shop_id': 'c', 'next_due': '2027-01-30'},
      ],
      {'a': 'A'},
      now,
    );
    expect([for (final x in a) x.title], ['دفعة قرّبت', 'دفعة متأخرة']);
    expect(a.first.shopName, 'A');
  });
}
