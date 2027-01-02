import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Talks to MainActivity.
const appChannel = MethodChannel('hub/app');

bool get onAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Back on the home page: the app goes behind the others and stays open, so
/// that coming back to it does not start it again.
Future<void> leaveApp() async {
  try {
    await appChannel.invokeMethod<void>('toBack');
  } catch (_) {
    await SystemNavigator.pop();
  }
}
