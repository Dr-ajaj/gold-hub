import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alerts.dart';

/// What the admin did with an alert.
enum AlertMark { open, read, deleted, later }

/// One alert that came up at some time: what it said, and its state.
class AlertItem {
  const AlertItem({
    required this.id,
    required this.shop,
    required this.title,
    required this.detail,
    required this.level,
    required this.first,
    required this.last,
    required this.at,
    this.state = AlertMark.open,
    this.until,
    this.over = false,
  });
  final String id, shop, title, detail;
  final AlertLevel level;

  /// First and last time it was seen; [at] = the last change of its state.
  final DateTime first, last, at;
  final AlertMark state;

  /// «ذكّرني لاحقاً»: hidden until then, then open again.
  final DateTime? until;

  /// The problem itself went away.
  final bool over;

  AlertItem copyWith({
    String? detail,
    AlertLevel? level,
    DateTime? last,
    bool? over,
  }) => AlertItem(
    id: id,
    shop: shop,
    title: title,
    detail: detail ?? this.detail,
    level: level ?? this.level,
    first: first,
    last: last ?? this.last,
    at: at,
    state: state,
    until: until,
    over: over ?? this.over,
  );

  AlertItem marked(AlertMark s, DateTime now, {DateTime? until}) => AlertItem(
    id: id,
    shop: shop,
    title: title,
    detail: detail,
    level: level,
    first: first,
    last: last,
    at: now,
    state: s,
    until: until,
    over: over,
  );

  static DateTime? _d(Object? v) => DateTime.tryParse('${v ?? ''}')?.toLocal();
  static String _s(DateTime d) => d.toUtc().toIso8601String();

