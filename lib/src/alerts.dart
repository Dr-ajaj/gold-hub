import 'dart:convert';

import 'package:http/http.dart' as http;

import 'shop_link.dart';

enum AlertLevel { danger, warning, info }

class HubAlert {
  const HubAlert(this.shopName, this.level, this.title, this.detail);
  final String shopName;
  final AlertLevel level;
  final String title;
  final String detail;
}

/// Everything read from one shop's server for the alerts (REFERENCE §15:
/// license near its end, shop silent 3 days, old app build, pending sign-ups,
/// many refused sign-ins; plus the server price fetch health of §19).
class ShopSnapshot {
  const ShopSnapshot({
    required this.shopName,
    this.connected = true,
    this.license,
    this.presence = const [],
    this.pending = const [],
    this.pendingDevices = const [],
    this.authEvents = const [],
    this.priceHealth = const [],
    this.latestBuild = 0,
    this.serverVersion,
  });
  final String shopName;
  final bool connected;
  final Map<String, dynamic>? license;
  final List<Map<String, dynamic>> presence, pending, authEvents, priceHealth;

  /// Devices waiting for the developer's approval under «حماية الأجهزة»
  /// (admin_shop_devices rows with status == 'pending'); empty when the
  /// protection is off or the server is older than v157.
  final List<Map<String, dynamic>> pendingDevices;

  /// Newest published build of the shop app (site latest.json), 0 = unknown.
  final int latestBuild;

  /// SQL version of the shop's server (v168+); 0 = older than that, null =
  /// not read.
  final int? serverVersion;
}

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}');
int _int(Object? v) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}'.trim()) ?? 0;

/// Pure: the alerts of one shop at [now], most serious first.
List<HubAlert> alertsFor(ShopSnapshot s, DateTime now) {
  final out = <HubAlert>[];
  void add(AlertLevel l, String t, String d) =>
      out.add(HubAlert(s.shopName, l, t, d));

  if (!s.connected) {
    add(
      AlertLevel.warning,
      'غير متصل بخادم المحل',
      'افتح لوحة مطوّر المحل وصِله لتظهر تنبيهاته.',
    );
    return out;
  }

  final lic = s.license;
  if (lic != null) {
    if (lic['active'] == false) {
      add(AlertLevel.danger, 'الترخيص موقّف', 'لا يستطيع المحل العمل.');
    } else if (lic['type'] == 'until') {
      final until = _date(lic['until']);
      if (until != null) {
        final days = until
            .difference(DateTime(now.year, now.month, now.day))
            .inDays;
        if (days < 0) {
          add(AlertLevel.danger, 'انتهى الترخيص', 'انتهى منذ ${-days} يوم.');
        } else if (days <= 14) {
          add(
            AlertLevel.warning,
            'الترخيص يقترب من الانتهاء',
            'المتبقي $days يوم.',
          );
        }
      }
    }
    if (lic['paused'] == true) {
      add(AlertLevel.info, 'المحل موقّف مؤقتاً', 'موقّف من لوحة المطوّر.');
    }
  }

  final seen = [
    for (final p in s.presence)
      if (_date(p['last_seen']) case final d?) d,
  ];
  if (seen.isNotEmpty) {
    final last = seen.reduce((a, b) => a.isAfter(b) ? a : b);
    final days = now.difference(last).inDays;
    if (days >= 3) {
      add(AlertLevel.warning, 'المحل ما اتصل', 'آخر اتصال من $days أيام.');
    }
  }

  if (s.latestBuild > 0) {
    final old = s.presence
        .where((p) => _int(p['build']) > 0 && _int(p['build']) < s.latestBuild)
        .length;
    if (old > 0) {
      add(AlertLevel.info, 'نسخة قديمة', '$old جهاز ما زال على إصدار أقدم.');
    }
  }

  if (s.pending.isNotEmpty) {
    add(
      AlertLevel.info,
      'تسجيلات جديدة',
      '${s.pending.length} بانتظار الموافقة.',
    );
  }

  if (s.pendingDevices.isNotEmpty) {
    add(
      AlertLevel.info,
      'أجهزة بانتظار الموافقة',
      '${s.pendingDevices.length} جهاز بانتظار الموافقة.',
    );
  }

  final refused = s.authEvents.where((e) {
    final at = _date(e['at']);
    return e['outcome'] != 'success' &&
        at != null &&
        now.difference(at).inHours < 24;
  }).length;
  if (refused >= 5) {
    add(
      AlertLevel.warning,
      'محاولات دخول مرفوضة كثيرة',
      '$refused محاولة بآخر 24 ساعة.',
    );
  }

  if (s.priceHealth.any((h) => h['alert'] == true)) {
    add(
      AlertLevel.warning,
      'جلب الأسعار متوقف',
      'لم تُجلب أسعار ناجحة منذ أكثر من ساعة.',
    );
  }

  out.sort((a, b) => a.level.index.compareTo(b.level.index));
  return out;
}

