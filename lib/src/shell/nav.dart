import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../raised.dart';
import '../theme.dart';
import 'sections.dart';

/// Count badge (red) on a navigation item.
class _Badge extends StatelessWidget {
  const _Badge(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => Container(
    height: 15,
    constraints: BoxConstraints(minWidth: 15),
    padding: EdgeInsets.symmetric(horizontal: 4),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: HubColors.danger,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      n > 99 ? '99+' : '$n',
      style: TextStyle(
        fontSize: 10,
        height: 1.1,
        color: HubColors.dark ? Colors.white : HubColors.bg,
        fontFeatures: tabular,
      ),
    ),
  );
}

Widget _item(
  int i,
  HubPage page, {
  required bool on,
  required int? badge,
  required VoidCallback onTap,
  required double width,
  required double height,
  required Color activeBg,
  double iconSize = 19,
  bool flash = true,
}) {
  final fg = on ? HubColors.text : HubColors.label;
  return Material(
    color: on ? activeBg : Colors.transparent,
    borderRadius: BorderRadius.circular(999),
    child: InkWell(
      key: ValueKey('nav_$i'),
      // The bar marks a press by its flowing mark alone.
      splashFactory: flash ? null : NoSplash.splashFactory,
      overlayColor: flash ? null : WidgetStatePropertyAll(Colors.transparent),
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(page.icon, size: iconSize, color: fg),
                  SizedBox(height: 1),
                  Text(
                    page.title,
                    maxLines: 1,
                    style: TextStyle(fontSize: 11, height: 1.15, color: fg),
                  ),
                ],
              ),
            ),
            if (badge != null && badge > 0)
              Positioned(top: 3, left: width / 2 - 20, child: _Badge(badge)),
          ],
        ),
      ),
    ),
  );
}

/// Phone: compact floating oval bar of the 4 pages, centred above the
/// bottom edge (the preview's `.nav`: 4×62 px buttons, 4 px padding). The mark
/// of the open page flows like water from button to button, and a finger held
/// on the bar and slid along it opens the pages as it passes them.
class FloatingNav extends StatefulWidget {
  const FloatingNav({
    super.key,
    required this.index,
    required this.onTap,
    this.badges = const {},
    this.pages = hubPages,
  });
  final int index;
  final ValueChanged<int> onTap;
  final Map<int, int> badges;
  final List<HubPage> pages;

  static const itemWidth = 62.0, itemHeight = 44.0, gap = 2.0, pad = 4.0;

  @override
  State<FloatingNav> createState() => _FloatingNavState();
}

/// One end of the mark, on a spring: places are counted in buttons.
class _End {
  _End(this.at, this.stiffness, this.damping);
  double at, speed = 0;
  final double stiffness, damping;

  void step(double to, double dt) {
    speed += (stiffness * (to - at) - damping * speed) * dt;
    at += speed * dt;
  }

  bool rests(double to) => (to - at).abs() < .002 && speed.abs() < .03;

  void put(double to) {
    at = to;
    speed = 0;
  }
}

/// Where the two ends of the mark are. The quick one leads and the slow one
/// follows, so the mark stretches between the buttons and then gathers itself.
class _Flow extends ChangeNotifier {
  _Flow(double at) : lead = _End(at, 520, 34), tail = _End(at, 190, 23);
  final _End lead, tail;

  /// Seconds the wave has been running.
  double time = 0;

  void changed() => notifyListeners();
}

