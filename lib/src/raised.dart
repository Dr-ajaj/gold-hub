import 'dart:async';

import 'package:flutter/gestures.dart' show kPressTimeout;
import 'package:material_ui/material_ui.dart';

import 'home/widgets.dart' show homeMotion;
import 'hub_prefs.dart';
import 'theme.dart';

/// The surface of a section box: its panel colour, a hair lighter at the top,
/// a thin frame that catches light on the upper edge, a slim lower side and a
/// soft shadow. Each look has its own. It takes the same room as the thin edge
/// it replaced (1 point), so nothing inside moves.
class RaisedBox extends Decoration {
  RaisedBox({this.radius = 14, this.high = false, this.glass = false})
    : look = HubColors.look,
      flat = !HubPrefs.depth;

  /// «العمق» is off: the plain panel with its thin edge.
  final bool flat;
  final double radius;

  /// Floats over the boxes (the phone's bar): a shade lighter than they are.
  final bool high;

  /// Lets a little of the page behind show through. No blur: that would cost
  /// a pass of the graphics chip on every frame of a scroll.
  final bool glass;

  /// How solid the face of a [glass] box is.
  static const glassFace = .82;

  /// Where the colours are (0 = صباح, 1 = العصر, 2 = ليلي).
  final double look;

  static Color _at(double t, int light, int dusk, int night) => t <= 1
      ? Color.lerp(Color(light), Color(dusk), t.clamp(0, 1))!
      : Color.lerp(Color(dusk), Color(night), (t - 1).clamp(0, 1))!;

  Color get faceTop => high
      ? _at(look, 0xFFEAE2CE, 0xFF4A202B, 0xFF181A1E)
      : _at(look, 0xFFF3EDDD, 0xFF33131A, 0xFF0C0D0F);
  Color get faceBottom => high
      ? _at(look, 0xFFDFD5BD, 0xFF3A1720, 0xFF0F1113)
      : _at(look, 0xFFEAE2CE, 0xFF230B11, 0xFF050506);
  Color get frameTop => _at(look, 0xFFE2D9C3, 0xFF7A4650, 0xFF3A3F46);
  Color get frameBottom => _at(look, 0xFFCDC1A6, 0xFF3D1A23, 0xFF17191C);
  Color get shine => _at(look, 0xE6FFFFFF, 0x24F6D3CB, 0x17E6ECF5);
  Color get side => _at(look, 0xFFD0C5A9, 0xFF160508, 0xFF0E1012);
  Color get shadow => _at(look, 0x2E5B4A28, 0x99000000, 0xB3000000);

  RRect _shape(Rect r) => RRect.fromRectAndRadius(
    r,
    Radius.circular(radius.clamp(0, r.shortestSide / 2)),
  );

  @override
  EdgeInsetsGeometry get padding => const EdgeInsets.all(1);

  @override
  Path getClipPath(Rect rect, TextDirection textDirection) =>
      Path()..addRRect(_shape(rect));

  @override
  bool hitTest(Size size, Offset position, {TextDirection? textDirection}) =>
      _shape(Offset.zero & size).contains(position);

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _RaisedPainter(this);

  @override
  bool operator ==(Object other) =>
      other is RaisedBox &&
      other.radius == radius &&
      other.high == high &&
      other.glass == glass &&
      other.flat == flat &&
      other.look == look;

  @override
  int get hashCode => Object.hash(radius, high, glass, look, flat);
}

class _RaisedPainter extends BoxPainter {
  _RaisedPainter(this.box);
  final RaisedBox box;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final rect = offset & configuration.size!;
    final shape = box._shape(rect);
    Shader down(Color a, Color b) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [a, b],
    ).createShader(rect);

    final face = shape.deflate(1);
    if (box.flat) {
      final solid = box.glass ? RaisedBox.glassFace : 1.0;
      canvas
        ..drawDRRect(shape, face, Paint()..color = HubColors.edge)
        ..drawRRect(
          face,
          Paint()
            ..color = (box.high ? HubColors.card2 : HubColors.card).withValues(
              alpha: solid,
            ),
        );
      return;
    }
    final shadow = Paint()
      ..color = box.shadow
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
    final under = shape.shift(const Offset(0, 7)).deflate(3);
    final frame = Paint()..shader = down(box.frameTop, box.frameBottom);
    if (box.glass) {
      // Only around the box, so that nothing darkens what shows through.
      canvas
        ..save()
        ..clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(rect.inflate(32))
            ..addRRect(shape),
        )
        ..drawRRect(under, shadow)
        ..restore()
        ..drawDRRect(shape, face, frame);
    } else {
      canvas
        ..drawRRect(under, shadow)
        // Its own thickness, seen a little from above.
        ..drawRRect(shape.shift(const Offset(0, 2)), Paint()..color = box.side)
        ..drawRRect(shape, frame);
    }
    final solid = box.glass ? RaisedBox.glassFace : 1.0;
    canvas
      ..drawRRect(
        face,
        Paint()
          ..shader = down(
            box.faceTop.withValues(alpha: solid),
            box.faceBottom.withValues(alpha: solid),
          ),
      )
      // The light along the upper edge, gone a few points further down.
      ..drawRRect(
        face.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [box.shine, box.shine.withValues(alpha: 0)],
          ).createShader(Rect.fromLTWH(rect.left, rect.top, rect.width, 22)),
      );
  }
}

