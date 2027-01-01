import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'home/widgets.dart' show homeMotion;
import 'theme.dart';

/// A box and what it holds. The list slides out from under the box and back
/// as a narrower tongue joined to it (preview of model 3, 2027-01-01). Its lower edge can be taken by a finger, pushed up and thrown:
/// it goes back under the box, and the box shakes softly.
class UnderDrawer extends StatefulWidget {
  const UnderDrawer({
    super.key,
    required this.open,
    required this.box,
    required this.child,
    required this.onClose,
  });
  final bool open;

  /// The box above, and what lies under it when open.
  final Widget box, child;

  /// Asked when a finger has closed it.
  final VoidCallback onClose;

  /// A push or a throw this fast (points a second) closes it.
  static const flick = 350.0;

  @override
  State<UnderDrawer> createState() => _UnderDrawerState();
}

class _UnderDrawerState extends State<UnderDrawer>
    with TickerProviderStateMixin {
  late final _out = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: widget.open ? 1 : 0,
  )..addStatusListener((_) => setState(() {}));

  /// The shake after a throw.
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );

  /// The lean while held: from where along the edge it was taken (-1 .. 1).
  late final _let = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  double _lean = 0, _side = 0, _pushed = 0;
  bool _held = false;

  static const _mostLean = .022; // radians, about 1.3 degrees
  static const _jump = 7.0; // points

  final _layerKey = GlobalKey();

  bool get _still => !homeMotion || MediaQuery.disableAnimationsOf(context);

  @override
  void didUpdateWidget(UnderDrawer old) {
    super.didUpdateWidget(old);
    if (old.open == widget.open) return;
    if (_still) {
      _out.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _out.forward();
    } else if (!_out.isAnimating) {
      _out.reverse();
    }
  }

  @override
  void dispose() {
    _out.dispose();
    _shake.dispose();
    _let.dispose();
    super.dispose();
  }

  void _grab(DragStartDetails d) {
    final box = context.findRenderObject();
    if (box is! RenderBox || box.size.width == 0) return;
    _out.stop();
    _let.stop();
    final x = box.globalToLocal(d.globalPosition).dx;
    _side = (x / box.size.width * 2 - 1).clamp(-1.0, 1.0);
    _pushed = 0;
    _held = true;
  }

  void _drag(DragUpdateDetails d) {
    final layer = _layerKey.currentContext?.findRenderObject();
    if (!_held || layer is! RenderBox || layer.size.height == 0) return;
    final dy = d.primaryDelta ?? 0;
    _pushed = math.max(0, _pushed - dy);
    setState(() {
      // The held side goes up first, as a sheet taken by its corner does.
      _lean = _still ? 0 : -_side * _mostLean * math.min(1, _pushed / 50);
    });
    _out.value = (_out.value + dy / layer.size.height).clamp(0.0, 1.0);
  }

  void _release(double speed) {
    if (!_held) return;
    _held = false;
    final close = speed < -UnderDrawer.flick || _out.value < .55;
    if (_still) {
      _lean = 0;
      _out.value = close ? 0 : 1;
      if (close) widget.onClose();
      setState(() {});
      return;
    }
    _let.forward(from: 0);
    if (close) {
      _out
          .animateTo(
            0,
            duration: const Duration(milliseconds: 170),
            curve: Curves.easeIn,
          )
          .whenComplete(() {
            if (mounted) _shake.forward(from: 0);
          });
      widget.onClose();
    } else {
      _out.animateTo(1, curve: Curves.easeOutBack);
    }
  }

  /// The tongue stands in from the box by [_inset]; [_curve] rounds its
  /// shoulders and its lower corners.
  static const _inset = 22.0, _curve = 16.0;

  Widget _layer() {
    // A hair darker than the boxes, whatever the look.
    final face = Color.alphaBlend(
      Colors.black.withValues(alpha: HubColors.dark ? .24 : .02),
      HubColors.card,
    );
    return CustomPaint(
      key: _layerKey,
      painter: _Tongue(face, HubColors.edge),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _inset + 1),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(_curve),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 4, 5, 1),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [widget.child, _grip()],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The lower edge: the only part that takes an up-and-down finger from the
  /// page, so the rest of the list scrolls it as before.
  Widget _grip() => GestureDetector(
    key: const ValueKey('grip'),
    behavior: HitTestBehavior.opaque,
    onVerticalDragStart: _grab,
    onVerticalDragUpdate: _drag,
    onVerticalDragEnd: (d) => _release(d.primaryVelocity ?? 0),
    onVerticalDragCancel: () => _release(0),
    child: SizedBox(
      height: 26,
      child: Center(
        child: Container(
          width: 38,
          height: 4,
          decoration: BoxDecoration(
            color: HubColors.label.withValues(alpha: .45),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Closed, nothing of it is built (the call network is read on opening).
    final shut = !widget.open && _out.value == 0 && !_out.isAnimating;
    final list = shut
        ? const SizedBox.shrink()
        : AnimatedBuilder(
            animation: Listenable.merge([_out, _let]),
            child: SizedBox(width: double.infinity, child: _layer()),
            builder: (context, child) => Transform.rotate(
              // Let go, it swings a little and rests.
              angle: _held
                  ? _lean
                  : _lean *
                        math.cos(_let.value * math.pi * 3) *
                        (1 - _let.value),
              alignment: Alignment.topCenter,
              child: ClipRect(
                child: Align(
                  // Its lower end first: out from behind the edge above.
                  alignment: Alignment.bottomCenter,
                  heightFactor: _held
                      ? _out.value
                      : Curves.easeOutCubic.transform(
                          _out.value.clamp(0.0, 1.0),
                        ),
                  child: child,
                ),
              ),
            ),
          );
    final box = AnimatedBuilder(
      animation: _shake,
      child: widget.box,
      builder: (context, child) {
        final t = _shake.value;
        final wave = _shake.isAnimating
            ? math.sin(t * math.pi * 5) * math.pow(1 - t, 2)
            : 0.0;
        return Transform.translate(
          offset: Offset(0, -_jump * wave),
          child: Transform.rotate(
            angle: (_side < 0 ? -1 : 1) * .012 * wave,
            child: child,
          ),
        );
      },
    );
    // Bottom up, so that the box is painted over what comes from under it.
    return Column(
      verticalDirection: VerticalDirection.up,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [list, box],
    );
  }
}

/// The list joined to its box as one piece: the shoulders curve out of the
/// box's lower edge and run into straight sides.
class _Tongue extends CustomPainter {
  _Tongue(this.face, this.edge);
  final Color face, edge;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = _UnderDrawerState._inset, r = _UnderDrawerState._curve;
    final w = size.width, h = size.height;
    if (h <= 0) return;
    final bend = math.min(r, h / 2);
    final path = Path()
      ..moveTo(inset - bend, 0)
      ..quadraticBezierTo(inset, 0, inset, bend)
      ..lineTo(inset, h - bend)
      ..quadraticBezierTo(inset, h, inset + bend, h)
      ..lineTo(w - inset - bend, h)
      ..quadraticBezierTo(w - inset, h, w - inset, h - bend)
      ..lineTo(w - inset, bend)
      ..quadraticBezierTo(w - inset, 0, w - inset + bend, 0);
    canvas
      ..drawPath(path, Paint()..color = face)
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = edge,
      );
  }

  @override
  bool shouldRepaint(_Tongue old) => old.face != face || old.edge != edge;
}