class _FloatingNavState extends State<FloatingNav>
    with SingleTickerProviderStateMixin {
  late final _flow = _Flow(widget.index.toDouble());
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  /// Where the finger is, while it slides along the bar.
  double? _finger;

  /// The page the slide has opened last.
  int _opened = 0;

  double get _to => _finger ?? widget.index.toDouble();

  void _run() {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _flow.lead.put(_to);
      _flow.tail.put(_to);
      _flow.changed();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    var left = ((now - _last).inMicroseconds / 1e6).clamp(0.0, .05);
    _last = now;
    _flow.time += left;
    final to = _to;
    while (left > 0) {
      final dt = left < 1 / 240 ? left : 1 / 240;
      _flow.lead.step(to, dt);
      _flow.tail.step(to, dt);
      left -= dt;
    }
    if (_finger == null && _flow.lead.rests(to) && _flow.tail.rests(to)) {
      _flow.lead.put(to);
      _flow.tail.put(to);
      _ticker.stop();
    }
    _flow.changed();
  }

  void _slide(Offset p) {
    const step = FloatingNav.itemWidth + FloatingNav.gap;
    final n = widget.pages.length;
    var x = p.dx - FloatingNav.pad;
    // Arabic: the first page is on the right.
    if (Directionality.of(context) == TextDirection.rtl) {
      x = n * step - FloatingNav.gap - x;
    }
    final at = ((x - FloatingNav.itemWidth / 2) / step).clamp(0.0, n - 1.0);
    _finger = at;
    _run();
    // A little past the middle between two, so that it does not flicker.
    if ((at - _opened).abs() > .55) {
      _opened = at.round();
      widget.onTap(_opened);
    }
  }

  void _letGo() {
    _finger = null;
    _run();
  }

  @override
  void didUpdateWidget(FloatingNav old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _run();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onHorizontalDragStart: (d) {
      _opened = widget.index;
      _slide(d.localPosition);
    },
    onHorizontalDragUpdate: (d) => _slide(d.localPosition),
    onHorizontalDragEnd: (_) => _letGo(),
    onHorizontalDragCancel: _letGo,
    child: Container(
      key: ValueKey('floatingNav'),
      padding: EdgeInsets.all(FloatingNav.pad),
      decoration: RaisedBox(radius: 999, high: true, glass: true),
      child: CustomPaint(
        key: ValueKey('navMark'),
        painter: _MarkPainter(
          _flow,
          color: HubColors.bg,
          rtl: Directionality.of(context) == TextDirection.rtl,
          count: widget.pages.length,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.pages.length; i++) ...[
              if (i > 0) SizedBox(width: FloatingNav.gap),
              _item(
                i,
                widget.pages[i],
                on: i == widget.index,
                badge: widget.badges[i],
                onTap: () => widget.onTap(i),
                width: FloatingNav.itemWidth,
                height: FloatingNav.itemHeight,
                activeBg: Colors.transparent,
                flash: false,
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// The mark behind the open page: an oval at rest; on the way it stretches,
/// thins and ripples.
class _MarkPainter extends CustomPainter {
  _MarkPainter(
    this.flow, {
    required this.color,
    required this.rtl,
    required this.count,
  }) : super(repaint: flow);
  final _Flow flow;
  final Color color;
  final bool rtl;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    const w = FloatingNav.itemWidth, step = w + FloatingNav.gap;
    final a = flow.lead.at, b = flow.tail.at;
    var left = math.min(a, b) * step;
    var right = math.max(a, b) * step + w;
    if (rtl) (left, right) = (size.width - right, size.width - left);
    // A spring may pass the end by a hair: the bar's edge holds it.
    left = math.max(left, -1.5);
    right = math.min(right, size.width + 1.5);
    final paint = Paint()..color = color;
    final half = size.height / 2;
    final stretch = math.min((a - b).abs(), 1.0);
    if (stretch < .004) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          left,
          0,
          right,
          size.height,
          Radius.circular(half),
        ),
        paint,
      );
      return;
    }
    final long = right - left;
    final round = math.min(half, long / 2);
    const steps = 56;
    final top = <Offset>[], bottom = <Offset>[];
    for (var i = 0; i <= steps; i++) {
      // Closer together at the two ends, where the outline turns.
      final u = (1 - math.cos(math.pi * i / steps)) / 2;
      final x = left + long * u;
      final edge = math.min(x - left, right - x);
      final cap = edge >= round
          ? 1.0
          : math.sqrt(math.max(0, 1 - math.pow(1 - edge / round, 2)));
      final middle = math.sin(math.pi * u);
      final thick = (half - 6 * stretch * middle) * cap;
      final wave =
          3.4 *
          stretch *
          middle *
          math.sin(x / 11 - flow.time * 22 * (a >= b ? 1 : -1) * (rtl ? -1 : 1));
      top.add(Offset(x, half + wave - thick));
      bottom.add(Offset(x, half + wave + thick));
    }
    canvas.drawPath(
      Path()..addPolygon([...top, ...bottom.reversed], true),
      paint,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.color != color || old.rtl != rtl || old.count != count;
}

/// Wide screens and landscape: a narrow rail on the start side (right in
/// Arabic) with the same 4 pages.
class SideRail extends StatelessWidget {
  const SideRail({
    super.key,
    required this.index,
    required this.onTap,
    this.badges = const {},
    this.pages = hubPages,
  });
  final int index;
  final ValueChanged<int> onTap;
  final Map<int, int> badges;
  final List<HubPage> pages;

  @override
  Widget build(BuildContext context) => Container(
    key: ValueKey('sideRail'),
    width: 78,
    decoration: BoxDecoration(
      color: HubColors.card,
      border: BorderDirectional(end: BorderSide(color: HubColors.edge)),
    ),
    child: SafeArea(
      right: false,
      left: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: HubColors.sand,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                'ق',
                style: TextStyle(
                  color: HubColors.onSand,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            SizedBox(height: 18),
            for (var i = 0; i < pages.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: _item(
                  i,
                  pages[i],
                  on: i == index,
                  badge: badges[i],
                  onTap: () => onTap(i),
                  width: 62,
                  height: 52,
                  activeBg: HubColors.card2,
                  iconSize: 20,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
