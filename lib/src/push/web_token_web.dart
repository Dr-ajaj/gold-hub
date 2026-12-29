import 'dart:convert';
import 'dart:js_interop';

@JS('hubPush.supported')
external bool _supported();
@JS('hubPush.permission')
external String _permission();
@JS('hubPush.token')
external JSPromise<JSString> _token(bool ask);
@JS('hubPush.onOpen')
external void _onOpen(JSFunction f);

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

/// The service worker's tap on a notification, sent to this open window, or
/// the `?open=…` the hub was opened with.
Future<void> listenPushOpens(void Function(Map<String, dynamic> data, String? title) onTap) async {
  final q = Uri.base.queryParameters;
  if (q['open'] != null) onTap(Map<String, dynamic>.from(q), null);
  try {
    _onOpen(((JSString raw) {
      try {
        final j = (jsonDecode(raw.toDart) as Map).cast<String, dynamic>();
        onTap((j['data'] as Map? ?? const {}).cast<String, dynamic>(), j['title'] as String?);
      } catch (_) {}
    }).toJS);
  } catch (_) {
    // An older push.js: the tap only brings the window up.
  }
}
