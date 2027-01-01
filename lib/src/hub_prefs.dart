import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// «الشكل» of this device.
enum AppLook {
  light('فاتح'),
  dusk('غروب'),
  night('ليلي');

  const AppLook(this.labelAr);
  final String labelAr;
}

/// A bare «something changed».
class Ping extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// App-wide switches (tools «وضع القراءة فقط»، «قفل تلقائي»، «وضع ليلي»،
/// «موظفي الدعم»). Device settings live in SharedPreferences; read-only mode
/// and the role come from the hub server (hub_whoami, migration v004).
class HubPrefs {
  /// «الشكل»: فاتح / غروب / ليلي, or following the device's light / dark.
  static AppLook look = AppLook.night;
  static bool followSystem = false;

  /// From «غروب» the button goes on the way it was going: true → «ليلي».
  static bool towardsNight = true;

  /// The look shown now.
  static AppLook get shown {
    if (!followSystem) return look;
    final device = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    return device == Brightness.dark ? AppLook.night : AppLook.light;
  }

  static bool get dark => shown != AppLook.light;
  static set dark(bool v) {
    followSystem = false;
    look = v ? AppLook.night : AppLook.light;
  }

  /// «الثلج»: light snow over the app, on this device. On until switched off;
  /// a device that asks for less motion starts without it.
  static final snow = ValueNotifier<bool>(true);

  /// «الميل» on iPad / iPhone needs a tap of permission: false once refused or
  /// closed, and it is then offered only beside the switch.
  static bool offerTilt = true;

  /// Tells the switch's row that the tilt was allowed or refused.
  static final tiltAnswered = Ping();

  static Future<void> setSnow(bool v) async {
    snow.value = v;
    await (await SharedPreferences.getInstance()).setBool('snow', v);
  }

  static Future<void> setOfferTilt(bool v) async {
    offerTilt = v;
    await (await SharedPreferences.getInstance()).setBool('snow_tilt', v);
  }

  static bool autoLock = true;
  static int lockMinutes = 5;

  /// True when the hub refuses writes (read-only mode on, or a support login).
  static bool readOnly = false;
  static bool admin = true;

  /// An employee's name, buttons (staff/perms.dart) and shops (null = all),
  /// from hub_whoami (v023). The servers refuse the rest; this only decides
  /// what is shown.
  static String name = '';
  static Set<String> perms = const {};

  /// False when the hub did not answer: an employee sees nothing then.
  static bool known = false;
  static bool can(String key) => admin || perms.contains(key);
  static bool canAny(Iterable<String> keys) => admin || keys.any(perms.contains);

  /// «العملة» من الإعدادات: عملة عرض مجاميع الدفعات (الأساس دولار، والتحويل
  /// من جدول أسعار الصرف fx_rates). بلا سعر صرف للعملة، المجموع بيضل بالدولار.
  static String currency = 'USD';

  /// «هدف الشهر» in the display currency (0 = none). On this device only.
  static double monthGoal = 0;

  static Future<void> setMonthGoal(double v) async {
    monthGoal = v;
    await (await SharedPreferences.getInstance()).setDouble('month_goal', v);
  }

  static Future<void> setCurrency(String c) async {
    currency = c;
    await (await SharedPreferences.getInstance()).setString('currency', c);
  }

  /// Folded lines of the phone's home that stay open on this device, as they
  /// were left (asked on 2027-01-01).
  static final openFolds = <String>{};
  static Future<void> toggleFold(String id) async {
    openFolds.contains(id) ? openFolds.remove(id) : openFolds.add(id);
    await (await SharedPreferences.getInstance()).setStringList(
      'home_open',
      [...openFolds],
    );
  }

  /// «العمق»: raised boxes that lean to a finger. Off = the flat look.
  static bool depth = true;
  static Future<void> setDepth(bool v) async {
    depth = v;
    await (await SharedPreferences.getInstance()).setBool('depth', v);
  }

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    depth = p.getBool('depth') ?? true;
    openFolds
      ..clear()
      ..addAll(p.getStringList('home_open') ?? const []);
    final saved = p.getString('look');
    followSystem = saved == 'system';
    look =
        AppLook.values.asNameMap()[saved] ??
        ((p.getBool('dark') ?? true) ? AppLook.night : AppLook.light);
    towardsNight = true;
    admin = !(p.getBool('staff') ?? false);
    currency = p.getString('currency') ?? 'USD';
    monthGoal = p.getDouble('month_goal') ?? 0;
    autoLock = p.getBool('auto_lock') ?? true;
    snow.value =
        p.getBool('snow') ??
        !WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations;
    offerTilt = p.getBool('snow_tilt') ?? true;
  }

  static Future<void> setDark(bool v) =>
      setLook(v ? AppLook.night : AppLook.light);

  static Future<void> setLook(AppLook v) async {
    followSystem = false;
    look = v;
    final p = await SharedPreferences.getInstance();
    await p.setString('look', v.name);
    await p.setBool('dark', v != AppLook.light);
  }

  /// One press of the button: فاتح ← غروب ← ليلي ← غروب ← فاتح.
  static Future<void> stepLook() {
    final from = shown;
    if (from == AppLook.light) towardsNight = true;
    if (from == AppLook.night) towardsNight = false;
    return setLook(AppLook.values[from.index + (towardsNight ? 1 : -1)]);
  }

  static Future<void> setFollowSystem(bool on) async {
    if (!on) return setLook(shown);
    followSystem = true;
    await (await SharedPreferences.getInstance()).setString('look', 'system');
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
      name = '${r['name'] ?? ''}';
      perms = {for (final p in r['perms'] as List? ?? const []) '$p'};
      known = true;
      await (await SharedPreferences.getInstance()).setBool('staff', !admin);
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
  String toString() => 'وضع القراءة فقط مفعّل: لا يمكن التعديل';
}

/// العملات بخانة «العملة» بالإعدادات: (الرمز، الاسم، الإشارة).
const hubCurrencies = <(String, String, String)>[
  ('USD', 'الدولار الأمريكي', '\$'),
  ('SYP', 'الليرة السورية', 'ل.س'),
  ('SAR', 'الريال السعودي', 'ر.س'),
  ('KWD', 'الدينار الكويتي', 'د.ك'),
  ('QAR', 'الريال القطري', 'ر.ق'),
  ('AED', 'الدرهم الإماراتي', 'د.إ'),
  ('JOD', 'الدينار الأردني', 'د.أ'),
];

String hubCurrencyName(String c) =>
    hubCurrencies.where((x) => x.$1 == c).map((x) => x.$2).firstOrNull ?? c;

/// مبلغ بالدولار معروض بعملة الإعدادات (عبر usdPerUnit). بلا سعر: بالدولار.
String inDisplayCurrency(
  double usd,
  Map<String, double> usdPerUnit, {
  int decimals = 2,
}) {
  final c = HubPrefs.currency;
  final rate = usdPerUnit[c] ?? 0;
  if (c == 'USD' || rate <= 0) return '\$${usd.toStringAsFixed(decimals)}';
  final sym =
      hubCurrencies.where((x) => x.$1 == c).map((x) => x.$3).firstOrNull ?? c;
  return '${(usd / rate).toStringAsFixed(decimals)} $sym';
}
