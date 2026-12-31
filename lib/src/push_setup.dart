import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'hub_prefs.dart';
import 'shop_link.dart';

/// «ربط الإشعارات» (2026-12-15): connects a shop's server to the hub's
/// `push` function, so the shop's notifications reach its devices.
///
/// The shop keeps the secret in its Vault (shop RPC admin_connect_hub_push);
/// the hub keeps only its sha256 in `push_shop_keys`. The secret is never
/// logged, printed or kept by the hub app.

/// Address of the hub's push function, saved in the shop's Vault.
const hubPushUrl = '$hubUrl/functions/v1/push';

/// A new strong secret: 32 random bytes, base64url without padding.
String newPushSecret([Random? rng]) {
  final r = rng ?? Random.secure();
  final bytes = List<int>.generate(32, (_) => r.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// sha256 hex of [secret], as the hub's push function checks it.
String pushSecretHash(String secret) =>
    sha256.convert(utf8.encode(secret)).toString();

/// True when the shop server has no admin_connect_hub_push yet.
bool isMissingShopFunction(Object e) {
  if (e is! PostgrestException) return false;
  if (e.code == 'PGRST202' || e.code == '42883') return true;
  final m = e.message.toLowerCase();
  return m.contains('admin_connect_hub_push') &&
      (m.contains('could not find') || m.contains('does not exist'));
}

enum PushSetupStatus { done, needsShopUpdate, notConnected, failed }

class PushSetupResult {
  const PushSetupResult(this.status, this.shopName, [this.reason = '']);
  final PushSetupStatus status;
  final String shopName;
  final String reason;

  bool get ok => status == PushSetupStatus.done;

  String get message => switch (status) {
    PushSetupStatus.done => '«$shopName»: رُبطت الإشعارات ✓',
    PushSetupStatus.needsShopUpdate =>
      '«$shopName»: تطبيق المحل يحتاج إلى التحديث الذي يضيف ربط الإشعارات',
    PushSetupStatus.notConnected =>
      '«$shopName»: غير متصل بخادم المحل بعد. اتصل به أولاً، ثم اضغط «ربط الإشعارات»',
    PushSetupStatus.failed =>
      '«$shopName»: تعذّر ربط الإشعارات${reason.isEmpty ? '' : ' ($reason)'}',
  };
}

/// Connects [link]'s shop to the hub push. Never throws.
///
/// Order: the shop stores the new secret first; only then the hub saves its
/// hash. So a shop without the RPC (or any shop-side failure) leaves the
/// hub's key exactly as it was.
Future<PushSetupResult> connectShopPush(
  SupabaseClient hub,
  ShopLink link, {
  Random? rng,
}) async {
  final name = link.shop.name;
  if (HubPrefs.readOnly) {
    return PushSetupResult(PushSetupStatus.failed, name, 'وضع القراءة فقط');
  }
  try {
    if (!link.connected && !await link.restore()) {
      return PushSetupResult(PushSetupStatus.notConnected, name);
    }
  } catch (_) {
    return PushSetupResult(PushSetupStatus.notConnected, name);
  }
  final secret = newPushSecret(rng);
  try {
    await link.connectHubPush(
      url: hubPushUrl,
      secret: secret,
      shopId: link.shop.id,
    );
  } catch (e) {
    if (isMissingShopFunction(e)) {
      return PushSetupResult(PushSetupStatus.needsShopUpdate, name);
    }
    return PushSetupResult(PushSetupStatus.failed, name, shopError(e));
  }
  try {
    await hub.from('push_shop_keys').upsert({
      'shop_id': link.shop.id,
      'secret_hash': pushSecretHash(secret),
    });
  } catch (_) {
    return PushSetupResult(
      PushSetupStatus.failed,
      name,
      'استلم المحل المفتاح لكن القاعدة لم تحفظه، اضغط «ربط الإشعارات» مرة أخرى',
    );
  }
  return PushSetupResult(PushSetupStatus.done, name);
}

/// Tried once in this run: a shop that cannot link is not asked every time.
final _autoTried = <String>{};

/// Links [link]'s notifications without being asked, when the shop is
/// connected and the hub holds no key of it yet (a key that is there is left:
/// a new secret for a working shop would only be a risk). Returns the result
/// only when something was linked now; never throws.
Future<PushSetupResult?> autoConnectPush(SupabaseClient hub, ShopLink link) async {
  if (!HubPrefs.admin || HubPrefs.readOnly || !link.connected) return null;
  if (!_autoTried.add(link.shop.id)) return null;
  try {
    final has = await hub
        .from('push_shop_keys')
        .select('shop_id')
        .eq('shop_id', link.shop.id);
    if (has.isNotEmpty) return null;
  } catch (_) {
    _autoTried.remove(link.shop.id);
    return null;
  }
  final r = await connectShopPush(hub, link);
  return r.ok ? r : null;
}

/// «UNREGISTERED×19, TIMEOUT×1» (push_log.error) in words.
String pushReasonsAr(String error) => [
  for (final part in error.split(','))
    () {
      final x = part.trim().split('×');
      final n = x.length > 1 ? ' (${x[1]})' : '';
      return switch (x[0]) {
            'UNREGISTERED' => 'أجهزة حُذف منها التطبيق أو تجدّد رمزها',
            'SENDER_ID_MISMATCH' => 'رموز قديمة من مشروع إشعارات آخر',
            'INVALID_ARGUMENT' => 'رموز غير صالحة',
            'TIMEOUT' || 'UNAVAILABLE' => 'خدمة الإشعارات لم تردّ في الوقت',
            'QUOTA_EXCEEDED' => 'تجاوز الحد المسموح من الإشعارات',
            'THIRD_PARTY_AUTH_ERROR' => 'مفتاح إشعارات الآيفون أو الويب غير صحيح',
            _ => x[0],
          } +
          n;
    }(),
].join('، ');

/// Right after «محل جديد بضغطة» saves a shop. Never throws.
Future<PushSetupResult> connectNewShopPush(
  SupabaseClient hub, {
  required String id,
  required String name,
  required String country,
  required String url,
  required String key,
}) async {
  try {
    return await connectShopPush(
      hub,
      ShopLink(HubShop(id, name, country, url, key), hub),
    );
  } catch (_) {
    return PushSetupResult(PushSetupStatus.failed, name);
  }
}
