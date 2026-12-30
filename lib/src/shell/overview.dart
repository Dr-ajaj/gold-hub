import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../alerts.dart';
import '../insights.dart';
import '../preview_data.dart';
import '../shop_link.dart';
import '../shop_tools_tab.dart' show ShopToolsTab;
import '../tool_screens_4.dart';
import '../hub_prefs.dart';
import '../support_pulse.dart';

/// State of one shop as the new panel shows it (tag + filter chips).
enum ShopState { loading, offline, active, ending, stopped }

/// Days until a dated license ends (negative = ended), null otherwise.
int? licenseDaysLeft(Map<String, dynamic>? lic, DateTime now) {
  if (lic == null || lic['type'] != 'until') return null;
  final until = DateTime.tryParse('${lic['until'] ?? ''}');
  if (until == null) return null;
  return until.difference(DateTime(now.year, now.month, now.day)).inDays;
}

/// Pure: the state of a shop from its live snapshot (null = not read yet).
ShopState shopState(ShopSnapshot? s, DateTime now) {
  if (s == null) return ShopState.loading;
  if (!s.connected) return ShopState.offline;
  final lic = s.license;
  if (lic == null) return ShopState.offline;
  if (lic['active'] == false || lic['paused'] == true) return ShopState.stopped;
  final d = licenseDaysLeft(lic, now);
  if (d != null && d < 0) return ShopState.stopped;
  if (d != null && d <= 30) return ShopState.ending;
  return ShopState.active;
}

/// Tag text of a shop (more precise than the filter word).
String shopStateLabel(ShopSnapshot? s, DateTime now) {
  final st = shopState(s, now);
  return switch (st) {
    ShopState.loading => 'جارٍ التحميل',
    ShopState.offline => 'غير متصل',
    ShopState.active => 'فعّال',
    ShopState.ending => 'ينتهي قريباً',
    ShopState.stopped =>
      s!.license?['active'] == false
          ? 'موقوف'
          : s.license?['paused'] == true
          ? 'موقّف مؤقتاً'
          : 'انتهى الترخيص',
  };
}

/// Newest app build reported by the shop's devices (0 = unknown).
int newestBuild(ShopSnapshot? s) {
  var b = 0;
  for (final p in s?.presence ?? const <Map<String, dynamic>>[]) {
    final v = p['build'];
    final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
    if (n > b) b = n;
  }
  return b;
}

/// Devices online now.
int onlineCount(ShopSnapshot? s) =>
    s?.presence.where((p) => p['online'] == true).length ?? 0;

/// Last time any device of the shop was seen.
DateTime? lastSeen(ShopSnapshot? s) {
  DateTime? last;
  for (final p in s?.presence ?? const <Map<String, dynamic>>[]) {
    final d = DateTime.tryParse('${p['last_seen'] ?? ''}');
    if (d != null && (last == null || d.isAfter(last))) last = d;
  }
  return last;
}

/// «هلق»، «قبل 9 دقايق»، «مبارح»… (Syrian).
String agoAr(DateTime? t, DateTime now) {
  if (t == null) return '—';
  final d = now.difference(t.toLocal());
  if (d.inMinutes < 2) return 'الآن';
  if (d.inMinutes < 60) return 'قبل ${d.inMinutes} دقيقة';
  if (d.inHours < 24) {
    return d.inHours == 1 ? 'قبل ساعة' : 'قبل ${d.inHours} ساعات';
  }
  if (d.inDays == 1) return 'مبارح';
  return 'قبل ${d.inDays} يوم';
}

const _weekdays = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];
const _months = [
  'كانون التاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين التاني',
  'كانون الأول',
];