/// Gives a box its quiet depth: it settles back into the page when it first
/// shows, and leans by a hair towards a finger that rests on it. Only the
/// picture moves; the layout and the text sizes stay. Still when the device
/// asks for less motion, and for a box inside another one.
class Lifted extends StatefulWidget {
  const Lifted({super.key, required this.child});
  final Widget child;

  @override
  State<Lifted> createState() => _LiftedState();
}

class _Inside extends InheritedWidget {
  const _Inside({required super.child});
  @override
  bool updateShouldNotify(_Inside old) => false;
}

class _LiftedState extends State<Lifted> with TickerProviderStateMixin {
  /// 0 = a little forward, 1 = at rest.
  late final _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );

  /// 1 = pressed.
  late final _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 170),
    reverseDuration: const Duration(milliseconds: 420),
  );
  late final _moves = Listenable.merge([_settle, _press]);
  Offset _finger = Offset.zero, _down = Offset.zero;

  /// In a list: the lean waits to see that the finger is not there to scroll.
  Timer? _wait;
  bool _first = true, _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still =
        !homeMotion ||
        !HubPrefs.depth ||
        MediaQuery.disableAnimationsOf(context) ||
        context.getInheritedWidgetOfExactType<_Inside>() != null;
    if (_still) {
      _settle.value = 1;
      _press.value = 0;
    } else if (_first) {
      // Boxes that come up while scrolling are simply there.
      final list = Scrollable.maybeOf(context)?.position;
      if (list == null || !list.hasPixels || list.pixels < 1) {
        _settle.forward(from: 0);
      }
    }
    _first = false;
  }

  @override
  void dispose() {
    _wait?.cancel();
    _settle.dispose();
    _press.dispose();
    super.dispose();
  }

  void _touch(PointerDownEvent e) {
    final box = context.findRenderObject();
    if (_still || !HubPrefs.depth || box is! RenderBox || box.size.isEmpty) {
      return;
    }
    final half = box.size.center(Offset.zero), at = e.localPosition - half;
    _down = e.position;
    _finger = Offset(
      (at.dx / half.dx).clamp(-1.0, 1.0),
      (at.dy / half.dy).clamp(-1.0, 1.0),
    );
    _wait?.cancel();
    if (Scrollable.maybeOf(context) == null) {
      _press.forward();
      return;
    }
    // As buttons in a list do: a swipe never starts the lean, so nothing
    // leans (and no soft shadow is drawn again) while the page scrolls.
    _wait = Timer(kPressTimeout, () {
      _wait = null;
      _press.forward();
    });
  }

  void _leave([PointerEvent? _]) {
    _wait?.cancel();
    _wait = null;
    if (_press.value > 0) _press.reverse();
  }

  void _up(PointerEvent e) {
    // A quick tap: still a short lean before it goes back.
    if (_wait != null) {
      _wait!.cancel();
      _wait = null;
      _press.animateTo(.5).whenComplete(() {
        if (mounted) _press.reverse();
      });
      return;
    }
    _leave();
  }

  /// How far back an edge goes, in points: the same for small and big boxes.
  static const _depth = 7.0;

  Matrix4 _place(Size size) {
    final m = Matrix4.identity();
    final up = 1 - Curves.easeOutCubic.transform(_settle.value);
    final p = Curves.easeOut.transform(_press.value);
    if (up == 0 && p == 0) return m;
    m.setEntry(3, 2, .0009);
    if (up > 0) {
      m
        ..translateByDouble(0, 12 * up, 0, 1)
        ..rotateX((-26 / size.height).clamp(-.14, 0) * up);
    }
    if (p > 0) {
      m
        ..translateByDouble(0, 0, 3 * p, 1)
        ..rotateX((_depth * 2 / size.height).clamp(0, .05) * _finger.dy * p)
        ..rotateY((-_depth * 2 / size.width).clamp(-.05, 0) * _finger.dx * p);
    }
    return m;
  }

  @override
  Widget build(BuildContext context) => _Inside(
    child: Listener(
      onPointerDown: _touch,
      onPointerUp: _up,
      onPointerCancel: _leave,
      onPointerMove: (e) {
        // A scroll or a swipe: it is not resting on the box.
        if ((e.position - _down).distance > 10) _leave();
      },
      child: AnimatedBuilder(
        animation: _moves,
        builder: (context, child) {
          final box = this.context.findRenderObject();
          final size = box is RenderBox && box.hasSize && !box.size.isEmpty
              ? box.size
              : const Size(360, 200);
          return Transform(
            alignment: Alignment.center,
            transform: _place(size),
            transformHitTests: false,
            child: child,
          );
        },
        child: widget.child,
      ),
    ),
  );
}
