import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'handoff.dart';
import 'plans.dart';
import 'push_setup.dart';
import 'shop_link.dart';
import 'tool_screens_3.dart' show shopSettingsBackup;

/// The real checks of «ملف تسليم محل»: the automatic wires are read from the
/// hub, the site and the shop's server, never ticked by hand.

/// The newest SQL version of the shop app (gold-shop-app migrations).
/// Raise it with every new shop migration (REFERENCE §59).
const latestShopServerVersion = 172;

/// Where the shops' pages are published.
const shopsSite = 'https://dr-ajaj.github.io';

/// What was found. A null fact = it could not be checked.
class HandoffFacts {
  bool? serverUp, connected, ownerSignedIn, profile, licensed, hasPlan;
  bool? contract, payment, featuresMatch, sitePage, webApp;
  bool? shopDevice, pushLinked, protection, backup, devAccess;
  int? serverVersion, codes;
}

class CheckResult {
  const CheckResult(this.done, this.detail);
  final bool done;
  final String detail;
}

const unchecked = 'تعذّر الفحص';
const notConnected = 'القاعدة غير متصلة بالمحل';

/// Pure: facts → the state of every automatic wire.
Map<String, CheckResult> evaluateHandoff(HandoffFacts f) {
  CheckResult of(bool? v, String yes, String no, [String? unknown]) => v == null
      ? CheckResult(false, unknown ?? unchecked)
      : CheckResult(v, v ? yes : no);
  final shop = f.connected == true ? unchecked : notConnected;
  final v = f.serverVersion, c = f.codes;
  return {
    'server': of(f.serverUp, 'يردّ', 'لا يردّ'),
    'server_version': v == null
        ? CheckResult(false, shop)
        : CheckResult(
            v >= latestShopServerVersion,
            v >= latestShopServerVersion
                ? 'النسخة ${arabicDigits(v)}'
                : 'النسخة ${arabicDigits(v)}، والأحدث ${arabicDigits(latestShopServerVersion)}',
          ),
    'dev_email': of(f.connected, 'متصل', 'غير متصل'),
    'second_code': c == null
        ? CheckResult(false, shop)
        : CheckResult(c >= 2, '${arabicDigits(c > 2 ? 2 : c)} من ٢'),
    'owner': of(f.ownerSignedIn, 'دخل التطبيق', 'لم يدخل بعد', shop),
    'profile': of(f.profile, 'مكتملة', 'الهاتف أو العنوان ناقص'),
    'plan': of(
      f.hasPlan == null || f.licensed == null
          ? null
          : f.hasPlan! && f.licensed!,
      'محددة وسارية',
      f.hasPlan == false ? 'لا توجد باقة' : 'الترخيص غير سارٍ',
      f.hasPlan == false ? 'لا توجد باقة' : shop,
    ),
    'contract': of(
      f.contract == null || f.payment == null
          ? null
          : f.contract! && f.payment!,
      'مسجّلان',
      f.contract == false ? 'لا يوجد عقد' : 'لا توجد دفعة',
    ),
    'features': of(f.featuresMatch, 'مطابقة', 'غير مطابقة', shop),
    'site': of(
      f.sitePage == null || f.webApp == null ? null : f.sitePage! && f.webApp!,
      'منشورتان',
      f.sitePage == false ? 'صفحة المحل غير منشورة' : 'نسخة الويب غير منشورة',
    ),
    'first_release': of(f.shopDevice, 'ظهر دخول', 'لم يظهر بعد', shop),
    'firebase': of(f.pushLinked, 'مربوطة', 'غير مربوطة'),
    'devices': of(f.protection, 'مفعّلة', 'غير مفعّلة', shop),
    'backup': of(f.backup, 'محفوظة', 'لا توجد نسخة'),
    'dev_access': of(f.devAccess, 'الفحص ناجح', 'غير مربوط أو مرفوض'),
  };
}

/// The wires the hub can carry out itself, with what the confirm says.
const handoffActions = <String, String>{
  'firebase': 'يُربط خادم المحل بإشعارات القاعدة.',
  'backup': 'تُحفظ الآن نسخة من إعدادات المحل في القاعدة.',
  'dev_access':
      'يُضاف المحل إلى الفحص الدوري لبقاء المطوّر، ثم يُفحص الآن. '
      'إذا رُفض الوصول مرتين يصبح تطبيق المحل للقراءة فقط.',
  'features': 'تُفتح أدوات الباقة على خادم المحل وتُقفل غيرها.',
};

/// The Supabase project of a shop's server address, null when not one.
String? projectRef(String url) =>
    RegExp(r'^https://([a-z0-9]{20})\.supabase\.co/?$')
        .firstMatch(url)
        ?.group(1);

abstract class HandoffChecker {
  Future<Map<String, CheckResult>> check(HubShop shop);

  /// Carries out [wire]; null = done, otherwise why not.
  Future<String?> run(HubShop shop, String wire);
}

class HubHandoffChecker implements HandoffChecker {
  HubHandoffChecker(this.hub);
  final SupabaseClient hub;

