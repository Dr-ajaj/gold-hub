import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'home/widgets.dart' show homeMotion;
import 'theme.dart';
import 'velvet.dart';

/// The ground of a page: the look's colour with a very faint star lattice on
/// it (فاتح and ليلي; drawn once into a small picture and then only laid down,
/// so scrolling costs nothing), or the living velvet of «العصر» ([Velvet]).
class HubBackdrop extends StatelessWidget {
  const HubBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    // The moving ground is painted again on every frame: on a layer of its
    // own, so nothing around it is painted again with it.
    child: CustomPaint(
      painter: _GroundPainter(
        HubColors.bg,
        HubColors.look,
        MediaQuery.maybeDevicePixelRatioOf(context) ?? 2,
        live:
            homeMotion &&
            !(MediaQuery.maybeDisableAnimationsOf(context) ?? false),
      ),
      child: RepaintBoundary(child: child),
    ),
  );
}

/// How much of «العصر» is in the colours now.
double _dusk(double look) => 1 - (look - 1).abs().clamp(0.0, 1.0);

class _GroundPainter extends CustomPainter {
  _GroundPainter(this.bg, this.look, this.dpr, {required this.live})
    : super(
        repaint: _dusk(look) == 0
            ? null
            : live
            ? Listenable.merge([Velvet.instance, Velvet.instance.ready])
            : Velvet.instance.ready,
      );
  final Color bg;

  /// False: the cloth hangs still (the device asks for less motion).
  final bool live;

  /// 0 = فاتح, 1 = غروب, 2 = ليلي, between while the colours blend.
  final double look, dpr;

