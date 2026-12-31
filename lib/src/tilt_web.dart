import 'dart:js_interop';

import 'tilt.dart' show sideTilt;

@JS('hubTilt')
external _HubTilt? get _js;

extension type _HubTilt._(JSObject _) implements JSObject {
  external bool needsTap();
  external JSArray<JSNumber>? read();
  external void start();
  external void stop();
  external JSPromise<JSBoolean> ask();
}

/// How the device is held (web/tilt.js).
class Tilt {
  static void start() => _js?.start();
  static void stop() => _js?.stop();

  /// See [sideTilt]; null = this device does not tell (or not yet).
  static double? get side {
    final r = _js?.read()?.toDart;
    if (r == null) return null;
    return sideTilt(r[0].toDartDouble, r[1].toDartDouble, r[2].toDartDouble);
  }

  /// iPad / iPhone: a tap has to allow it first.
  static bool get needsTap => _js?.needsTap() ?? false;

  /// Asks for it; call it from a tap. True = allowed.
  static Future<bool> ask() async {
    try {
      return (await _js!.ask().toDart).toDart;
    } catch (_) {
      return false;
    }
  }
}
