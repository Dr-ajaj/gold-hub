import 'dart:typed_data';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'hub_prefs.dart';
import 'mfa.dart';
import 'shop/restore.dart';

/// A shop registered in the hub (table `shops`).
class HubShop {
  HubShop(
    this.id,
    this.name,
    this.country,
    this.url,
    this.key, {
    this.city = '',
    this.pilot = false,
    this.maintenance = false,
    this.createdAt,
  });
  final String id, name, country, url, key, city;

  /// The day it was added to the hub (`shops.created_at`).
  final DateTime? createdAt;

  /// «تجربة ميزة على محل»: pilot shops get changes first.
  final bool pilot;

  /// «وضع الصيانة» is on for this shop.
  final bool maintenance;
  factory HubShop.fromRow(Map<String, dynamic> r) => HubShop(
    r['id'] as String,
    r['name'] as String,
    r['country'] as String,
    (r['server_url'] ?? '') as String,
    (r['server_public_key'] ?? '') as String,
    city: (r['city'] ?? '') as String,
    pilot: r['pilot'] == true,
    maintenance: r['maintenance'] == true,
    createdAt: DateTime.tryParse('${r['created_at'] ?? ''}'),
  );
}

/// Talks to one shop's own server as the developer, through the shop's
/// existing `admin_*` functions (nothing changes inside the shop app).
/// Every change is also written to the hub's `audit_log`.
class ShopLink {
  ShopLink(this.shop, this.hub)
    : db = SupabaseClient(
        shop.url,
        shop.key,
        authOptions: const AuthClientOptions(autoRefreshToken: true),
      );
  final HubShop shop;
  final SupabaseClient hub;
  final SupabaseClient db;

  String get _prefKey => 'shop_session_${shop.id}';

  /// Second sign-in code on this shop's server.
  late final mfa = Mfa(db.auth);
  bool get connected => HubPrefs.admin
      ? db.auth.currentSession != null && !mfa.needsCode
      : _tickets[shop.id] != null;

  // ---------- employees (hub v023, shop v186) ----------
  /// Signed by the hub for ten minutes; the shop's server checks it. An
  /// employee has no account there.
  static final _tickets = <String, ({String ticket, String sig, DateTime until})>{};
  static void forgetTickets() => _tickets.clear();

  Future<bool> _ticket({bool fresh = false}) async {
    final t = _tickets[shop.id];
    if (!fresh && t != null && t.until.isAfter(DateTime.now())) return true;
    _tickets.remove(shop.id);
    final r = (await hub.rpc('shop_ticket', params: {'p_shop': shop.id}) as Map).cast<String, dynamic>();
    _tickets[shop.id] = (
      ticket: r['ticket'] as String,
      sig: r['sig'] as String,
      until: DateTime.now().add(Duration(seconds: (r['seconds'] as num).toInt() - 60)),
    );
    return true;
  }

  /// One function of the shop's server. For an employee it goes through
  /// `staff_call`, which runs it only if their ticket has its button.
  Future<dynamic> _rpc(String fn, {Map<String, dynamic>? params}) async {
    if (HubPrefs.admin) return await db.rpc(fn, params: params);
    for (var again = false; ; again = true) {
      await _ticket(fresh: again);
      final t = _tickets[shop.id]!;
      try {
        return await db.rpc(
          'staff_call',
          params: {'p_ticket': t.ticket, 'p_sig': t.sig, 'p_do': fn, 'p_args': params ?? const {}},
        );
      } on PostgrestException catch (e) {
        if (again || e.details != 'expired') rethrow;
      }
    }
  }

