/// «الرسائل» without pulling to refresh (2026-12-30).
///
/// * [SupportReads]: what the developer has read, per conversation, kept on
///   this device too. A shop server before v182 has no way to mark a message
///   read except by answering it, so its dot never cleared; with the mark the
///   hub counts it as read all the same. On v182+ the server's own read_at
///   is set as well.
/// * [SupportPulse]: one light look at every shop server every 45 seconds
///   while the hub is on screen: its support messages, chat requests (v201)
///   and device requests (v202). Never two looks at once, none while the app
///   is in the background (one right away on coming back), each look gives up
///   after 25 seconds, the links to the servers are kept (no new client per
///   look) and the screen is redrawn only when something changed.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'hub_prefs.dart';
import 'shop_link.dart';
import 'tool_screens_4.dart' show ServerRows, supportUnread;

/// [supportUnread] under a name a class field cannot hide.
int unreadOf(List<Map<String, dynamic>> rows) => supportUnread(rows);

/// A chat request waiting for «قبول» (shop v201) or a device asking for
/// approval (shop v202), with its shop.
typedef ShopRow = ({HubShop shop, Map<String, dynamic> x});

/// Local «read up to» marks: conversation key → the newest message read.
class SupportReads {
  static final _marks = <String, String>{};
  static bool _loaded = false;

  /// Keeps the marks in memory only (previews, tests).
  static bool memoryOnly = false;
  static const _pref = 'support_read_marks';

  static String key(String hubShop, Object? shopUuid, Object? member) => '$hubShop|$shopUuid|${member ?? ''}';

  static Future<void> load() async {
    if (_loaded || memoryOnly) return;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_pref);
      if (raw != null) _marks.addAll((jsonDecode(raw) as Map).cast<String, String>());
    } catch (_) {}
    _loaded = true;
  }

  static Future<void> _save() async {
    if (memoryOnly) return;
    try {
      await (await SharedPreferences.getInstance()).setString(_pref, jsonEncode(_marks));
    } catch (_) {}
  }

  /// Messages from the shop up to the conversation's mark count as read.
  static List<Map<String, dynamic>> apply(String hubShop, List<Map<String, dynamic>> rows) {
    if (_marks.isEmpty) return rows;
    for (final m in rows) {
      if (m['from_developer'] == true || m['read_at'] != null) continue;
      final mark = _marks[key(hubShop, m['shop_id'], m['member_id'])];
      if (mark != null && '${m['created_at']}'.compareTo(mark) <= 0) m['read_at'] = mark;
    }
    return rows;
  }

  /// «تم القراءة»: everything in [conversation] up to its newest message.
  static Future<void> mark(String hubShop, List<Map<String, dynamic>> conversation) async {
    if (conversation.isEmpty) return;
    final last = conversation.map((m) => '${m['created_at']}').reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    final first = conversation.first;
    _marks[key(hubShop, first['shop_id'], first['member_id'])] = last;
    for (final m in conversation) {
      if (m['from_developer'] != true) m['read_at'] ??= last;
    }
    await _save();
  }

  /// Tests start clean.
  @visibleForTesting
  static void reset() {
    _marks.clear();
    _loaded = false;
  }
}

/// What one look found on every server.
class SupportPulseData {
  const SupportPulseData({this.support = const [], this.requests = const [], this.devices = const []});
  final List<ServerRows> support;
  final List<ShopRow> requests, devices;

  /// Unread messages plus waiting chat requests (the badge).
  int get waiting => [for (final s in support) supportUnread(s.rows)].fold<int>(0, (a, b) => a + b) + requests.length;

  /// Changes when anything shown changes; equal looks redraw nothing.
  String get signature => [
    for (final s in support)
      for (final m in s.rows) '${s.shop.id}:${m['id']}:${m['read_at'] == null ? 0 : 1}',
    for (final r in requests) 'r:${r.x['id']}:${r.x['status']}',
    for (final d in devices) 'd:${d.x['id']}',
  ].join(',');
}

/// Reads support, chat requests and device requests of every shop through
/// [links] (kept between looks). A server that cannot be read is left out.
Future<SupportPulseData> readSupport(SupabaseClient hub, List<HubShop> shops, Map<String, ShopLink> links) async {
  await SupportReads.load();
  final support = <ServerRows>[];
  final requests = <ShopRow>[], devices = <ShopRow>[];
  await Future.wait([
    for (final s in shops)
      () async {
        final l = links.putIfAbsent(s.id, () => ShopLink(s, hub));
        try {
          if (!await l.ensure()) return;
        } catch (_) {
          return;
        }
        Future<T?> quiet<T>(Future<T> Function() f) async {
          try {
            return await f();
          } catch (_) {
            return null;
          }
        }

        final (rows, live, asks) = await (quiet(l.supportInbox), quiet(l.supportSessions), HubPrefs.can('devices.decide') ? quiet(l.deviceRequests) : Future.value(null)).wait;
        if (rows != null) support.add(ServerRows(s, SupportReads.apply(s.id, rows)));
        for (final x in live ?? const <Map<String, dynamic>>[]) {
          if (x['status'] == 'pending') requests.add((shop: s, x: x));
        }
        for (final x in asks ?? const <Map<String, dynamic>>[]) {
          devices.add((shop: s, x: x));
        }
      }(),
  ]);
  int byShop(ServerRows a, ServerRows b) => shops.indexOf(a.shop).compareTo(shops.indexOf(b.shop));
  support.sort(byShop);
  requests.sort((a, b) => '${a.x['requested_at']}'.compareTo('${b.x['requested_at']}'));
  devices.sort((a, b) => '${b.x['created_at']}'.compareTo('${a.x['created_at']}'));
  return SupportPulseData(support: support, requests: requests, devices: devices);
}

/// The beat itself. [read] is [readSupport] unless a test puts its own.
class SupportPulse {
  SupportPulse({required this.read, required this.onData, this.every = const Duration(seconds: 45), this.giveUp = const Duration(seconds: 25)});
  final Future<SupportPulseData> Function() read;
  final void Function(SupportPulseData) onData;
  final Duration every, giveUp;

  Timer? _timer;
  AppLifecycleListener? _life;
  bool _busy = false, _stopped = false, _away = false;

  /// Looks taken (tests).
  int looks = 0;

  void start() {
    _life = AppLifecycleListener(
      onResume: () {
        _away = false;
        _arm();
        unawaited(beat());
      },
      onHide: _rest,
      onPause: _rest,
    );
    _arm();
  }

  void _arm() {
    _timer?.cancel();
    if (!_stopped) _timer = Timer.periodic(every, (_) => unawaited(beat()));
  }

  void _rest() {
    _away = true;
    _timer?.cancel();
  }

  /// One look now (also after a screen that changes support closes).
  Future<void> beat() async {
    if (_busy || _stopped || _away) return;
    _busy = true;
    looks++;
    try {
      final d = await read().timeout(giveUp);
      if (!_stopped) onData(d);
    } catch (_) {
      // The next beat tries again.
    } finally {
      _busy = false;
    }
  }

  void stop() {
    _stopped = true;
    _timer?.cancel();
    _life?.dispose();
  }
}
