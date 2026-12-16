import 'dart:js_interop';

@JS('hubPush.supported')
external bool _supported();
@JS('hubPush.permission')
external String _permission();
@JS('hubPush.token')
external JSPromise<JSString> _token(bool ask);

bool webPushSupported() {
  try {
    return _supported();
  } catch (_) {
    return false;
  }
}

String webPushPermission() {
  try {
    return _permission();
  } catch (_) {
    return 'unsupported';
  }
}

Future<String> webPushToken({required bool ask}) async =>
    (await _token(ask).toDart).toDart;
