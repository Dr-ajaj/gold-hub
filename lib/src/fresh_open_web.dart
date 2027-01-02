import 'dart:js_interop';

@JS('hubFreshOpen')
external JSBoolean? get _fresh;

/// False for a page the browser dropped by itself and loads again
/// (web/index.html).
Future<bool> freshOpen() async {
  try {
    return _fresh?.toDart ?? true;
  } catch (_) {
    return true; // an index.html kept from before
  }
}
