import 'dart:js_interop';

@JS('hubFreshOpen')
external JSBoolean? get _fresh;

/// False for a page that was only loaded again (web/index.html decides).
Future<bool> freshOpen() async {
  try {
    return _fresh?.toDart ?? true;
  } catch (_) {
    return true; // an index.html kept from before
  }
}