  static AlertItem? fromJson(String id, Object? v) {
    if (v is! Map) return null;
    final first = _d(v['first']);
    if (first == null) return null;
    return AlertItem(
      id: id,
      shop: '${v['shop'] ?? ''}',
      title: '${v['title'] ?? ''}',
      detail: '${v['detail'] ?? ''}',
      level: AlertLevel.values.asNameMap()[v['level']] ?? AlertLevel.info,
      first: first,
      last: _d(v['last']) ?? first,
      at: _d(v['at']) ?? first,
      state: AlertMark.values.asNameMap()[v['state']] ?? AlertMark.open,
      until: _d(v['until']),
      over: v['over'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'shop': shop,
    'title': title,
    'detail': detail,
    'level': level.name,
    'first': _s(first),
    'last': _s(last),
    'at': _s(at),
    'state': state.name,
    if (until != null) 'until': _s(until!),
    if (over) 'over': true,
  };
}

typedef AlertItems = Map<String, AlertItem>;

/// How many past alerts are kept, newest first.
const alertHistoryLimit = 200;

/// Pure: [saved] with the alerts that stand [now]. A new one is added, one
/// that is gone is marked as over; an alert that nothing tells apart from the
/// next (no mark) and comes back after it was over counts as new.
/// [connected] = shops really read now: a shop we could not reach says
/// nothing about its alerts.
AlertItems seenAlerts(
  AlertItems saved,
  List<HubAlert> current,
  DateTime now, {
  required bool Function(String shop) connected,
}) {
  final out = {...saved};
  final live = <String>{};
  for (final a in current) {
    live.add(a.id);
    final was = out[a.id];
    out[a.id] = was == null || (was.over && a.mark.isEmpty)
        ? AlertItem(
            id: a.id,
            shop: a.shopName,
            title: a.title,
            detail: a.detail,
            level: a.level,
            first: now,
            last: now,
            at: now,
          )
        : was.copyWith(
            detail: a.detail,
            level: a.level,
            // Once a day is enough: no write for every look.
            last: now.difference(was.last).inHours >= 24 ? now : was.last,
            over: false,
          );
  }
  for (final x in saved.values) {
    if (!live.contains(x.id) && !x.over && connected(x.shop)) {
      out[x.id] = x.copyWith(over: true, last: now);
    }
  }
  return _kept(out);
}

AlertItems _kept(AlertItems m) {
  if (m.length <= alertHistoryLimit) return m;
  final l = m.values.toList()..sort((a, b) => b.last.compareTo(a.last));
  // What still stands is never forgotten, or it would come back as new.
  return {
    for (final (i, x) in l.indexed)
      if (i < alertHistoryLimit || !x.over) x.id: x,
  };
}

/// Pure: two devices' copies as one: per alert, the later decision wins.
AlertItems mergeAlerts(AlertItems a, AlertItems b) => _kept({
  ...a,
  for (final MapEntry(:key, value: y) in b.entries)
    key: switch (a[key]) {
      null => y,
      final x => (x.at.isAfter(y.at) ? x : y).copyWith(
        last: x.last.isAfter(y.last) ? x.last : y.last,
        detail: (x.last.isAfter(y.last) ? x : y).detail,
        over: (x.last.isAfter(y.last) ? x : y).over,
      ),
    },
});

/// Pure: is this alert on the list now? A deleted one is not, one put off is
/// not until its time.
bool alertShown(AlertItem? x, DateTime now) => switch (x?.state) {
  null || AlertMark.open || AlertMark.read => true,
  AlertMark.deleted => false,
  AlertMark.later => x!.until == null || !x.until!.isAfter(now),
};

/// The alerts' states: in the hub's `hub_settings` (key «alerts», no SQL
/// needed), so the phone and the iPad see the same; a copy on this device
/// shows at once and stays when the hub cannot be reached.
class AlertStore {
  AlertStore(this.hub);
  final SupabaseClient? hub;
  static const key = 'alerts';

  /// The states as last read on this device (the home page reads them too).
  static AlertItems items = {};

  /// False after the hub refused or could not be reached: this device only.
  bool synced = true;

  static AlertItems decode(Object? v) {
    final m = v is Map ? v['items'] : null;
    return {
      if (m is Map)
        for (final MapEntry(:key, :value) in m.entries)
          '$key': ?AlertItem.fromJson('$key', value),
    };
  }

  static Map<String, dynamic> encode(AlertItems m) => {
    'items': {for (final x in m.values) x.id: x.toJson()},
  };

  /// «مسح المنتهي من السجل».
  Future<AlertItems> replace(AlertItems next) => save(next, forget: true);

  Future<AlertItems> _local() async {
    try {
      final s = (await SharedPreferences.getInstance()).getString('hub_alerts');
      return s == null ? {} : decode(jsonDecode(s));
    } catch (_) {
      return {};
    }
  }

  Future<AlertItems> _remote() async {
    final r = await hub!
        .from('hub_settings')
        .select('value')
        .eq('key', key)
        .maybeSingle();
    return decode(r?['value']);
  }

  Future<AlertItems> load() async {
    if (hub == null) return items;
    var m = mergeAlerts(await _local(), items);
    try {
      m = mergeAlerts(m, await _remote());
      synced = true;
    } catch (_) {
      synced = false;
    }
    return items = m;
  }

  static Future<void> _queue = Future.value();

  /// Saves [next] over what the other device wrote meanwhile. One save at a
  /// time, each with everything marked until then, so two quick presses never
  /// undo each other.
  /// [forget]: what is over and [next] has not is dropped on the hub too.
  Future<AlertItems> save(AlertItems next, {bool forget = false}) async {
    items = next;
    if (hub == null) return next;
    final turn = _queue.then((_) => _write(forget));
    _queue = turn.then((_) {}, onError: (_) {});
    await turn;
    return items;
  }

  Future<void> _write(bool forget) async {
    try {
      final merged = mergeAlerts(await _remote(), items);
      if (forget) {
        merged.removeWhere((k, x) => x.over && !items.containsKey(k));
      }
      await hub!.from('hub_settings').upsert({
        'key': key,
        'value': encode(merged),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      // Marks made while this was on its way stay.
      items = mergeAlerts(merged, items);
      synced = true;
    } catch (_) {
      synced = false;
    }
    try {
      await (await SharedPreferences.getInstance()).setString(
        'hub_alerts',
        jsonEncode(encode(items)),
      );
    } catch (_) {}
  }
}
