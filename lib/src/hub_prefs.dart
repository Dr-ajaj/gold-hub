import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shop_themes.dart';

/// App-wide switches (tools «وضع قراءة بس»، «قفل تلقائي»، «وضع ليلي»،
/// «موظفي الدعم»). Device settings live in SharedPreferences; read-only mode
/// and the role come from the hub server (hub_whoami, migration v004).
class HubPrefs {
  static bool dark = true;
  static bool autoLock = true;
  static int lockMinutes = 5;

  /// «ثيم المحل»: '' = the hub's own colours, else a shop id from
  /// [shopThemes] (the hub takes that shop's look).
  static String themeShop = '';
  static ShopTheme? get shopTheme {
    for (final t in shopThemes) {
      if (t.id == themeShop) return t;
    }
    return null;
  }

  /// True when the hub refuses writes (read-only mode on, or a support login).
  static bool readOnly = false;
  static bool admin = true;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    dark = p.getBool('dark') ?? true;
    autoLock = p.getBool('auto_lock') ?? true;
    themeShop = p.getString('theme_shop') ?? '';
  }

  static Future<void> setThemeShop(String id) async {
    themeShop = id;
    await (await SharedPreferences.getInstance()).setString('theme_shop', id);
  }

  static Future<void> setDark(bool v) async {
    dark = v;
    await (await SharedPreferences.getInstance()).setBool('dark', v);
  }

  static Future<void> setAutoLock(bool v) async {
    autoLock = v;
    await (await SharedPreferences.getInstance()).setBool('auto_lock', v);
  }

  /// Reads role + read-only mode from the hub (old servers: admin, writable).
  static Future<void> refresh(SupabaseClient? hub) async {
    if (hub == null) return;
    try {
      final r = (await hub.rpc('hub_whoami') as Map).cast<String, dynamic>();
      admin = r['admin'] != false;
      readOnly = r['read_only'] == true;
    } catch (_) {}
  }

  /// Admin only: switches read-only mode for the whole hub.
  static Future<void> setReadOnly(SupabaseClient hub, bool v) async {
    await hub.from('hub_settings').upsert({
      'key': 'read_only',
      'value': v,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    try {
      await hub.from('audit_log').insert({
        'action': 'set_read_only',
        'detail': {'on': v},
      });
    } catch (_) {}
    readOnly = v || !admin;
  }
}

/// Thrown before any write to a shop server while the hub is read-only.
class ReadOnlyError implements Exception {
  @override
  String toString() => 'وضع قراءة بس شغّال: ما في تعديل';
}