/// Newest build of a shop app from its site latest.json (0 when unreadable).
Future<int> latestShopBuild(String shopId) async {
  try {
    final slug = shopId.replaceAll('_', '').toLowerCase();
    final r = await http
        .get(Uri.parse('https://dr-ajaj.github.io/$slug/latest.json'))
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return 0;
    final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    return _int(j['build']);
  } catch (_) {
    return 0;
  }
}

/// Reads one shop live (saved developer session) into a snapshot.
Future<ShopSnapshot> snapshotOf(ShopLink link) async {
  if (!await link.restore()) {
    return ShopSnapshot(shopName: link.shop.name, connected: false);
  }
  final r = await Future.wait<Object?>([
    link.license(),
    link.presence(),
    link.pendingUsers(),
    link.authEvents(),
    link.priceHealth(),
    latestShopBuild(link.shop.id),
    link.serverVersion(),
  ]);
  final lic = r[0] as Map<String, dynamic>?;
  final shopUuid = lic?['shop_id'];
  // Devices waiting for approval under «حماية الأجهزة» (v157+), minus the
  // developer's own account, so they surface in «تحتاج إلى إجراء».
  final pendingDevices = <Map<String, dynamic>>[];
  if (shopUuid is String) {
    final me = link.db.auth.currentUser?.email?.trim().toLowerCase();
    try {
      final j = await link.shopDevices(shopUuid);
      if (j != null && j['enabled'] == true) {
        for (final d in (j['devices'] as List? ?? const [])) {
          final m = (d as Map).cast<String, dynamic>();
          final email = '${m['email'] ?? ''}'.trim().toLowerCase();
          if ('${m['status']}' == 'pending' &&
              (me == null || me.isEmpty || email != me)) {
            pendingDevices.add(m);
          }
        }
      }
    } catch (_) {}
  }
  List<Map<String, dynamic>> mine(Object? l) => [
    for (final x in (l as List<Map<String, dynamic>>))
      if (shopUuid == null || x['shop_id'] == null || x['shop_id'] == shopUuid)
        x,
  ];
  return ShopSnapshot(
    shopName: link.shop.name,
    license: lic,
    presence: mine(r[1]),
    pending: r[2] as List<Map<String, dynamic>>,
    pendingDevices: pendingDevices,
    authEvents: mine(r[3]),
    priceHealth: mine(r[4]),
    latestBuild: r[5] as int,
    serverVersion: r[6] as int?,
  );
}

/// Pure: subscription payments due within 7 days or overdue (hub `billing`).
List<HubAlert> billingAlerts(
  List<Map<String, dynamic>> billing,
  Map<String, String> shopNames,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  return [
    for (final b in billing)
      if (_date(b['next_due']) case final due?)
        if (due.difference(today).inDays case final d when d <= 7)
          HubAlert(
            shopNames[b['shop_id']] ?? '${b['shop_id']}',
            d < 0 ? AlertLevel.danger : AlertLevel.warning,
            d < 0 ? 'دفعة متأخرة' : 'دفعة قرّبت',
            d < 0
                ? 'متأخرة ${-d} يوم.'
                : d == 0
                ? 'مستحقة اليوم.'
                : 'باقي $d يوم.',
          ),
  ];
}
