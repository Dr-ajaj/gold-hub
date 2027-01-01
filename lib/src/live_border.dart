import 'package:material_ui/material_ui.dart';

import 'home/widgets.dart' show homeMotion;

/// A very thin light that goes round a box: it says the servers are watched
/// (asked for on 2027-01-01). Only the light is drawn again, not the box.
class LiveBorder extends StatefulWidget {
  const LiveBorder({
    super.key,
    required this.color,
    required this.child,
    this.radius = 14,
  });
  final Color color;
  final double radius;
  final Widget child;

  @override
  State<LiveBorder> createState() => _LiveBorderState();
}

class _LiveBorderState extends State<LiveBorder>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = homeMotion && !MediaQuery.disableAnimationsOf(context);
    if (!on) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      foregroundPainter: _Light(_turn, widget.color, widget.radius),
      child: RepaintBoundary(child: widget.child),
    ),
  );
}

class _Light extends CustomPainter {
  _Light(this.turn, this.color, this.radius) : super(repaint: turn);
  final Animation<double> turn;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.6),
          Radius.circular(radius),
        ),
      );
    final line = path.computeMetrics().first;
    final all = line.length, head = turn.value * all;
    // A short tail that fades, in a few pieces.
    const pieces = 8;
    final piece = all * .18 / pieces;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < pieces; i++) {
      paint.color = color.withValues(alpha: .85 * (1 - i / pieces));
      final to = (head - i * piece) % all;
      final from = to - piece;
      if (from >= 0) {
        canvas.drawPath(line.extractPath(from, to), paint);
      } else {
        canvas
          ..drawPath(line.extractPath(from + all, all), paint)
          ..drawPath(line.extractPath(0, to), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Light old) => old.color != color || old.radius != radius;
}