  static Future<T?> _try<T>(Future<T?> Function() op) async {
    try {
      return await op();
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _published(String url) async {
    final r = await http
        .get(Uri.parse('$url?t=${DateTime.now().millisecondsSinceEpoch}'))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode == 200) return true;
    if (r.statusCode == 404) return false;
    throw http.ClientException('status ${r.statusCode}');
  }

  Future<bool> _any(
    String table,
    String id, [
    String column = 'shop_id',
  ]) async =>
      (await hub.from(table).select(column).eq(column, id).limit(1)).isNotEmpty;

  Future<Map<String, dynamic>?> _row(String table, String id) =>
      hub.from(table).select().eq('shop_id', id).maybeSingle();

  @override
  Future<Map<String, CheckResult>> check(HubShop shop) async {
    final f = HandoffFacts(), id = shop.id;
    final slug = id.replaceAll('_', '');

    Future<void> hubSide() async {
      await Future.wait([
        _try(() async => f.contract = await _any('contracts', id)),
        _try(() async => f.payment = await _any('payments', id)),
        _try(() async => f.backup = await _any('shop_backups', id)),
        _try(() async => f.pushLinked = await _any('push_shop_keys', id)),
        _try(() async => f.hasPlan = await _any('shop_plans', id)),
        _try(() async {
          final bill = await _row('billing', id);
          final data = await _row('shop_profiles', id);
          bool set(Object? v) => '${v ?? ''}'.trim().isNotEmpty;
          return f.profile = set(bill?['owner_phone']) && set(data?['address']);
        }),
        _try(() async {
          final a = await _row('shop_access', id);
          return f.devAccess =
              a != null && a['enabled'] == true && a['status'] == 'ok';
        }),
        _try(() async => f.sitePage = await _published('$shopsSite/$slug/')),
        _try(
          () async =>
              f.webApp = await _published('$shopsSite/$slug/app/version.json'),
        ),
      ]);
    }

    Future<void> shopSide() async {
      if (shop.url.isEmpty) {
        f.serverUp = f.connected = false;
        return;
      }
      await _try(() async {
        final r = await http
            .get(
              Uri.parse('${shop.url}/auth/v1/health'),
              headers: {'apikey': shop.key},
            )
            .timeout(const Duration(seconds: 15));
        return f.serverUp = r.statusCode == 200;
      });
      final link = ShopLink(shop, hub);
      f.connected = await _try(link.restore) ?? false;
      if (f.connected != true) return;
      await _try(() async => f.serverVersion = await link.serverVersion());
      await _try(() async {
        final all = await link.db.auth.mfa.listFactors();
        return f.codes = all.totp.length;
      });
      final lic = await _try(link.license);
      final uuid = lic?['shop_id'] as String?;
      if (uuid == null) return;
      f.licensed =
          lic!['active'] != false &&
          !(lic['type'] == 'until' &&
              (DateTime.tryParse('${lic['until']}')?.isBefore(
                    DateTime.now().subtract(const Duration(days: 1)),
                  ) ??
                  true));
      await _try(() async {
        final m = await link.members(uuid);
        return f.ownerSignedIn = m.any(
          (x) =>
              x['role'] == 'owner' &&
              x['active'] != false &&
              x['last_login_at'] != null,
        );
      });
      await _try(() async {
        final me = link.db.auth.currentUser?.email?.toLowerCase();
        return f.shopDevice = (await link.authEvents()).any(
          (e) =>
              e['outcome'] == 'success' &&
              '${e['email'] ?? ''}'.toLowerCase() != me,
        );
      });
      await _try(() async {
        final d = await link.shopDevices(uuid);
        return f.protection = d?['enabled'] == true;
      });
      await _try(() async {
        final c = await _changes(link, uuid);
        return f.featuresMatch = c == null
            ? null
            : c.$1.isEmpty && c.$2.isEmpty && !c.$3;
      });
    }

    await Future.wait([hubSide(), shopSide()]);
    return evaluateHandoff(f);
  }

  /// What the shop's server differs from its package; null = no package.
  Future<(Map<String, String>, Map<String, Map<String, int?>>, bool, ShopPlan)?>
  _changes(ShopLink link, String uuid) async {
    final plans = await PlanStore(hub).load();
    final p = ShopPlan.fromRow(await _row('shop_plans', link.shop.id), plans);
    final features = await link.features(uuid);
    if (p == null || features == null) return null;
    final staff = await link.staffLimit(uuid);
    return (
      planSwitchChanges(p, features),
      planLimitChanges(p, features),
      staff != p.limits['users'],
      p,
    );
  }

  @override
  Future<String?> run(HubShop shop, String wire) async {
    try {
      final link = ShopLink(shop, hub);
      switch (wire) {
        case 'firebase':
          final r = await connectShopPush(hub, link);
          return r.ok ? null : r.message;
        case 'backup':
          final data = await shopSettingsBackup(link);
          if (data == null) return notConnected;
          await hub.from('shop_backups').insert({
            'shop_id': shop.id,
            'data': data,
          });
        case 'dev_access':
          final ref = projectRef(shop.url);
          if (ref == null) return 'عنوان خادم المحل ليس مشروع Supabase';
          await hub.from('shop_access').upsert({
            'shop_id': shop.id,
            'project_ref': ref,
            'enabled': true,
          }, onConflict: 'shop_id');
          await hub.functions.invoke('check-dev-access');
        case 'features':
          if (!await link.restore()) return notConnected;
          final uuid = (await link.license())?['shop_id'] as String?;
          final c = uuid == null ? null : await _changes(link, uuid);
          if (c == null) return 'لا توجد باقة لهذا المحل';
          final (switches, limits, staff, p) = c;
          for (final MapEntry(:key, :value) in switches.entries) {
            await link.setFeature(uuid!, key, value);
          }
          for (final MapEntry(:key, :value) in limits.entries) {
            await link.setFeatureLimits(uuid!, key, null, value);
          }
          if (staff) await link.setStaffLimit(uuid!, p.limits['users']);
        default:
          return 'لا يُنفَّذ من القاعدة';
      }
      await hub.from('audit_log').insert({
        'action': 'handoff_run',
        'shop_id': shop.id,
        'detail': {'wire': wire},
      });
      return null;
    } catch (e) {
      return 'تعذّر: $e';
    }
  }
}