  /// Makes a new secret for the tickets and gives it to both servers. Only
  /// the admin's hub, signed in to the shop, can.
  Future<void> linkStaff() async {
    _guard();
    final r = Random.secure();
    final secret = [for (var i = 0; i < 32; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
    await db.rpc('admin_staff_key', params: {'p_secret': secret});
    await hub.rpc('staff_key_set', params: {'p_shop': shop.id, 'p_secret': secret});
    await _log('staff_link');
  }

  /// Signed in already (a link kept by a refresh), else [restore].
  Future<bool> ensure() async => connected || await restore();

  /// Ends this link's own client (its token refresh timer goes with it).
  Future<void> dispose() async {
    try {
      await db.dispose();
    } catch (_) {}
  }

  /// Restores the saved session of this shop, if any.
  Future<bool> restore() async {
    if (!HubPrefs.admin) {
      try {
        return await _ticket();
      } catch (_) {
        return false;
      }
    }
    final raw = (await SharedPreferences.getInstance()).getString(_prefKey);
    if (raw == null) return false;
    try {
      await db.auth.recoverSession(raw);
      await _save();
      return !mfa.needsCode;
    } catch (_) {
      return false;
    }
  }

  Future<void> _save() async {
    final s = db.auth.currentSession;
    final p = await SharedPreferences.getInstance();
    if (s == null) {
      await p.remove(_prefKey);
    } else {
      await p.setString(_prefKey, jsonEncode(s.toJson()));
    }
  }

  Future<String?> connect(String email, String password) async {
    try {
      await db.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      await _save();
      if (!mfa.needsCode) await _log('connect');
      return null;
    } on AuthException catch (e) {
      return e.message.toLowerCase().contains('invalid login')
          ? 'كلمة السر غلط'
          : 'تعذّر الاتصال: ${e.message}';
    } catch (_) {
      return 'لا يوجد اتصال بخادم المحل';
    }
  }

  /// Second step of [connect] while [Mfa.needsCode].
  Future<String?> enterCode(String code) async {
    final e = await mfa.verify(code);
    if (e == null) {
      await _save();
      await _log('connect');
    }
    return e;
  }

  /// Keeps the session after the codes changed.
  Future<void> saveSession() => _save();

  Future<void> disconnect() async {
    try {
      await db.auth.signOut();
    } catch (_) {}
    await _save();
  }

  /// True while a restore or an undo applies its changes: the setters then
  /// neither snapshot nor log one by one (the whole step is one entry).
  bool quiet = false;

  /// Runs a change of [section] and logs it with what it was before and
  /// after, so «↶ تراجع» can take it back (REFERENCE §35).
  Future<void> _tracked(
    String section,
    Future<void> Function() op,
    String action, [
    Map<String, dynamic> detail = const {},
  ]) async {
    _guard();
    if (quiet) return op();
    if (!HubPrefs.admin) {
      await op();
      return _log(action, detail);
    }
    Map<String, dynamic>? before, after;
    try {
      before = await shopSnapshot(this, sections: {section});
    } catch (_) {}
    await op();
    if (before != null) {
      try {
        after = await shopSnapshot(this, sections: {section});
      } catch (_) {}
    }
    if (before == null || after == null) return _log(action, detail);
    await logChange(
      action,
      detail,
      UndoEntry(
        label: actionLabel(action),
        sections: [section],
        before: pickSections(before, [section]),
        after: pickSections(after, [section]),
      ),
    );
  }

  /// Logs [action] with [e] (before / after) and, when [push], puts it on
  /// this shop's «↶ تراجع» list.
  Future<void> logChange(
    String action,
    Map<String, dynamic> detail,
    UndoEntry e, {
    bool push = true,
  }) async {
    if (push) UndoStack.of(shop.id).push(e);
    await _log(action, {...detail, 'undo': e.toJson()});
  }

  Future<void> _log(
    String action, [
    Map<String, dynamic> detail = const {},
  ]) async {
    try {
      await hub.from('audit_log').insert({
        'action': action,
        'shop_id': shop.id,
        'detail': detail,
      });
    } catch (_) {}
  }

  List<Map<String, dynamic>> _list(Object? r) => [
    for (final x in (r as List? ?? const [])) (x as Map).cast(),
  ];

  // ---------- read ----------
  Future<Map<String, dynamic>?> license() async {
    final all = _list(await _rpc('admin_shops'));
    for (final s in all) {
      if (s['shop_id'] == shop.id) return _mirror(s);
    }
    return all.isEmpty ? null : _mirror(all.first);
  }

  static final _mirrored = <String, String?>{};

  /// Copies the license end to the hub (`shops.license_until`, v012) for its
  /// daily reminders: the hub server never signs in to a shop.
  Map<String, dynamic> _mirror(Map<String, dynamic> lic) {
    final live = lic['type'] == 'until' && lic['active'] != false;
    final until = live ? '${lic['until'] ?? ''}'.split('T').first : '';
    final v = until.isEmpty ? null : until;
    if (!HubPrefs.admin || _mirrored.containsKey(shop.id) && _mirrored[shop.id] == v) return lic;
    hub
        .from('shops')
        .update({'license_until': v})
        .eq('id', shop.id)
        .then((_) => _mirrored[shop.id] = v, onError: (_) => null);
    return lic;
  }

  /// SQL version of this shop's server; 0 = older than v168, null = unknown.
  Future<int?> serverVersion() async {
    try {
      return (await _rpc('server_version') as num).toInt();
    } on PostgrestException catch (e) {
      return e.code == 'PGRST202' ? 0 : null;
    } catch (_) {
      return null;
    }
  }

  /// «شبكة النداء»: the rows of the shop server's `mesh_status()` (developer
  /// only). Null when not signed in to the shop, or the server has none.
  Future<List<dynamic>?> meshStatus() async {
    if (!HubPrefs.admin) return null;
    if (db.auth.currentSession == null && !await restore()) {
      return null;
    }
    try {
      final r = await db.rpc('mesh_status');
      return r is List ? r : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> members(String shopId) async =>
      _list(await _rpc('admin_members', params: {'p_shop': shopId}));
  Future<List<Map<String, dynamic>>> presence() async =>
      _list(await _rpc('admin_presence'));
  Future<List<Map<String, dynamic>>> pendingUsers() async =>
      _list(await _rpc('admin_pending_users'));

  /// Server price fetch health (shops on 1.3.11+; empty when missing).
  Future<List<Map<String, dynamic>>> priceHealth() async {
    try {
      return _list(await _rpc('admin_price_health'));
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> authEvents() async => _list(
    HubPrefs.admin
        ? await db
              .from('auth_events')
              .select()
              .order('at', ascending: false)
              .limit(100)
        : await _rpc('admin_auth_events'),
  );

  /// Database size against the free plan (shops on 1.3.12+; null when missing).
  Future<Map<String, dynamic>?> storage(String shopUuid) async {
    try {
      return ((await _rpc(
        'storage_status',
        params: {'p_shop': shopUuid},
      )) as Map).cast();
    } catch (_) {
      return null;
    }
  }

  /// Clears the chosen records (v177). Returns the number of rows removed.
  Future<int> cleanRecords(String shopUuid, int keepDays, List<String> what) async {
    _guard();
    final r = await _rpc(
      'storage_clean',
      params: {'p_shop': shopUuid, 'p_keep_days': keepDays, 'p_what': what},
    );
    await _log('records_clean', {'keep_days': keepDays, 'what': what});
    return ((r as Map)['total'] as num).toInt();
  }

  /// «تصفير كامل لبيانات المحل»: the shop server's `storage_reset` with its
  /// confirm word, as the shop app sends it. Sales, purchases, customers,
  /// dues, expenses, stock and the shop's own log go; the shop, its staff
  /// and settings stay. On shop server v202 it is the developer's alone.
  /// Returns the number of rows removed.
  Future<int> resetShopData(String shopUuid) async {
    _guard();
    final r = await _rpc(
      'storage_reset',
      params: {'p_shop': shopUuid, 'p_confirm': shopResetWord},
    );
    final n = ((r as Map?)?['total'] as num?)?.toInt() ?? 0;
    await _log('shop_reset', {'rows': n});
    return n;
  }

  /// The shop's whole data as JSON, in the shape a restore takes (v177).
  Future<String> export(String shopUuid) async {
    final r = await _rpc('shop_export', params: {'p_shop': shopUuid});
    await _log('shop_export');
    return jsonEncode(r);
  }

  /// The shop's own activity log (sales, edits ...), newest first.
  Future<List<Map<String, dynamic>>> activity(
    String shopUuid, {
    int limit = 500,
  }) async {
    try {
      return _list(
        await _rpc(
          'admin_activity',
          params: {'p_shop': shopUuid, 'p_limit': limit},
        ),
      );
    } catch (_) {
      return const [];
    }
  }

  /// Deletes one row of the shop's activity log (developer only, v159).
  Future<void> deleteActivity(String shopUuid, String id) async {
    _guard();
    await _rpc(
      'admin_activity_delete',
      params: {'p_shop': shopUuid, 'p_id': id},
    );
    await _log('activity_delete');
  }

  /// Deletes the log rows written before [before].
  Future<void> clearActivity(String shopUuid, DateTime before) async {
    _guard();
    await _rpc(
      'admin_activity_clear',
      params: {
        'p_shop': shopUuid,
        'p_before': before.toUtc().toIso8601String(),
      },
    );
    await _log('activity_clear', {'before': before.toIso8601String()});
  }

  void _guard() {
    if (HubPrefs.readOnly) throw ReadOnlyError();
  }

  // ---------- write ----------
  Future<void> setLicense(
    String shopId, {
    required String type,
    String? until,
    required bool active,
    required String note,
  }) async {
    await _tracked(
      'license',
      () async {
        await _rpc(
          'admin_set_license',
          params: {
            'p_shop': shopId,
            'p_type': type,
            'p_until': until,
            'p_active': active,
            'p_note': note,
          },
        );
      },
      'set_license',
      {'type': type, 'until': until, 'active': active, 'note': note},
    );
  }

  Future<void> setPaused(String shopId, bool paused) async {
    await _tracked(
      'license',
      () async {
        await _rpc(
          'admin_set_pause',
          params: {'p_shop': shopId, 'p_paused': paused},
        );
      },
      'set_pause',
      {'paused': paused},
    );
  }

  /// [minutes] null = until it is cleared. A shop server without the time
  /// limit (before v204) throws [MessageTimeUnsupported] and keeps what it
  /// has: the time is never dropped quietly.
  Future<void> setOwnerMessage(
    String shopId,
    String message, {
    int? minutes,
  }) async {
    await _tracked(
      'license',
      () async {
        try {
          await _rpc(
            'admin_set_owner_message',
            params: {
              'p_shop': shopId,
              'p_message': message.trim(),
              'p_minutes': ?minutes,
            },
          );
        } on PostgrestException catch (e) {
          // `staff_call` says «bad request» to a parameter it does not know.
          final old = isMissingRpc(e) ||
              (!HubPrefs.admin && e.code == '22023' && e.message == 'bad request');
          if (minutes != null && old) throw MessageTimeUnsupported();
          rethrow;
        }
      },
      'set_owner_message',
      {'message': message.trim(), 'minutes': ?minutes},
    );
  }

  // ---------- karats and daily cleaning (shop v204) ----------
  /// {mode: auto|manual, enabled, plan_count, all}; null = an older server.
  Future<Map<String, dynamic>?> karats(String shopId) async {
    try {
      return ((await _rpc('admin_karats', params: {'p_shop': shopId})) as Map)
          .cast();
    } catch (e) {
      if (isMissingRpc(e)) return null;
      rethrow;
    }
  }

  /// [karats] null = by the package.
  Future<Map<String, dynamic>> setKarats(
    String shopId,
    List<int>? karats,
  ) async {
    _guard();
    final r = await _rpc(
      'admin_set_karats',
      params: {'p_shop': shopId, 'p_karats': karats},
    );
    await _log('set_karats', {'karats': karats ?? 'auto'});
    return (r as Map).cast();
  }

  /// {on, keep_days, what, last_run, last_rows}; null = an older server.
  Future<Map<String, dynamic>?> autoClean(String shopId) async {
    try {
      return ((await _rpc('admin_auto_clean', params: {'p_shop': shopId}))
              as Map)
          .cast();
    } catch (e) {
      if (isMissingRpc(e)) return null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> setAutoClean(
    String shopId, {
    required bool on,
    required int keepDays,
    required List<String> what,
  }) async {
    _guard();
    final r = await _rpc(
      'admin_set_auto_clean',
      params: {
        'p_shop': shopId,
        'p_on': on,
        'p_keep_days': keepDays,
        'p_what': what,
      },
    );
    await _log('set_auto_clean', {
      'on': on,
      'keep_days': keepDays,
      'what': what,
    });
    return (r as Map).cast();
  }

  Future<void> setLockGrace(String shopId, DateTime? until) async {
    await _tracked(
      'license',
      () async {
        await _rpc(
          'admin_set_lock_grace',
          params: {
            'p_shop': shopId,
            'p_until': until?.toUtc().toIso8601String(),
          },
        );
      },
      'set_lock_grace',
      {'until': until?.toIso8601String()},
    );
  }

  Future<void> setTheme(String shopId, String? theme) async {
    await _tracked(
      'license',
      () async {
        await _rpc(
          'admin_set_theme',
          params: {'p_shop': shopId, 'p_theme': theme},
        );
      },
      'set_theme',
      {'theme': theme},
    );
  }

  Future<void> setBlocked(
    String memberId,
    String email,
    bool blocked,
    String reason,
  ) async {
    await _tracked(
      'members',
      () async {
        await _rpc(
          'admin_set_block',
          params: {
            'p_member': memberId,
            'p_blocked': blocked,
            'p_reason': reason,
          },
        );
      },
      'set_block',
      {'email': email, 'blocked': blocked, 'reason': reason},
    );
  }
}

extension SupportDevices on ShopLink {
  // «رسائل الدعم» + «حظر الأجهزة» (shop migration v142, 2026-12-10).
  /// The last messages of every conversation: the owner's and (v182) each
  /// employee's own (`member_id`).
  Future<List<Map<String, dynamic>>> supportInbox() async {
    try {
      return _list(await _rpc('admin_support_all'));
    } catch (e) {
      if (!isMissingRpc(e)) rethrow;
      return _list(await _rpc('admin_support_inbox'));
    }
  }

  /// Everyone support may write to, per shop; null = a server before v182,
  /// where only the owner's conversation exists.
  Future<List<Map<String, dynamic>>?> supportPeople() async {
    try {
      return _list(await _rpc('admin_support_people'));
    } catch (e) {
      if (isMissingRpc(e)) return null;
      rethrow;
    }
  }

  // Pictures and voice (shop migration v178).
  Future<String> supportMedia(String messageId) async =>
      await _rpc('support_media', params: {'p_id': messageId}) as String;

  /// One message to the owner ([member] null) or to an employee. [full] = the
  /// server has v182; before that a reply and the shape of a sound are left out.
  Future<void> supportWrite(
    String shopUuid,
    String? member, {
    required bool full,
    String body = '',
    String? kind,
    Uint8List? bytes,
    int seconds = 0,
    String wave = '',
    String? reply,
  }) async {
    _guard();
    final media = {
      if (kind != null) ...{'p_kind': kind, 'p_data': base64Encode(bytes!), 'p_seconds': seconds},
    };
    if (full) {
      await _rpc(
        'admin_support_write',
        params: {'p_shop': shopUuid, 'p_member': member, 'p_body': body, ...media, 'p_wave': wave, 'p_reply': reply},
      );
    } else {
      await _rpc(
        kind == null ? 'admin_support_reply' : 'admin_support_send_media',
        params: {'p_shop': shopUuid, 'p_body': body, ...media},
      );
    }
    await _log('support_reply', kind == null ? {'chars': body.length} : {'media': kind});
  }

  Future<void> supportRead(String shopUuid, String? member) async =>
      _rpc('admin_support_read', params: {'p_shop': shopUuid, 'p_member': member});

  Future<void> supportClose(String shopUuid, String? member) async {
    _guard();
    if (member == null) {
      await _rpc('admin_support_close', params: {'p_shop': shopUuid});
    } else {
      await _rpc('admin_support_close_one', params: {'p_shop': shopUuid, 'p_member': member});
    }
    await _log('support_close', const {});
  }

  // ---------- support as a session (shop v201) ----------
  /// Requests waiting and chats open, every conversation of this server;
  /// null = a server before v201 (the open thread, no sessions).
  Future<List<Map<String, dynamic>>?> supportSessions() async {
    try {
      return _list(await _rpc('admin_support_chat_sessions'));
    } catch (e) {
      if (isMissingRpc(e)) return null;
      rethrow;
    }
  }

  /// «قبول»: the chat opens on the shop's side by itself.
  Future<Map<String, dynamic>> supportAccept(String id) async {
    _guard();
    final r = (await _rpc('admin_support_chat_accept', params: {'p_id': id}) as Map).cast<String, dynamic>();
    await _log('support_accept', const {});
    return r;
  }

  /// The developer starts a session himself (a waiting request is accepted).
  Future<Map<String, dynamic>> supportOpen(String shopUuid, String? member) async {
    _guard();
    final r = (await _rpc('admin_support_chat_open', params: {'p_shop': shopUuid, 'p_member': member}) as Map).cast<String, dynamic>();
    await _log('support_open', const {});
    return r;
  }

  /// «إنهاء المحادثة»: the conversation is deleted on the shop's server; the
  /// answer has how long it lasted (`seconds`).
  Future<Map<String, dynamic>> supportEnd(String id) async {
    _guard();
    final r = (await _rpc('admin_support_chat_end', params: {'p_id': id}) as Map).cast<String, dynamic>();
    await _log('support_end', {if (r['seconds'] != null) 'seconds': r['seconds']});
    return r;
  }

  /// The shop has its own translation account and its switch is open (v182).
  Future<bool> translateOpen(String shopUuid) async {
    // The shop's own function asks for an account there.
    if (!HubPrefs.admin) return false;
    try {
      return await _rpc('translate_open', params: {'p_shop': shopUuid}) == true;
    } catch (_) {
      return false;
    }
  }

  /// Through that shop's own `translate` function.
  Future<List<String>> translate(String shopUuid, List<String> texts, String to) async {
    final r = await db.functions.invoke('translate', body: {'shop': shopUuid, 'to': to, 'texts': texts});
    return [for (final x in (r.data as Map)['texts'] as List) '$x'];
  }

  /// Push tokens of a shop's devices (v143 admin_push_tokens); [] on old servers.
  Future<List<String>> pushTokens(String shopId) async {
    try {
      final r = await _rpc('admin_push_tokens', params: {'p_shop': shopId});
      return [for (final t in (r as List? ?? const [])) '$t'];
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> devices() async =>
      _list(await _rpc('admin_devices'));

  Future<void> setDeviceBlock(
    String deviceId,
    String label,
    bool blocked,
    String reason,
  ) async {
    _guard();
    await _rpc(
      'admin_set_device_block',
      params: {'p_device': deviceId, 'p_blocked': blocked, 'p_reason': reason},
    );
    await _log('device_block', {
      'device': label,
      'blocked': blocked,
      'reason': reason,
    });
  }
}

/// «حماية الأجهزة» (shop migration v157, 2026-12-24).
extension ShopProtection on ShopLink {
  /// The switch, the limits and the devices of a shop; null = older server.
  Future<Map<String, dynamic>?> shopDevices(String shopId) async {
    try {
      return ((await _rpc(
        'admin_shop_devices',
        params: {'p_shop': shopId},
      )) as Map).cast();
    } catch (e) {
      if (isMissingRpc(e)) return null;
      rethrow;
    }
  }

  Future<void> setDeviceRules(
    String shopId, {
    required bool enabled,
    int? shop,
    int? owner,
    int? staff,
  }) async {
    _guard();
    await _rpc(
      'admin_set_device_rules',
      params: {
        'p_shop': shopId,
        'p_enabled': enabled,
        'p_owner_limit': owner,
        'p_staff_limit': staff,
        'p_shop_limit': shop,
      },
    );
    await _log('device_rules', {
      'enabled': enabled,
      'shop': shop,
      'owner': owner,
      'staff': staff,
    });
  }

  Future<void> decideDevice(String id, String label, bool approve) async {
    _guard();
    await _rpc(
      'admin_decide_device',
      params: {'p_id': id, 'p_approve': approve},
    );
    await _log('device_block', {'device': label, 'blocked': !approve});
  }

  /// «طلبات الأجهزة» (shop server v202 `admin_device_requests`): the newest
  /// «اطلب الموافقة من الدعم» per device still waiting; null = an older server.
  /// «موافقة» / «رفض» are [decideDevice] with the row's `approval_id`.
  Future<List<Map<String, dynamic>>?> deviceRequests() async {
    try {
      return _list(await _rpc('admin_device_requests'));
    } catch (e) {
      if (isMissingRpc(e)) return null;
      rethrow;
    }
  }

  /// «حذف» in «الأجهزة» (shop server v202 `admin_delete_device`, the
  /// developer's alone): [deviceId] for a row of the plain list (the device
  /// record and its approvals go), or [approvalId] for a row under the
  /// protection (that approval goes, the record with its last one). If the
  /// device signs in again it comes back as a new one. Refusals come back as
  /// [ShopRefusal] in Arabic (see [deleteDeviceError]).
  Future<Map<String, dynamic>> deleteDevice(
    String label, {
    String? deviceId,
    String? approvalId,
  }) async {
    _guard();
    final Object? r;
    try {
      r = await _rpc(
        'admin_delete_device',
        params: {'p_device': deviceId, 'p_approval': approvalId},
      );
    } catch (e) {
      throw deleteDeviceError(e);
    }
    final m = ((r as Map?) ?? const {}).cast<String, dynamic>();
    await _log('device_delete', {
      'device': label,
      'was_blocked': m['was_blocked'] == true,
    });
    return m;
  }
}

/// What [ShopProtection.deleteDevice] throws for a failed call: the v202
/// refusals in Arabic as [ShopRefusal]; anything else unchanged (for
/// [shopError]).
Object deleteDeviceError(Object e) {
  if (e is! PostgrestException) return e;
  if (isMissingRpc(e) && e.message.contains('admin_delete_device')) {
    return const ShopRefusal('يحتاج تحديث خادم المحل v202 أولاً');
  }
  if (e.hint == 'own_device') {
    return const ShopRefusal('هذا جهازك أنت في هذه الجلسة، لا يُحذف من هنا');
  }
  if (e.code == 'P0002') {
    return const ShopRefusal('لم أجد هذا الجهاز على الخادم، ربما حُذف من قبل');
  }
  return e;
}

extension ShopLinkFeatures on ShopLink {
  // ---------- forced update (per shop server) ----------
  /// The shop server's lowest allowed build ({min_build}).
  Future<Map<String, dynamic>?> appConfig() async {
    try {
      return ((await _rpc('admin_app_config')) as Map).cast();
    } catch (_) {
      return null;
    }
  }

  /// «ثيم شاشة الأسعار» now on the shop's TV screen (v154: screen_prices
  /// returns `screen_theme`); null = not chosen yet (the default theme).
  Future<String?> screenTheme() async {
    final r = await _rpc('screen_prices');
    final s = (r is Map ? r['settings'] : null);
    final t = s is Map ? s['screen_theme'] : null;
    return t is String ? t : null;
  }

  /// Picks the TV screen theme (v154 admin_screen_theme); the screen follows
  /// within a minute.
  Future<void> setScreenTheme(String theme) async {
    _guard();
    await _rpc('admin_screen_theme', params: {'p_theme': theme});
    await _log('set_screen_theme', {'theme': theme});
  }

  // ---------- web: the build to skip (v184) ----------
  /// The published web build this shop is told to skip (0 = none); null when
  /// its server is older than v184.
  Future<int?> webSkip() async {
    try {
      return (((await _rpc('web_channel')) as Map)['skip'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return null;
    }
  }

  /// Sends the shop's web app back to the build before [build]; 0 undoes it.
  Future<void> setWebSkip(int build) async {
    _guard();
    await _rpc('admin_set_web_skip', params: {'p_build': build});
    await _log('set_web_skip', {'build': build});
  }

  /// Big update for this shop: builds below [build] lock until they update.
  Future<void> setMinBuild(int build) async {
    await _tracked(
      'app',
      () async {
        await _rpc('admin_set_min_build', params: {'p_build': build});
      },
      'set_min_build',
      {'build': build},
    );
  }

  // ---------- tool switches (v145) ----------
  /// Every tool with its state for [shopId]:
  /// {plan, full, features:[{key,title_ar,released,full_plan,state,open,note}]}.
  Future<Map<String, dynamic>?> features(String shopId) async {
    final r = await _rpc('admin_features', params: {'p_shop': shopId});
    return r == null ? null : (r as Map).cast();
  }

  /// [state] is 'auto' (by plan), 'on' or 'off'.
  /// Puts the shop's name on its own server, where its app reads it (shop
  /// migration v180). False when that server is older and has no place for it.
  Future<bool> setShopName(String shopId, String name) async {
    _guard();
    try {
      await _rpc(
        'admin_set_shop_name',
        params: {'p_shop': shopId, 'p_name': name},
      );
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202' || e.code == '42883') return false;
      rethrow;
    }
    await _log('set_shop_name', {'chars': name.length});
    return true;
  }

  Future<void> setFeature(
    String shopId,
    String key,
    String state, {
    String? note,
  }) async {
    await _tracked(
      'tools',
      () async {
        await _rpc(
          'admin_set_feature',
          params: {
            'p_shop': shopId,
            'p_key': key,
            'p_state': state,
            'p_note': note,
          },
        );
      },
      'set_feature',
      {'key': key, 'state': state},
    );
  }

  /// How much of a tool [shopId] gets (v162): [version] is a ready version
  /// of the hub or null for its own numbers, a null number = no limit.
  Future<void> setFeatureLimits(
    String shopId,
    String key,
    String? version,
    Map<String, int?> limits,
  ) async {
    _guard();
    await _rpc(
      'admin_set_feature_limits',
      params: {
        'p_shop': shopId,
        'p_key': key,
        'p_version': version,
        'p_limits': limits,
      },
    );
    await _log('set_feature_limits', {'key': key, 'limits': limits});
  }

  /// Releases a tool to this server (until then it stays closed for all).
  Future<void> setFeatureReleased(String key, bool released) async {
    _guard();
    await _rpc(
      'admin_set_feature_released',
      params: {'p_key': key, 'p_released': released},
    );
    await _log('set_feature_released', {'key': key, 'released': released});
  }

  /// Most staff accounts for [shopId]; null = no limit (plan default:
  /// basic 1, full no limit). Older servers throw (see [isMissingRpc]).
  Future<int?> staffLimit(String shopId) async {
    final r = await _rpc('admin_staff_limit', params: {'p_shop': shopId});
    return (r as num?)?.toInt();
  }

  /// [limit] null = no limit.
  Future<void> setStaffLimit(String shopId, int? limit) async {
    await _tracked(
      'license',
      () async {
        await _rpc(
          'admin_set_staff_limit',
          params: {'p_shop': shopId, 'p_limit': limit},
        );
      },
      'set_staff_limit',
      {'limit': limit},
    );
  }

  /// 'trial' | 'basic' | 'full' | null (old: monthly/annual/permanent).
  Future<void> setPlan(String shopId, String? plan) async {
    await _tracked(
      'license',
      () async {
        await _rpc(
          'admin_set_plan',
          params: {'p_shop': shopId, 'p_plan': plan},
        );
      },
      'set_plan',
      {'plan': plan},
    );
  }
}

/// The shop's server is older than the message's time limit (shop v204):
/// nothing was sent.
class MessageTimeUnsupported implements Exception {
  @override
  String toString() =>
      'سيرفر هذا المحل لا يدعم مدة الرسالة بعد، ولم يُرسل شيء';
}

/// True when the shop server lacks an RPC (older app server): PostgREST
/// PGRST202 (function not in the schema cache) or Postgres 42883.
bool isMissingRpc(Object e) =>
    e is PostgrestException && (e.code == 'PGRST202' || e.code == '42883');

/// «شو الجديد» (shop migration v147): updates offered in the shop app, a
/// global show switch per update (on that shop server) and a per-shop
/// override. Missing functions throw [PostgrestException] (see
/// [isMissingRpc]).
extension ShopLinkWhatsNew on ShopLink {
  /// Updates for [shopUuid], newest build first: {version, build, title_ar,
  /// video_url, show, audience, updated_at, state ('auto'|'on'|'off'),
  /// shop_updated_at, shop_updated_by, effective}.
  Future<List<Map<String, dynamic>>> whatsNew(String shopUuid) async {
    final r = await _rpc('admin_whats_new', params: {'p_shop': shopUuid});
    return _list((r as Map?)?['items']);
  }

  /// Adds an update or edits its text / audience ('all' | 'admins').
  /// A new update starts off. The video address stays null for now (the
  /// app's default address).
  Future<void> upsertWhatsNew({
    required String version,
    required int build,
    required String titleAr,
    required String audience,
  }) async {
    _guard();
    await _rpc(
      'admin_upsert_whats_new',
      params: {
        'p_version': version,
        'p_build': build,
        'p_title_ar': titleAr,
        'p_video_url': null,
        'p_audience': audience,
      },
    );
    await _log('upsert_whats_new', {'version': version, 'build': build});
  }

  /// The update's global switch on this shop server.
  Future<void> setWhatsNewShow(String version, bool show) async {
    _guard();
    await _rpc(
      'admin_set_whats_new_show',
      params: {'p_version': version, 'p_show': show},
    );
    await _log('set_whats_new_show', {'version': version, 'show': show});
  }

  /// [state]: 'auto' (follow the global switch), 'on' or 'off'.
  Future<List<Map<String, dynamic>>> setShopWhatsNew(
    String shopUuid,
    String version,
    String state,
  ) async {
    _guard();
    final r = await _rpc(
      'admin_set_shop_whats_new',
      params: {'p_shop': shopUuid, 'p_version': version, 'p_state': state},
    );
    await _log('set_shop_whats_new', {'version': version, 'state': state});
    return _list((r as Map?)?['items']);
  }
}

extension ShopLinkHubPush on ShopLink {
  /// Stores the hub push settings in the shop's Vault (shop RPC
  /// admin_connect_hub_push, added to the shop template later). The secret
  /// goes straight to the shop server and is never logged or kept.
  Future<void> connectHubPush({
    required String url,
    required String secret,
    required String shopId,
  }) async {
    _guard();
    await _rpc(
      'admin_connect_hub_push',
      params: {'p_url': url, 'p_secret': secret, 'p_shop': shopId},
    );
    await _log('connect_hub_push');
  }
}

/// Members of one shop (same RPCs and params the shop app's own
/// developer screen uses, admin_backend.dart). Role keys are the shop app's
/// `Role` enum: owner, manager, sales, viewer.
extension ShopLinkMembers on ShopLink {
  /// Sign-ups that never confirmed their e-mail:
  /// [{id, email, created_at, member_shop_id}].
  Future<List<Map<String, dynamic>>> unconfirmedUsers() async =>
      _list(await _rpc('admin_unconfirmed_users'));

  /// Adds ([memberId] null) or updates a member of [shopId].
  Future<void> saveMember({
    required String shopId,
    String? memberId,
    required String email,
    required String role,
    bool active = true,
  }) async {
    await _tracked(
      'members',
      () async {
        await _rpc(
          'admin_save_member',
          params: {
            'p_shop': shopId,
            'p_member': memberId,
            'p_email': email.trim().toLowerCase(),
            'p_role': role,
            'p_active': active,
          },
        );
      },
      memberId == null ? 'add_member' : 'save_member',
      {'email': email.trim().toLowerCase(), 'role': role, 'active': active},
    );
  }

  Future<void> removeMember(String memberId, String email) async {
    await _tracked(
      'members',
      () async {
        await _rpc('admin_remove_member', params: {'p_member': memberId});
      },
      'remove_member',
      {'email': email},
    );
  }

  /// «حذف الحساب» (shop server v202 `admin_delete_member_account`): the
  /// member row goes, and the sign-in account too when no other shop on
  /// that server has it. Refused for the last active owner, the
  /// developer's own and hidden accounts (see [shopError]). An older
  /// server throws a missing-function error (see [isMissingRpc]).
  /// Returns {account_deleted, other_shops}.
  Future<Map<String, dynamic>> deleteMemberAccount(
    String memberId,
    String email,
  ) async {
    _guard();
    final r = await _rpc(
      'admin_delete_member_account',
      params: {'p_member': memberId},
    );
    final m = ((r as Map?) ?? const {}).cast<String, dynamic>();
    await _log('delete_account', {
      'email': email,
      'account_deleted': m['account_deleted'] == true,
    });
    return m;
  }

  /// «أنشئ الحساب بكلمة السر» (shop server v202
  /// `admin_create_member_account`): for a member added by e-mail who never
  /// signed up (no `user_id`), the server makes his sign-in account with
  /// [password], e-mail already confirmed, and links the member, so he signs
  /// in at once. The password goes straight to the server and is never
  /// logged or kept. Refusals come back as [ShopRefusal] in Arabic (see
  /// [createAccountError]).
  Future<void> createMemberAccount(
    String memberId,
    String email,
    String password,
  ) async {
    _guard();
    try {
      await _rpc(
        'admin_create_member_account',
        params: {'p_member': memberId, 'p_password': password},
      );
    } catch (e) {
      throw createAccountError(e);
    }
    await _log('create_account', {'email': email});
  }

  /// New password for the account [userId]. The password goes straight to
  /// the server and is never logged or kept.
  Future<void> setPassword(
    String userId,
    String email,
    String password, {
    bool confirmEmail = false,
  }) async {
    _guard();
    await _rpc(
      'admin_set_password',
      params: {
        'p_user': userId,
        'p_password': password,
        'p_confirm': confirmEmail,
      },
    );
    await _log('set_password', {'email': email, 'confirm': confirmEmail});
  }

  Future<void> approveUser(
    String userId,
    String email,
    String shopId,
    String role,
  ) async {
    _guard();
    await _rpc(
      'admin_approve_user',
      params: {'p_user': userId, 'p_shop': shopId, 'p_role': role},
    );
    await _log('approve_user', {'email': email, 'role': role});
  }

  Future<void> rejectUser(String userId, String email) async {
    _guard();
    await _rpc('admin_reject_user', params: {'p_user': userId});
    await _log('reject_user', {'email': email});
  }

  Future<void> confirmEmail(String email) async {
    _guard();
    await _rpc('admin_confirm_email', params: {'p_email': email});
    await _log('confirm_email', {'email': email});
  }

  /// Last day ([until] `yyyy-MM-dd`, inclusive; null = open) a member may
  /// sign in, with a short note (e.g. «تجربة»). The owner too: the shop
  /// server refuses an owner's end date to anyone but the developer.
  /// Needs shop server v195 (`admin_set_member_access`); an older server
  /// throws a missing-function error (see [isMissingRpc]).
  Future<void> setMemberAccess(
    String memberId,
    String email, {
    String? until,
    String note = '',
  }) async {
    _guard();
    await _rpc(
      'admin_set_member_access',
      params: {'p_member': memberId, 'p_until': until, 'p_note': note},
    );
    await _log('set_member_access', {
      'email': email,
      'until': until,
      'note': note,
    });
  }
}

/// The word the shop server's `storage_reset` wants (shop app storage.dart).
const shopResetWord = 'RESET';

/// The word typed in the hub before «تصفير كامل لبيانات المحل».
const shopResetTyped = 'تصفير';

/// Shortest password admin_set_password accepts (shop app contracts.dart).
const adminMinPasswordLength = 6;

/// A shop server's refusal, already in Arabic (see [shopError]).
class ShopRefusal implements Exception {
  const ShopRefusal(this.message);
  final String message;
  @override
  String toString() => message;
}

/// What [ShopLinkMembers.createMemberAccount] throws for a failed call: the
/// v202 refusals in Arabic as [ShopRefusal]; anything else unchanged (for
/// [shopError]).
Object createAccountError(Object e) {
  if (e is! PostgrestException) return e;
  if (isMissingRpc(e) && e.message.contains('admin_create_member_account')) {
    return const ShopRefusal('يحتاج تحديث خادم المحل v202 أولاً');
  }
  switch (e.hint) {
    case 'linked':
      return const ShopRefusal(
        'له حساب من قبل، فغيّر كلمة السر من «غيّر كلمة السر»',
      );
    case 'account_exists':
      return const ShopRefusal(
        'لهذا البريد حساب على الخادم من قبل. إن لم يؤكد بريده فأكّده، ثم غيّر كلمة السر.',
      );
    case 'own_account':
      return const ShopRefusal('هذا بريدك أنت، لا يُنشأ له حساب من هنا');
    case 'developer_account':
      return const ShopRefusal('هذا بريد خاص بالمطوّر، لا يُنشأ له حساب');
  }
  return e;
}

/// Arabic message for a failed call to a shop server.
String shopError(Object e) {
  if (e is ReadOnlyError || e is MessageTimeUnsupported) return '$e';
  if (e is ShopRefusal) return e.message;
  if (e is PostgrestException) {
    // v202 «حذف الحساب»: the server says why it refused.
    switch (e.hint) {
      case 'last_owner':
        return 'هذا آخر مالك فعّال في المحل. أضف مالكاً آخر أولاً، ثم احذف حسابه.';
      case 'own_account':
        return 'هذا حسابك أنت، لا يُحذف من هنا';
      case 'developer_account':
        return 'هذا حساب خاص بالمطوّر، لا يُحذف';
    }
    if (isMissingRpc(e) && e.message.contains('admin_delete_member_account')) {
      return 'حذف الحساب يحتاج تحديث خادم المحل v202 أولاً';
    }
    if (e.code == '42501') {
      if (!HubPrefs.admin) return 'هذه الخطوة ليست ضمن صلاحياتك في هذا المحل';
      if (e.message.contains('reserved')) return 'هذا البريد خاص بالمطوّر';
      return 'رفض الخادم: هذا الحساب ليس مطوّراً في هذا المحل';
    }
    if (e.code == '23505') return 'هذا البريد مضاف من قبل';
    if (e.code == '22023' && e.message.contains('weak_password')) {
      return 'يجب ألا تقل كلمة السر عن $adminMinPasswordLength أحرف';
    }
    if (e.code == 'P0002') {
      if (e.message.contains('unconfirmed')) return 'بريده مؤكَّد من قبل';
      return 'لم أجده على الخادم، ربما أُزيل';
    }
    if (isMissingRpc(e) && e.message.contains('admin_set_member_access')) {
      return 'مدة الدخول تحتاج تحديث خادم المحل v195 أولاً';
    }
    return 'خطأ من السيرفر: ${e.message}';
  }
  return 'لا يوجد اتصال بخادم المحل';
}
