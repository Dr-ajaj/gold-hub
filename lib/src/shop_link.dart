import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A shop registered in the hub (table `shops`).
class HubShop {
  HubShop(this.id, this.name, this.country, this.url, this.key);
  final String id, name, country, url, key;
  factory HubShop.fromRow(Map<String, dynamic> r) => HubShop(
    r['id'] as String,
    r['name'] as String,
    r['country'] as String,
    (r['server_url'] ?? '') as String,
    (r['server_public_key'] ?? '') as String,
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
  bool get connected => db.auth.currentSession != null;

  /// Restores the saved session of this shop, if any.
  Future<bool> restore() async {
    final raw = (await SharedPreferences.getInstance()).getString(_prefKey);
    if (raw == null) return false;
    try {
      await db.auth.recoverSession(raw);
      await _save();
      return true;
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
      await _log('connect');
      return null;
    } on AuthException catch (e) {
      return e.message.toLowerCase().contains('invalid login')
          ? 'كلمة السر غلط'
          : 'ما زبط الاتصال: ${e.message}';
    } catch (_) {
      return 'ما في اتصال بسيرفر المحل';
    }
  }

  Future<void> disconnect() async {
    try {
      await db.auth.signOut();
    } catch (_) {}
    await _save();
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
    final all = _list(await db.rpc('admin_shops'));
    for (final s in all) {
      if (s['shop_id'] == shop.id) return s;
    }
    return all.isEmpty ? null : all.first;
  }

  Future<List<Map<String, dynamic>>> members(String shopId) async =>
      _list(await db.rpc('admin_members', params: {'p_shop': shopId}));
  Future<List<Map<String, dynamic>>> presence() async =>
      _list(await db.rpc('admin_presence'));
  Future<List<Map<String, dynamic>>> pendingUsers() async =>
      _list(await db.rpc('admin_pending_users'));

  /// Server price fetch health (shops on 1.3.11+; empty when missing).
  Future<List<Map<String, dynamic>>> priceHealth() async {
    try {
      return _list(await db.rpc('admin_price_health'));
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> authEvents() async => _list(
    await db
        .from('auth_events')
        .select()
        .order('at', ascending: false)
        .limit(100),
  );

  // ---------- write ----------
  Future<void> setLicense(
    String shopId, {
    required String type,
    String? until,
    required bool active,
    required String note,
  }) async {
    await db.rpc(
      'admin_set_license',
      params: {
        'p_shop': shopId,
        'p_type': type,
        'p_until': until,
        'p_active': active,
        'p_note': note,
      },
    );
    await _log('set_license', {
      'type': type,
      'until': until,
      'active': active,
      'note': note,
    });
  }

  Future<void> setPaused(String shopId, bool paused) async {
    await db.rpc(
      'admin_set_pause',
      params: {'p_shop': shopId, 'p_paused': paused},
    );
    await _log('set_pause', {'paused': paused});
  }

  Future<void> setOwnerMessage(String shopId, String message) async {
    await db.rpc(
      'admin_set_owner_message',
      params: {'p_shop': shopId, 'p_message': message.trim()},
    );
    await _log('set_owner_message', {'message': message.trim()});
  }

  Future<void> setLockGrace(String shopId, DateTime? until) async {
    await db.rpc(
      'admin_set_lock_grace',
      params: {'p_shop': shopId, 'p_until': until?.toUtc().toIso8601String()},
    );
    await _log('set_lock_grace', {'until': until?.toIso8601String()});
  }

  Future<void> setTheme(String shopId, String? theme) async {
    await db.rpc(
      'admin_set_theme',
      params: {'p_shop': shopId, 'p_theme': theme},
    );
    await _log('set_theme', {'theme': theme});
  }

  Future<void> setBlocked(
    String memberId,
    String email,
    bool blocked,
    String reason,
  ) async {
    await db.rpc(
      'admin_set_block',
      params: {'p_member': memberId, 'p_blocked': blocked, 'p_reason': reason},
    );
    await _log('set_block', {
      'email': email,
      'blocked': blocked,
      'reason': reason,
    });
  }
}

/// Arabic message for a failed call to a shop server.
String shopError(Object e) {
  if (e is PostgrestException) {
    if (e.code == '42501') return 'السيرفر رفض: هالحساب مو مطوّر بهالمحل';
    return 'خطأ من السيرفر: ${e.message}';
  }
  return 'ما في اتصال بسيرفر المحل';
}