/// «الاثنين 14 كانون الأول».
String dayAr(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

/// «محل واحد»، «محلين»، «6 محلات»، «12 محل».
String shopsCountAr(int n) => n == 0
    ? 'لا توجد محلات'
    : n == 1
    ? 'محل واحد'
    : n == 2
    ? 'محلين'
    : n <= 10
    ? '$n محلات'
    : '$n محل';

/// What the home and the side bar show, read once per load. Null numbers
/// are unknown (shown as «—»); nothing here is ever made up.
class HubOverview {
  HubOverview({
    this.snaps = const {},
    this.alerts = const [],
    this.crashes24h,
    this.supportUnread,
    this.billingDue,
    this.bills = const [],
    this.contracts = const [],
    this.plans = const {},
    this.packages = const {},
    this.support = const [],
    this.requests = const [],
    this.deviceRequests = const [],
    this.loadedAt,
    this.loaded = false,
  });

  /// Live snapshot per shop id.
  final Map<String, ShopSnapshot> snaps;

  /// Same alerts as «التنبيهات» (license, silence, builds, sign-ins,
  /// prices, payments, contracts), most serious first.
  final List<HubAlert> alerts;

  /// Open error kinds seen in the last 24 hours (null = table missing).
  final int? crashes24h;

  /// Support messages not read yet (null = no shop could be read).
  final int? supportUnread;

  /// Payments due within 7 days or late.
  final int? billingDue;

  /// Hub `billing` rows (next payment per shop); amounts are never shown.
  final List<Map<String, dynamic>> bills;

  /// Hub `contracts` rows (end dates for the calendar).
  final List<Map<String, dynamic>> contracts;

  /// Saved plan value per shop id (trial / basic / full, old values too).
  final Map<String, String?> plans;

  /// Name of each shop's package (hub `shop_plans` + `plans`), by shop id.
  final Map<String, String> packages;

  /// What the shops table shows in «الخطة»: «ماسية · تجربة», «ماسية · شهري»…
  String planLabel(HubShop s) =>
      shopPlanLabel(
        package: packages[s.id],
        serverPlan: plans[s.id],
        billKind: bill(s)?['kind'],
      ) ??
      '—';

  /// Support conversations per shop server (same rows as «رسائل الدعم»).
  final List<ServerRows> support;

  /// Chat requests waiting for «قبول» (shop v201), oldest first. They count
  /// in [supportUnread] and are listed on «الرسائل» too (2026-12-30: the
  /// head said «2 ناطرة رد» over one conversation).
  final List<ShopRow> requests;

  /// «اطلب الموافقة من الدعم» of devices still waiting (shop v202).
  final List<ShopRow> deviceRequests;

  /// Unread messages alone (without [requests]).
  int get unreadMessages => [for (final s in support) unreadOf(s.rows)].fold<int>(0, (a, b) => a + b);

  /// Same as the last look of the pulse: equal = nothing to redraw.
  String get supportSignature => SupportPulseData(support: support, requests: requests, devices: deviceRequests).signature;

  /// This overview with a fresh look at support ([SupportPulse]).
  HubOverview withSupport(SupportPulseData d) {
    final read = {for (final s in d.support) s.shop.id};
    // A server the look could not read keeps what it had.
    final support = [...d.support, for (final s in this.support) if (!read.contains(s.shop.id)) s];
    final unread = [for (final s in support) unreadOf(s.rows)].fold<int>(0, (a, b) => a + b) + d.requests.length;
    return HubOverview(
      snaps: snaps,
      alerts: alerts,
      crashes24h: crashes24h,
      supportUnread: support.isEmpty && supportUnread == null ? null : unread,
      billingDue: billingDue,
      bills: bills,
      contracts: contracts,
      plans: plans,
      packages: packages,
      support: support,
      requests: d.requests,
      deviceRequests: d.devices,
      loadedAt: loadedAt,
      loaded: loaded,
    );
  }

  /// When this was read.
  final DateTime? loadedAt;
  final bool loaded;

  /// Next payment row of a shop.
  Map<String, dynamic>? bill(HubShop s) =>
      bills.where((b) => b['shop_id'] == s.id).firstOrNull;

  /// Payments due this month (late ones included) and how many are late.
  (int, int) dueThisMonth(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month + 1);
    var due = 0, late = 0;
    for (final b in bills) {
      final d = DateTime.tryParse('${b['next_due'] ?? ''}');
      if (d == null || !d.isBefore(end)) continue;
      due++;
      if (d.isBefore(today)) late++;
    }
    return (due, late);
  }

  /// Oldest unread support message (when the waiting started).
  DateTime? get oldestUnread {
    DateTime? t;
    for (final srv in support) {
      for (final m in srv.rows) {
        if (m['from_developer'] == true || m['read_at'] != null) continue;
        final d = DateTime.tryParse('${m['created_at'] ?? ''}');
        if (d != null && (t == null || d.isBefore(t))) t = d;
      }
    }
    return t;
  }

  ShopSnapshot? snap(HubShop s) => snaps[s.id];

  List<ShopSnapshot> get connected => [
    for (final s in snaps.values)
      if (s.connected) s,
  ];

  /// Connected shops with a serious (danger/warning) alert of their own.
  int shopsNeedingAttention(List<HubShop> shops, DateTime now) =>
      shops.where((s) {
        final x = snaps[s.id];
        return x != null &&
            x.connected &&
            alertsFor(x, now).any((a) => a.level != AlertLevel.info);
      }).length;
}

