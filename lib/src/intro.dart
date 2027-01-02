import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'home/widgets.dart' show homeMotion;
import 'hub_prefs.dart';
import 'velvet.dart';

/// The intro over the app as it opens: the hub's diamond comes in, each look
/// its own way, then the app fades in under it. صباح: a wave fills the stone.
/// العصر: lengths of the cloth fly in, wrap round it while it shines, then
/// open out and leave. ليلي: a light draws it.
///
/// Played once per run, and only when the app is freshly opened (see
/// fresh_open.dart). The app is built underneath from the start, so its
/// data loads meanwhile; it is only not painted until the end.
class IntroGate extends StatefulWidget {
  const IntroGate({super.key, required this.child, this.play = true});
  final Widget child;

  /// False in previews and tests: the app opens straight away.
  final bool play;

  /// The name under the stone, in script (picked on 2027-01-02).
  static const name = 'Database';
  static const script = 'Great Vibes';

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
        _cloth(canvas, facets, stone, at);
      case AppLook.night:
        _thread(canvas, facets, stone);
    }
    _name(canvas, at + Offset(0, stone.height / 2 + width * .34), width);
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

  /// العصر: a beige length and a burgundy one of the cloth behind fly in,
  /// wind round the stone while it shines, then open out and leave.
  void _cloth(
    Canvas canvas,
    List<List<Offset>> facets,
    Rect stone,
    Offset at,
  ) {
    final wine = _Ribbon.lay(
      at,
      stone.width,
      head: _part(.22, 2.85),
      time: c.value * _IntroGateState._total,
      lift: .06,
      wide: .6,
      turn: 2.1,
      colors: const [Color(0xFF2E070F), Color(0xFF7A1B2B), Color(0xFFC25A62)],
    );
    final beige = _Ribbon.lay(
      at,
      stone.width,
      head: _part(.08, 2.72),
      time: c.value * _IntroGateState._total,
      lift: -.1,
      wide: 1,
      turn: 0,
      colors: const [Color(0xFF4A2F22), Color(0xFFB09470), Color(0xFFF3E6CC)],
    );
    wine.paint(canvas, front: false);
    beige.paint(canvas, front: false);

    final show = Curves.easeOutCubic.transform(_part(.35, 1.15));
    if (show > 0) {
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..scale(.9 + .1 * show)
        ..translate(-at.dx, -at.dy);
      final shape = _whole(facets);
      canvas.drawPath(
        shape,
        Paint()..color = const Color(0xFFD4C4A8).withValues(alpha: show),
      );
      _sheen(canvas, shape, stone, _part(1.35, 2.05), const Color(0xF2FFFFFF));
      _sheen(canvas, shape, stone, _part(2.1, 2.7), const Color(0x99FFF8EC));
      canvas.restore();
    }

    wine.paint(canvas, front: true);
    beige.paint(canvas, front: true);
    _glint(canvas, facets[2][0], stone.width, _part(1.55, 2.2));
    _glint(canvas, facets[0][0], stone.width * .62, _part(1.9, 2.5));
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
    _glint(canvas, facets[2][0], stone.width, _part(2.15, 2.75));
  }

  /// A four-pointed star and three sparks at [tip], as [g] runs 0 .. 1.
  void _glint(Canvas canvas, Offset tip, double size, double g) {
    const light = Color(0xFFFFF6E4);
    if (g <= 0 || g >= 1) return;
    final a = math.sin(math.pi * g);
    final r = size * .13 * a;
    final star = Path()
      ..moveTo(tip.dx, tip.dy - r)
      ..quadraticBezierTo(tip.dx, tip.dy, tip.dx + r, tip.dy)
      ..quadraticBezierTo(tip.dx, tip.dy, tip.dx, tip.dy + r)
      ..quadraticBezierTo(tip.dx, tip.dy, tip.dx - r, tip.dy)
      ..quadraticBezierTo(tip.dx, tip.dy, tip.dx, tip.dy - r)
      ..close();
    canvas.drawPath(star, Paint()..color = light.withValues(alpha: a));
    final out = size * Curves.easeOut.transform(g);
    for (final (dx, dy, dot) in const [
      (.16, -.10, 1.7),
      (.20, .05, 1.2),
      (.06, -.18, 1.0),
    ]) {
      canvas.drawCircle(
        tip + Offset(dx, dy) * out,
        dot,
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

  /// The name writes itself from the left, then a long stroke stretches out
  /// under it.
  void _name(Canvas canvas, Offset at, double width) {
    final k = Curves.easeInOutSine.transform(_part(1.2, 2.15));
    if (k <= 0) return;
    final ink = switch (look) {
      AppLook.light => const Color(0xFF2F4763),
      AppLook.dusk => const Color(0xFFF1E2C8),
      AppLook.night => const Color(0xFFD4C4A8),
    };
    final text = TextPainter(
      text: TextSpan(
        text: IntroGate.name,
        style: TextStyle(
          fontFamily: IntroGate.script,
          fontSize: width * .42,
          height: 1.2,
          color: ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = text.width, h = text.height;
    final box = Rect.fromCenter(center: at, width: w * 1.6, height: h * 1.4);
    final edge = box.left + box.width * k * 1.15;
    canvas.saveLayer(box, Paint());
    text.paint(canvas, at - Offset(w / 2, h / 2));
    if (k < 1) {
      canvas.drawRect(
        box,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            Offset(edge - box.width * .15, 0),
            Offset(edge, 0),
            const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
          ),
      );
    }
    canvas.restore();
    text.dispose();

    final run = Curves.easeInOutCubic.transform(_part(1.75, 2.55));
    if (run <= 0) return;
    final from = at + Offset(w * .50, h * .22);
    final c1 = at + Offset(w * .18, h * .62);
    final c2 = at + Offset(-w * .24, h * .30);
    final to = at + Offset(-w * .54, h * .50);
    var last = from;
    const steps = 44;
    for (var i = 1; i <= (steps * run).ceil(); i++) {
      final u = math.min(i / steps, run);
      final next = _cubic(from, c1, c2, to, u);
      canvas.drawLine(
        last,
        next,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = .4 + width * .011 * math.sin(math.pi * u)
          ..color = ink,
      );
      last = next;
    }
  }

  @override
  bool shouldRepaint(_IntroPainter old) =>
      old.look != look || old.dpr != dpr || old.live != live;
}

Offset _cubic(Offset a, Offset b, Offset c, Offset d, double t) {
  final m = 1 - t;
  return a * (m * m * m) +
      b * (3 * m * m * t) +
      c * (3 * m * t * t) +
      d * (t * t * t);
}

// ------------------------------------------------------------------- cloth

/// A point of the cloth's path, in widths of the stone: x right, y down, z
/// towards the eye.
typedef _P = ({double x, double y, double z});

_P _add(_P a, _P b, [double k = 1]) =>
    (x: a.x + b.x * k, y: a.y + b.y * k, z: a.z + b.z * k);

_P _unit(_P a) {
  final n = math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z);
  return n == 0 ? a : (x: a.x / n, y: a.y / n, z: a.z / n);
}

_P _cross(_P a, _P b) => (
  x: a.y * b.z - a.z * b.y,
  y: a.z * b.x - a.x * b.z,
  z: a.x * b.y - a.y * b.x,
);

/// The way one length flies: in from the lower left, one and a half times
/// round the stone on a tipped ring, then across its front and up away.
final _way = () {
  _P bezier(_P a, _P b, _P c, _P d, double t) {
    final m = 1 - t;
    var p = (x: 0.0, y: 0.0, z: 0.0);
    p = _add(p, a, m * m * m);
    p = _add(p, b, 3 * m * m * t);
    p = _add(p, c, 3 * m * t * t);
    return _add(p, d, t * t * t);
  }

  _P ring(double u) {
    final a = math.pi + u * math.pi * 3;
    final z = .72 * math.sin(a);
    return (x: .72 * math.cos(a), y: .34 - .68 * u + z * .34, z: z);
  }

  final points = <_P>[
    for (var i = 0; i < 90; i++)
      bezier(
        (x: -3.4, y: 1.7, z: .1),
        (x: -2.0, y: 1.6, z: 1.0),
        (x: -.72, y: .95, z: 1.15),
        ring(0),
        i / 90,
      ),
    for (var i = 0; i < 220; i++) ring(i / 220),
    for (var i = 0; i <= 110; i++)
      bezier(
        ring(1),
        (x: .72, y: -.2, z: .95),
        (x: .55, y: -1.45, z: .7),
        (x: -2.3, y: -2.9, z: .1),
        i / 110,
      ),
  ];
  final along = <double>[0];
  for (var i = 1; i < points.length; i++) {
    final d = _add(points[i], points[i - 1], -1);
    along.add(along.last + math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z));
  }
  return (points: points, along: along, leaves: along[310]);
}();

class _Ribbon {
  _Ribbon._(this._front, this._back);

  /// Triangles (and their two hems) before and behind the stone.
  final ({List<Offset> at, List<Color> colors, List<(Offset, Offset)> hem})
  _front, _back;

  static const _across = 11, _stations = 170;

  /// The part of the length that is in the air when its head is [head]
  /// (0 .. 1) of the way through.
  factory _Ribbon.lay(
    Offset centre,
    double width, {
    required double head,
    required double time,
    required double lift,
    required double wide,
    required double turn,
    required List<Color> colors,
  }) {
    ({List<Offset> at, List<Color> colors, List<(Offset, Offset)> hem})
    layer() => (at: [], colors: [], hem: []);
    final front = layer(), back = layer();
    final all = _way.along.last;
    const long = 7.0;
    final tip = (all + long) * Curves.slowMiddle.transform(head);
    final a = math.max(0.0, tip - long), b = math.min(all, tip);
    if (b - a < .05) return _Ribbon._(front, back);

    var index = 0;
    _P spot(double s) {
      final along = _way.along;
      while (index < along.length - 2 && along[index + 1] < s) {
        index++;
      }
      while (index > 0 && along[index] > s) {
        index--;
      }
      final k = ((s - along[index]) / (along[index + 1] - along[index])).clamp(
        0.0,
        1.0,
      );
      final p = _way.points[index], q = _way.points[index + 1];
      return _add(p, _add(q, p, -1), k);
    }

    final light = _unit((x: -.35, y: -.55, z: .75));
    final rows =
        <({List<Offset> at, List<Color> colors, List<double> deep, double z})>[];
    for (var i = 0; i <= _stations; i++) {
      final s = a + (b - a) * i / _stations;
      final p = spot(s);
      final along = _unit(_add(spot(math.min(all, s + .06)), p, -1));
      final out = _unit((x: p.x, y: 0, z: p.z));
      final tw = .85 * math.sin(s * 1.05 - time * 2.6 + turn) + .2;
      final side = _unit(
        _add((x: 0, y: math.cos(tw), z: 0), out, math.sin(tw)),
      );
      final face = _unit(_cross(along, side));
      // It opens out as it leaves, and both ends come to a point.
      final open = Curves.easeInOut.transform(
        ((s - _way.leaves) / 2.2).clamp(0.0, 1.0),
      );
      final ends = math.min(
        1.0,
        math.min((s - a) / 1.3, (b - s) / .9),
      );
      final span = (.23 + .75 * open) * wide * math.pow(math.max(0, ends), .6);
      final at = <Offset>[];
      final cs = <Color>[];
      final deep = <double>[];
      for (var j = 0; j < _across; j++) {
        final v = j / (_across - 1) * 2 - 1;
        final fold = v * math.pi * 1.9 + s * 2.3 - time * 4 + turn;
        var q = _add(p, side, v * span / 2);
        q = _add(q, face, .14 * span * math.sin(fold));
        q = _add(q, (x: 0, y: 1, z: 0), lift * (1 - open));
        final see = 4 / (4 - q.z);
        deep.add(q.z);
        at.add(centre + Offset(q.x * see, q.y * see) * width);
        final lit = (face.x * light.x + face.y * light.y + face.z * light.z)
            .abs();
        var shade = (.18 + .56 * lit + .24 * math.cos(fold)).clamp(0.0, 1.0);
        // Dimmer the further back, without a step where it passes behind.
        shade *= .85 + .15 * (p.z * 2.2).clamp(-1.0, 1.0);
        final colour = shade < .55
            ? Color.lerp(colors[0], colors[1], shade / .55)!
            : Color.lerp(colors[1], colors[2], (shade - .55) / .45)!;
        cs.add(colour.withValues(alpha: .93));
      }
      rows.add((at: at, colors: cs, deep: deep, z: p.z));
    }
    // The far pieces first, so the cloth folds over itself cleanly.
    final pieces = <({int i, int j, double z})>[
      for (var i = 0; i < _stations; i++)
        for (var j = 0; j < _across - 1; j++)
          (
            i: i,
            j: j,
            z:
                rows[i].deep[j] +
                rows[i].deep[j + 1] +
                rows[i + 1].deep[j] +
                rows[i + 1].deep[j + 1],
          ),
    ]..sort((p, q) => p.z.compareTo(q.z));
    for (final (:i, :j, z: _) in pieces) {
      final r = rows[i], n = rows[i + 1];
      final to = (r.z + n.z) >= 0 ? front : back;
      to.at.addAll([
        r.at[j],
        n.at[j],
        r.at[j + 1],
        r.at[j + 1],
        n.at[j],
        n.at[j + 1],
      ]);
      to.colors.addAll([
        r.colors[j],
        n.colors[j],
        r.colors[j + 1],
        r.colors[j + 1],
        n.colors[j],
        n.colors[j + 1],
      ]);
    }
    for (var i = 0; i < _stations; i++) {
      final r = rows[i], n = rows[i + 1];
      ((r.z + n.z) >= 0 ? front : back).hem
        ..add((r.at.first, n.at.first))
        ..add((r.at.last, n.at.last));
    }
    return _Ribbon._(front, back);
  }

  void paint(Canvas canvas, {required bool front}) {
    final part = front ? _front : _back;
    if (part.at.isEmpty) return;
    final cloth = ui.Vertices(
      ui.VertexMode.triangles,
      part.at,
      colors: part.colors,
    );
    canvas.drawVertices(cloth, BlendMode.dst, Paint());
    cloth.dispose();
    // A fine hem smooths the edges the triangles leave.
    final hem = Paint()
      ..strokeWidth = .9
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x55F6E9D2);
    canvas.drawPoints(ui.PointMode.lines, [
      for (final (a, b) in part.hem) ...[a, b],
    ], hem);
  }
}
