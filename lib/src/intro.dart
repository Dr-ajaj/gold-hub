import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'home/widgets.dart' show homeMotion;
import 'hub_prefs.dart';
import 'velvet.dart';

/// The intro over the app as it opens: the hub's diamond comes in, each look
/// its own way, then the app fades in under it. صباح: a wave fills the stone.
/// العصر: it settles like silk over the velvet. ليلي: a light draws it.
///
/// Played once per run. The app is built underneath from the start, so its
/// data loads meanwhile; it is only not painted until the end.
class IntroGate extends StatefulWidget {
  const IntroGate({super.key, required this.child, this.play = true});
  final Widget child;

  /// False in previews and tests: the app opens straight away.
  final bool play;

  /// Seconds of the intro itself, and of the fade into the app after it.
  static const run = 2.8, fade = .45;

  static bool _shown = false;

  @visibleForTesting
  static void reset() => _shown = false;

  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate>
    with SingleTickerProviderStateMixin {
  static const _total = IntroGate.run + IntroGate.fade;

  late final bool _play = widget.play && !IntroGate._shown;
  late final _look = HubPrefs.shown;
  AnimationController? _c;

  @override
  void initState() {
    super.initState();
    if (!_play) return;
    IntroGate._shown = true;
    _c =
        AnimationController(
          vsync: this,
          duration: Duration(milliseconds: (_total * 1000).round()),
        )..forward().whenComplete(() {
          if (mounted) setState(() {});
        });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A device that asks for less motion opens without it.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) _c?.value = 1;
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final done = c == null || c.isCompleted;
    return AnimatedBuilder(
      animation: c ?? kAlwaysDismissedAnimation,
      child: widget.child,
      builder: (context, child) {
        final t = done ? _total : c.value * _total;
        // The app is painted just before the fade, not on every frame before.
        final under = done || t >= IntroGate.run - .15;
        return Stack(
          textDirection: TextDirection.ltr,
          fit: StackFit.expand,
          children: [
            Offstage(offstage: !under, child: child),
            if (!done)
              Opacity(
                opacity:
                    1 -
                    Curves.easeInOut.transform(
                      ((t - IntroGate.run) / IntroGate.fade).clamp(0.0, 1.0),
                    ),
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _IntroPainter(
                      _look,
                      c,
                      MediaQuery.maybeDevicePixelRatioOf(context) ?? 2,
                      live: homeMotion,
                    ),
                    size: Size.infinite,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The stone of the app's icon, in the icon's own 1024 units.
const _facets = <List<Offset>>[
  [Offset(258, 441), Offset(351, 327), Offset(397, 441)],
  [Offset(364, 320), Offset(660, 320), Offset(611, 441), Offset(413, 441)],
  [Offset(673, 326), Offset(766, 441), Offset(627, 441)],
  [Offset(259, 456), Offset(403, 456), Offset(499, 732)],
  [Offset(419, 456), Offset(606, 456), Offset(512, 723)],
  [Offset(622, 456), Offset(765, 456), Offset(527, 730)],
];
const _middle = Offset(512, 526);
const _stoneW = 508.0, _stoneH = 412.0;

class _IntroPainter extends CustomPainter {
  _IntroPainter(this.look, this.c, this.dpr, {required this.live})
    : super(
        repaint: look == AppLook.dusk
            ? Listenable.merge([c, Velvet.instance, Velvet.instance.ready])
            : c,
      );

  final AppLook look;
  final Animation<double> c;
  final double dpr;
  final bool live;

  /// 0 .. 1 of the part that runs from second [a] to second [b].
  double _part(double a, double b) =>
      ((c.value * _IntroGateState._total - a) / (b - a)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final box = Offset.zero & size;
    final bg = switch (look) {
      AppLook.light => const Color(0xFFF4F1DE),
      AppLook.dusk => const Color(0xFF2A0F16),
      AppLook.night => const Color(0xFF000000),
    };
    canvas.drawRect(box, Paint()..color = bg);
    if (look == AppLook.dusk) {
      Velvet.instance.paint(
        canvas,
        size,
        ground: bg,
        show: 1,
        dpr: dpr,
        live: live,
      );
    }
    final width = math.min(size.shortestSide * .44, 230.0);
    final scale = width / _stoneW;
    final at = Offset(size.width / 2, size.height / 2 - width * .16);
    Offset place(Offset p) => at + (p - _middle) * scale;
    final facets = [for (final f in _facets) f.map(place).toList()];
    final stone = Rect.fromCenter(
      center: at,
      width: width,
      height: _stoneH * scale,
    );
    switch (look) {
      case AppLook.light:
        _wave(canvas, facets, stone);
      case AppLook.dusk:
        _silk(canvas, facets, stone);
      case AppLook.night:
        _thread(canvas, facets, stone);
    }
    _name(canvas, at + Offset(0, stone.height / 2 + width * .24), width);
  }

  static Path _whole(List<List<Offset>> facets) {
    final p = Path();
    for (final f in facets) {
      p.addPolygon(f, true);
    }
    return p;
  }

  /// صباح: the edges show first, then the colour rises in it like water.
  void _wave(Canvas canvas, List<List<Offset>> facets, Rect stone) {
    const ink = Color(0xFF415A77);
    final shape = _whole(facets);
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeJoin = StrokeJoin.round
        ..color = ink.withValues(alpha: .45 * _part(0, .45)),
    );
    final up = Curves.easeInOutSine.transform(_part(.25, 1.95));
    if (up > 0) {
      canvas
        ..save()
        ..clipPath(shape);
      final swell = stone.height * .085 * (1 - up);
      void water(double lead, double shift, double alpha) {
        final level =
            stone.bottom +
            stone.height * .14 -
            (stone.height * 1.32) * math.min(1, up * lead);
        final p = Path()..moveTo(stone.left, stone.bottom + 40);
        for (var i = 0; i <= 48; i++) {
          final x = stone.left + stone.width * i / 48;
          final y =
              level +
              swell *
                  math.sin(
                    i / 48 * math.pi * 2.6 + c.value * 17 + shift,
                  );
          p.lineTo(x, y);
        }
        p
          ..lineTo(stone.right, stone.bottom + 40)
          ..close();
        canvas.drawPath(p, Paint()..color = ink.withValues(alpha: alpha));
      }

      water(1.14, 2.2, .35);
      water(1, 0, 1);
      canvas.restore();
    }
    _sheen(canvas, shape, stone, _part(1.9, 2.65), const Color(0x99FFFFFF));
  }

  /// A facet's edges bent by a passing wave [amp] wide.
  Path _bent(List<Offset> f, Rect stone, double amp, double phase) {
    final p = Path();
    var first = true;
    for (var e = 0; e < f.length; e++) {
      final a = f[e], b = f[(e + 1) % f.length];
      for (var i = 0; i < 28; i++) {
        final q = Offset.lerp(a, b, i / 28)!;
        final y = (q.dy - stone.top) / stone.height;
        final x = (q.dx - stone.left) / stone.width;
        final d = Offset(
          amp * math.sin(y * math.pi * 2.4 - phase),
          amp * .45 * math.sin(x * math.pi * 2.0 - phase * .8),
        );
        if (first) {
          p.moveTo(q.dx + d.dx, q.dy + d.dy);
          first = false;
        } else {
          p.lineTo(q.dx + d.dx, q.dy + d.dy);
        }
      }
    }
    return p..close();
  }

  /// العصر: it comes out of the cloth rippling like silk, and settles.
  void _silk(Canvas canvas, List<List<Offset>> facets, Rect stone) {
    const beige = Color(0xFFD4C4A8);
    final settle = Curves.easeOutCubic.transform(_part(.15, 2.1));
    final amp = stone.width * .17 * (1 - settle);
    final phase = c.value * 19;
    // Two faint folds of it trail behind the stone itself.
    for (final (lag, alpha) in const [(1.9, .14), (1.0, .26), (0.0, 1.0)]) {
      if (lag > 0 && settle >= 1) continue;
      final shape = Path();
      for (final f in facets) {
        shape.addPath(
          _bent(f, stone, amp * (1 + lag * .25), phase - lag),
          Offset.zero,
        );
      }
      canvas.drawPath(
        shape,
        Paint()
          ..color = beige.withValues(
            alpha: alpha * Curves.easeIn.transform(_part(.15, 1.0)),
          ),
      );
      if (lag == 0) {
        _sheen(canvas, shape, stone, _part(1.85, 2.65), const Color(0xB3FFF8EC));
      }
    }
  }

  /// ليلي: a light runs round every facet, the stones fill one after another,
  /// and one corner glints.
  void _thread(Canvas canvas, List<List<Offset>> facets, Rect stone) {
    const sand = Color(0xFFD4C4A8), light = Color(0xFFFFF6E4);
    final run = Curves.easeInOutCubic.transform(_part(.1, 1.55));
    final rest = 1 - _part(1.7, 2.3);
    if (run > 0) {
      for (final f in facets) {
        final path = Path()..addPolygon(f, true);
        for (final m in path.computeMetrics()) {
          final head = m.length * run;
          canvas.drawPath(
            m.extractPath(0, head),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.1
              ..color = sand.withValues(alpha: .75 * rest),
          );
          if (run >= 1) continue;
          final tail = m.extractPath(math.max(0, head - m.length * .22), head);
          for (final (w, a) in const [(9.0, .07), (4.5, .18), (1.8, 1.0)]) {
            canvas.drawPath(
              tail,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeCap = StrokeCap.round
                ..strokeWidth = w
                ..color = light.withValues(alpha: a),
            );
          }
        }
      }
    }
    // From the upper left to the lower right.
    const order = [0, 1, 3, 2, 4, 5];
    for (var i = 0; i < order.length; i++) {
      final from = 1.15 + i * .11;
      final k = _part(from, from + .7);
      if (k <= 0) continue;
      final soft = Curves.easeOutCubic.transform(k);
      final path = _bent(
        facets[order[i]],
        stone,
        stone.width * .035 * (1 - soft),
        c.value * 20 + i,
      );
      canvas.drawPath(
        path,
        Paint()..color = Color.lerp(light, sand, soft)!.withValues(alpha: soft),
      );
    }
    final g = _part(2.15, 2.75);
    if (g <= 0 || g >= 1) return;
    final a = math.sin(math.pi * g);
    final tip = facets[2][0];
    final r = stone.width * .13 * a;
    final star = Path()
      ..moveTo(tip.dx, tip.dy - r)
      ..quadraticBezierTo(tip.dx, tip.dy, tip.dx + r, tip.dy)
      ..quadraticBezierTo(tip.dx, tip.dy, tip.dx, tip.dy + r)
      ..quadraticBezierTo(tip.dx, tip.dy, tip.dx - r, tip.dy)
      ..quadraticBezierTo(tip.dx, tip.dy, tip.dx, tip.dy - r)
      ..close();
    canvas.drawPath(star, Paint()..color = light.withValues(alpha: a));
    final out = stone.width * Curves.easeOut.transform(g);
    for (final (dx, dy, s) in const [
      (.16, -.10, 1.7),
      (.20, .05, 1.2),
      (.06, -.18, 1.0),
    ]) {
      canvas.drawCircle(
        tip + Offset(dx, dy) * out,
        s,
        Paint()..color = light.withValues(alpha: a),
      );
    }
  }

  /// A band of light that crosses the stone once.
  void _sheen(Canvas canvas, Path shape, Rect stone, double k, Color light) {
    if (k <= 0 || k >= 1) return;
    final x =
        stone.left -
        stone.width * .5 +
        stone.width * 2 * Curves.easeInOut.transform(k);
    canvas.drawPath(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(x - stone.width * .22, stone.top),
          Offset(x + stone.width * .22, stone.top + stone.width * .18),
          [light.withValues(alpha: 0), light, light.withValues(alpha: 0)],
          [0, .5, 1],
        ),
    );
  }

  void _name(Canvas canvas, Offset at, double width) {
    final k = Curves.easeOutCubic.transform(_part(1.35, 2.15));
    if (k <= 0) return;
    final ink = switch (look) {
      AppLook.light => const Color(0xFF0D1B2A),
      AppLook.dusk => const Color(0xFFF4E7E2),
      AppLook.night => const Color(0xFFE9ECEF),
    };
    final text = TextPainter(
      text: TextSpan(
        text: 'قاعدة البيانات',
        style: TextStyle(
          fontFamily: 'IBM Plex Sans Arabic',
          fontSize: width * .115,
          fontWeight: FontWeight.w500,
          color: ink.withValues(alpha: k),
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    text
      ..paint(canvas, at - Offset(text.width / 2, text.height / 2 - 10 * (1 - k)))
      ..dispose();
  }

  @override
  bool shouldRepaint(_IntroPainter old) =>
      old.look != look || old.dpr != dpr || old.live != live;
}
