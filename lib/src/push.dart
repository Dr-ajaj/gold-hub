import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'push/web_token.dart';

/// Push notifications (Firebase project gold-hub-cbbb5, decision 2026-12-11).
/// For now the web app (PWA, Android + iPhone home screen). Native Android
/// and Windows: later (no FCM on Windows).
class HubPush {
  static bool get supported => webPushSupported();
  static bool get granted => webPushPermission() == 'granted';

  /// Asks permission, gets this device's token and saves it on the hub.
  /// Returns null on success, else an Arabic reason.
  static Future<String?> enable(SupabaseClient hub, {bool ask = true}) async {
    if (!supported) {
      return 'هذا الجهاز لا يدعم الإشعارات. تعمل على تطبيق الأندرويد أو نسخة الويب (الآيفون: أضفها إلى الشاشة الرئيسية أولاً).';
    }
    try {
      final token = await webPushToken(ask: ask);
      if (token.isEmpty) return 'لم تُفعّل الإشعارات بعد';
      await hub.from('push_devices').upsert({
        'token': token,
        'platform': kIsWeb ? 'web' : 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      return null;
    } catch (e) {
      return '$e'.contains('denied')
          ? 'الإشعارات مسكّرة من إعدادات المتصفح'
          : 'تعذّر التفعيل، حاول مرة أخرى';
    }
  }

  /// Quietly refreshes the saved token when permission was already given.
  static Future<void> refresh(SupabaseClient hub) async {
    if (supported && granted) await enable(hub, ask: false);
  }

  /// Sends through the hub's push function. [tokens] null = my own devices.
  static Future<(int, int)> send(
    SupabaseClient hub, {
    List<String>? tokens,
    required String title,
    required String text,
    String? shop,
  }) async {
    final r = await hub.functions.invoke(
      'push',
      body: {
        'toDeveloper': tokens == null,
        'tokens': ?tokens,
        'title': title,
        'text': text,
        'shop': ?shop,
      },
    );
    final d = r.data as Map? ?? const {};
    return (
      (d['sent'] as num?)?.toInt() ?? 0,
      (d['failed'] as num?)?.toInt() ?? 0,
    );
  }

  static Future<int> myDevices(SupabaseClient hub) async =>
      (await hub.from('push_devices').select('token')).length;
}