  static const _lightLine = Color(0xFF6B5836), _nightLine = Color(0xFFD9DEE6);
  static const _lightShow = .085, _nightShow = .075;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final box = Offset.zero & size;
    canvas.drawRect(box, Paint()..color = bg);
    final dusk = _dusk(look);
    if (dusk > 0 &&
        !Velvet.instance.paint(
          canvas,
          size,
          ground: bg,
          show: dusk,
          dpr: dpr,
          live: live,
        ) &&
        Velvet.instance.failed) {
      final cloth = _cloth(size.width > size.height);
      canvas.drawImageRect(
        cloth,
        Rect.fromLTWH(0, 0, cloth.width + 0, cloth.height + 0),
        box,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, dusk),
      );
    }
    if (dusk < 1) {
      final night = look > 1;
      final tile = _lattice(night ? _nightLine : _lightLine, dpr);
      final s = _step / tile.width;
      // Even on both sides of the page.
      final m = Matrix4.translationValues(size.width / 2, 0, 0)
        ..multiply(Matrix4.diagonal3Values(s, s, 1));
      canvas.drawRect(
        box,
        Paint()
          ..color = Color.fromRGBO(
            0,
            0,
            0,
            (1 - dusk) * (night ? _nightShow : _lightShow),
          )
          ..shader = ImageShader(
            tile,
            TileMode.repeated,
            TileMode.repeated,
            m.storage,
            filterQuality: FilterQuality.medium,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_GroundPainter old) =>
      old.bg != bg || old.look != look || old.dpr != dpr || old.live != live;
}

// ---------------------------------------------------------------- lattice

/// One tile of the lattice, in page points.
const _step = 168.0;
final _tiles = <(Color, int), ui.Image>{};

ui.Image _lattice(Color c, double dpr) {
  final px = (_step * dpr).round();
  return _tiles[(c, px)] ??= _picture(px, px, (canvas) {
    canvas.scale(px / _step);
    _drawLattice(canvas, c);
  });
}

/// Octagons and squares side by side (4.8.8). From the middle of every side
/// two straps leave at the same angle and run on into the next shape: an
/// eight-pointed star in each octagon, a four-pointed one in each square.
void _drawLattice(Canvas canvas, Color c) {
  final side = _step / (1 + math.sqrt2);
  final path = Path();
  void shape(Offset at, int n, double turn, double angle, int over) {
    final apothem = side / 2 / math.tan(math.pi / n);
    Offset mid(int i) =>
        at + Offset.fromDirection(turn + i * 2 * math.pi / n, apothem);
    for (var i = 0; i < n; i++) {
      final out = turn + i * 2 * math.pi / n;
      for (final hand in const [1, -1]) {
        // The strap from side i meets, on the line between, the one that
        // comes from side i ± over.
        final between = over * math.pi / n;
        final into = math.pi / 2 - angle;
        final length =
            apothem * math.sin(between) / math.cos(into - between).abs();
        final to =
            mid(i) + Offset.fromDirection(out + math.pi + hand * -into, length);
        path
          ..moveTo(mid(i).dx, mid(i).dy)
          ..lineTo(to.dx, to.dy);
      }
    }
  }

  const angle = math.pi * 3 / 8;
  for (final x in const [0.0, 1.0]) {
    for (final y in const [0.0, 1.0]) {
      shape(Offset(x * _step, y * _step), 8, 0, angle, 3);
    }
  }
  shape(const Offset(_step / 2, _step / 2), 4, math.pi / 4, angle, 1);

  // Straps: only their two edges show.
  final box = const Rect.fromLTWH(0, 0, _step, _step);
  Paint strap(double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = w;
  canvas
    ..clipRect(box)
    ..saveLayer(box, Paint())
    ..drawPath(path, strap(5.4)..color = c)
    ..drawPath(path, strap(3.2)..blendMode = BlendMode.clear)
    ..restore();
}

// ---------------------------------------------------------------- cloth
// Only where the velvet can't be drawn (see [Velvet.failed]).

final _cloths = <bool, ui.Image>{};

/// Soft folds that hang across the page. Small: it is stretched over the page
/// and has no fine lines to lose.
ui.Image _cloth(bool wide) => _cloths[wide] ??= _picture(
  wide ? 720 : 405,
  wide ? 495 : 870,
  (canvas) =>
      _drawCloth(canvas, wide ? const Size(720, 495) : const Size(405, 870)),
);

/// Light on the cloth at a place: -1 = deep in a fold, 1 = on its ridge.
double _fold(double x, double y) {
  // The folds lean and wander a little.
  final along = x * .55 + y * .83;
  final across =
      x * .83 -
      y * .55 +
      .10 * math.sin(along * 2.3 + .6) +
      .035 * math.sin(along * 5.1 + 2);
  double ridge(double every, double shift, double sharp) {
    final p = (across / every + shift) % 1.0;
    // A slow rise and a quick fall, as cloth turns over.
    final v = p < .85 ? p / .85 : (1 - p) / .15;
    return math.pow(math.sin(v * math.pi / 2), sharp).toDouble();
  }

  final big = ridge(.62, .18, 2.2);
  final small = ridge(.23, .4 + .3 * math.sin(along * 1.4), 3);
  final fade = .5 + .5 * math.sin(along * 1.7 + across * 1.1 + 4);
  return (big * .75 + small * .45 * fade) * (.55 + .45 * fade) * 1.9 - .5;
}

void _drawCloth(Canvas canvas, Size size) {
  const cols = 180, rows = 180;
  const ground = Color(0xFF2A0F16);
  const ridge = Color(0xFF411822), deep = Color(0xFF1F0A10);
  final unit = math.max(size.width, size.height);
  final places = <Offset>[], colors = <Color>[], order = <int>[];
  for (var r = 0; r <= rows; r++) {
    for (var c = 0; c <= cols; c++) {
      final at = Offset(size.width * c / cols, size.height * r / rows);
      // Plain along the top, where the status bar goes on in the same colour.
      final v =
          _fold(at.dx / unit, at.dy / unit).clamp(-1.0, 1.0) *
          Curves.easeInOut.transform((at.dy / size.height * 9).clamp(0.0, 1.0));
      places.add(at);
      colors.add(Color.lerp(ground, v < 0 ? deep : ridge, v.abs())!);
      if (r == rows || c == cols) continue;
      final i = r * (cols + 1) + c;
      order.addAll([i, i + 1, i + cols + 1, i + 1, i + cols + 2, i + cols + 1]);
    }
  }
  canvas.drawVertices(
    ui.Vertices(VertexMode.triangles, places, colors: colors, indices: order),
    BlendMode.dst,
    Paint(),
  );
}

ui.Image _picture(int w, int h, void Function(Canvas) draw) {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final picture = recorder.endRecording();
  final image = picture.toImageSync(w, h);
  picture.dispose();
  return image;
}