/// Reads the live state of every shop + hub tables for the overview.
/// Preview (hub == null) uses the preview data.
Future<HubOverview> loadOverview(
  SupabaseClient? hub,
  List<HubShop> shops,
) async {
  final now = DateTime.now();
  final names = {for (final s in shops) s.id: s.name};
  if (hub == null) {
    final live = previewLive();
    final snaps = {for (final l in live) l.shop.id: l.snap};
    final crashes = previewCrashes();
    return HubOverview(
      snaps: snaps,
      alerts: _sorted([
        ...billingAlerts(previewBilling.$1, names, now),
        ...contractAlerts(previewContracts(), names, now),
        for (final s in snaps.values) ...alertsFor(s, now),
      ]),
      crashes24h: _recentCrashes(crashes, now),
      supportUnread: [for (final r in previewSupport()) supportUnread(r.rows)]
              .fold<int>(0, (a, b) => a + b) +
          previewChatRequests().length,
      billingDue: billingAlerts(previewBilling.$1, names, now).length,
      bills: previewBilling.$1,
      contracts: previewContracts(),
      plans: {
        for (final s in shops)
          s.id: s.id == 'dar_dahab'
              ? previewFeatures['plan'] as String
              : 'trial',
      },
      support: previewSupport(),
      requests: previewChatRequests(),
      deviceRequests: previewDeviceRequests(),
      loadedAt: now,
      loaded: true,
    );
  }

  // Packages live in the hub, so they show even when a shop's server is not
  // reached (the «—» of 2026-12-28 was a package shop: only the shop
  // server's old plan value was read).
  final packages = <String, String>{};
  try {
    final names = {
      for (final p in await hub.from('plans').select('id,name'))
        '${p['id']}': '${p['name']}',
    };
    for (final r in await hub.from('shop_plans').select('shop_id,plan_id')) {
      final n = names['${r['plan_id']}'];
      if (n != null) packages['${r['shop_id']}'] = n;
    }
  } catch (_) {}

  var unread = 0;
  var unreadKnown = false;
  final plans = <String, String?>{};
  final support = <ServerRows>[];
  final requests = <ShopRow>[], deviceRequests = <ShopRow>[];
  await SupportReads.load();
  final snaps = await Future.wait([
    for (final s in shops)
      () async {
        // One client per read, ended after it: the home page reads every
        // minute, and a client left open would keep its token timer.
        ShopLink? link;
        try {
          final l = link = ShopLink(s, hub);
          final snap = await snapshotOf(l);
          if (snap.connected) {
            final uuid = snap.license?['shop_id'];
            await Future.wait([
              () async {
                try {
                  final rows = SupportReads.apply(s.id, await l.supportInbox());
                  support.add(ServerRows(s, rows));
                  unread += supportUnread(rows);
                  unreadKnown = true;
                } catch (_) {}
              }(),
              () async {
                // Requests for a chat waiting for «قبول» (shop v201) count too.
                try {
                  final live = await l.supportSessions();
                  for (final x in live ?? const <Map<String, dynamic>>[]) {
                    if (x['status'] == 'pending') requests.add((shop: s, x: x));
                  }
                  unread += live?.where((x) => x['status'] == 'pending').length ?? 0;
                } catch (_) {}
              }(),
              () async {
                // «اطلب الموافقة من الدعم» (shop v202).
                if (!HubPrefs.can('devices.decide')) return;
                try {
                  for (final x in await l.deviceRequests() ?? const <Map<String, dynamic>>[]) {
                    deviceRequests.add((shop: s, x: x));
                  }
                } catch (_) {}
              }(),
              () async {
                if (uuid == null) return;
                try {
                  plans[s.id] = (await l.features('$uuid'))?['plan'] as String?;
                } catch (_) {}
              }(),
            ]);
          }
          return MapEntry(s.id, snap);
        } catch (_) {
          return MapEntry(
            s.id,
            ShopSnapshot(shopName: s.name, connected: false),
          );
        } finally {
          final done = link;
          if (done != null) unawaited(done.dispose());
        }
      }(),
  ]);

  var bills = <Map<String, dynamic>>[];
  var contracts = <Map<String, dynamic>>[];
  int? crashes;
  int? billingDue;
  try {
    bills = List<Map<String, dynamic>>.from(await hub.from('billing').select());
    billingDue = billingAlerts(bills, names, now).length;
  } catch (_) {}
  try {
    contracts = List<Map<String, dynamic>>.from(
      await hub.from('contracts').select(),
    );
  } catch (_) {}
  try {
    final r = await hub
        .from('crash_reports')
        .select('last_at,resolved_at')
        .gte(
          'last_at',
          now.subtract(const Duration(hours: 24)).toUtc().toIso8601String(),
        );
    crashes = _recentCrashes(List<Map<String, dynamic>>.from(r), now);
  } catch (_) {}

  final map = Map.fromEntries(snaps);
  return HubOverview(
    snaps: map,
    alerts: _sorted([
      ...billingAlerts(bills, names, now),
      ...contractAlerts(contracts, names, now),
      for (final s in map.values) ...alertsFor(s, now),
    ]),
    crashes24h: crashes,
    supportUnread: unreadKnown ? unread : null,
    billingDue: billingDue,
    bills: bills,
    contracts: contracts,
    plans: plans,
    packages: packages,
    support: support,
    requests: requests..sort((a, b) => '${a.x['requested_at']}'.compareTo('${b.x['requested_at']}')),
    deviceRequests: deviceRequests..sort((a, b) => '${b.x['created_at']}'.compareTo('${a.x['created_at']}')),
    loadedAt: now,
    loaded: true,
  );
}

/// «الخطة» of a shop: the package's name (or the shop server's older plan),
/// then «تجربة» while the plan is a trial, else how it is paid («شهري» /
/// «دائم»). Null when nothing is known.
String? shopPlanLabel({String? package, String? serverPlan, Object? billKind}) {
  final trial = serverPlan == 'trial';
  final name = package ?? (trial ? null : ShopToolsTab.planName(serverPlan));
  if (name == null) return trial ? 'تجربة' : null;
  final tail = trial
      ? 'تجربة'
      : switch (billKind) {
          'monthly' => 'شهري',
          'once' => 'دائم',
          'yearly' => 'سنوي',
          _ => null,
        };
  return tail == null ? name : '$name · $tail';
}

List<HubAlert> _sorted(List<HubAlert> a) =>
    a..sort((x, y) => x.level.index.compareTo(y.level.index));

/// Open error kinds whose last occurrence is in the last 24 hours.
int _recentCrashes(List<Map<String, dynamic>> rows, DateTime now) =>
    rows.where((m) {
      final t = DateTime.tryParse('${m['last_at'] ?? ''}');
      return m['resolved_at'] == null &&
          t != null &&
          now.difference(t) < const Duration(hours: 24);
    }).length;
