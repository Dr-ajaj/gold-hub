import 'dart:js_interop';

@JS('shopPasskey.kind')
external JSPromise<JSString> _kind();
@JS('shopPasskey.auth')
external JSPromise<JSBoolean> _auth(String appName);

/// Face ID / fingerprint in the browser via a local passkey (web/passkey.js).
Future<bool> webBioAvailable() async {
  try {
    return (await _kind().toDart).toDart.isNotEmpty;
  } catch (_) {
    return false;
  }
}

Future<bool> webBio() async {
  try {
    return (await _auth('').toDart).toDart;
  } catch (_) {
    return false;
  }
}
