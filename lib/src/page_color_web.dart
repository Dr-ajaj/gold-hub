import 'dart:js_interop';
import 'dart:ui';

@JS('hubPageColor')
external void _show(String color, bool dark);

/// The colour around the app: status bar and page (web/index.html).
void showPageColor(Color color, {required bool dark}) {
  final hex = (color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  try {
    _show('#$hex', dark);
  } catch (_) {} // an index.html kept from before
}
