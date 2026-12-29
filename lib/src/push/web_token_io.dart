// Native push (2026-12-13): the installed Android app gets notifications
// itself through Firebase Cloud Messaging (Android app registered in
// gold-hub-cbbb5). Windows/macOS: FCM has no support there.
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

// Public client config (ships inside the APK anyway), not a secret.
const _options = FirebaseOptions(
  apiKey: 'AIzaSyB5tu6_ACYlv6BfBrvEFbHDLI5XGcNlEkI',
  appId: '1:48585733242:android:eadbadba94be26273837c3',
  messagingSenderId: '48585733242',
  projectId: 'gold-hub-cbbb5',
  storageBucket: 'gold-hub-cbbb5.firebasestorage.app',
);

bool webPushSupported() => Platform.isAndroid;

/// Android: asked for real inside [webPushToken]; 'granted' lets the quiet
/// refresh at start-up run (it does nothing when permission is off).
String webPushPermission() => Platform.isAndroid ? 'granted' : 'unsupported';

Future<String> webPushToken({required bool ask}) async {
  if (!Platform.isAndroid) return '';
  if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: _options);
  final m = FirebaseMessaging.instance;
  var s = await m.getNotificationSettings();
  if (s.authorizationStatus != AuthorizationStatus.authorized && ask) {
    s = await m.requestPermission();
  }
  if (s.authorizationStatus == AuthorizationStatus.denied) {
    if (ask) throw StateError('denied');
    return '';
  }
  if (s.authorizationStatus != AuthorizationStatus.authorized) return '';
  return await m.getToken() ?? '';
}

/// A tap on a notification (the app opened by it, or brought back by it)
/// hands its data and title to [onTap]. Android only.
Future<void> listenPushOpens(void Function(Map<String, dynamic> data, String? title) onTap) async {
  if (!Platform.isAndroid) return;
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: _options);
    final m = FirebaseMessaging.instance;
    void tap(RemoteMessage r) => onTap(Map<String, dynamic>.from(r.data), r.notification?.title);
    FirebaseMessaging.onMessageOpenedApp.listen(tap);
    final first = await m.getInitialMessage();
    if (first != null) tap(first);
  } catch (_) {
    // No notifications on this device: nothing to open.
  }
}
