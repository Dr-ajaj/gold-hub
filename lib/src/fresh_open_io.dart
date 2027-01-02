import 'app_back.dart';

/// False when the phone closed the app behind others and now brings it back
/// where it was: the intro is not shown again then.
Future<bool> freshOpen() async {
  if (!onAndroid) return true;
  try {
    return await appChannel.invokeMethod<bool>('restored') != true;
  } catch (_) {
    return true;
  }
}
