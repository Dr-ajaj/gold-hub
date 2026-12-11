/// Not a browser: no web push here (Android comes with a later build).
bool webPushSupported() => false;
String webPushPermission() => 'unsupported';
Future<String> webPushToken({required bool ask}) async => '';
