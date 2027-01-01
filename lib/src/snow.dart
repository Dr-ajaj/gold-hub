import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'home/widgets.dart' show homeMotion;
import 'home_screen.dart' show hubWide;
import 'hub_prefs.dart';
import 'shell/ui.dart';
import 'theme.dart';
import 'tilt.dart';
import 'velvet.dart';

/// One flake. [depth] 0 = far (small, slow, faint), 1 = near.
class Flake {
  double x = 0, y = 0, vx = 0, vy = 0, depth = 0, sway = 0;
  double get radius => .8 + depth * 1.3;
}

/// The snow itself, without a screen: flakes that fall and drift to the lower
/// side, and the low heap they leave along the bottom, which runs to that side
/// too. Lengths are page points, times are seconds.
class SnowField {
  SnowField({math.Random? random}) : _random = random ?? math.Random();
  final math.Random _random;

  double width = 0, height = 0;
  final flakes = <Flake>[];

  /// Height of the heap at evenly spaced places, left to right.
  Float64List heap = Float64List(0);

  /// -1 = the left side is straight down, 1 = the right one. Follows [step].
  double tilt = 0;
  double _time = 0;

  static const minFlakes = 40, maxFlakes = 80;

  /// The heap grows to [level] when it lies flat. Pushed to one side it may
  /// reach [top] there: under the floating bar on a phone.
  static const level = 7.0;
  double get top => width < 700 ? 17 : 26;

  /// Below this slope the heap lies still.
  static const _grip = .10;

  double get _cell => width / heap.length;
  double get mass => heap.fold(0.0, (a, b) => a + b) * _cell;

  void resize(double w, double h) {
    if (w <= 0 || h <= 0 || (w == width && h == height)) return;
    final first = width == 0;
    final sx = first ? 1.0 : w / width, sy = first ? 1.0 : h / height;
    for (final f in flakes) {
      f
        ..x *= sx
        ..y *= sy;
    }
    width = w;
    height = h;
    final cells = (w / 14).round().clamp(24, 90);
    final old = heap;
    heap = Float64List(cells);
    if (old.isNotEmpty) {
      for (var i = 0; i < cells; i++) {
        heap[i] = math.min(top, old[i * old.length ~/ cells]);
      }
    }
    final count = (w * h / 13000).round().clamp(minFlakes, maxFlakes);
    while (flakes.length > count) {
      flakes.removeLast();
    }
    while (flakes.length < count) {
      // The first ones come in one after the other from above.
      flakes.add(_renew(Flake())..y = h * (.35 - 1.35 * _random.nextDouble()));
    }
  }

  Flake _renew(Flake f) {
    f
      ..depth = _random.nextDouble()
      ..sway = _random.nextDouble() * math.pi * 2
      ..vx = 0
      ..vy = 0
      ..x = _random.nextDouble() * width
      ..y = -4;
    // Tilted, they also come in over the higher side.
    if (_random.nextDouble() < tilt.abs() * 1.1) {
      f
        ..x = tilt > 0 ? -4 : width + 4
        ..y = _random.nextDouble() * height * .8;
    }
    return f;
  }

  void step(double dt, double toTilt) {
    if (width == 0) return;
    dt = dt.clamp(0.0, .05);
    _time += dt;
    final want = toTilt.abs() < .035 ? 0.0 : toTilt.clamp(-1.0, 1.0);
    tilt += (want - tilt) * math.min(1, dt * 5);
    for (final f in flakes) {
      _fall(f, dt);
    }
    for (var i = 0; i < 2; i++) {
      _run(dt / 2);
    }
  }

  void _fall(Flake f, double dt) {
    final near = .55 + f.depth * .45;
    final drift =
        tilt * 330 * near +
        7 * math.sin(_time * .55 + f.sway) * (1 - f.depth * .4);
    // At the lower wall it slides down along it.
    final wall = 2 + f.sway * 2.5;
    final atWall = tilt > 0 ? f.x >= width - wall : tilt < 0 && f.x <= wall;
    final down = 36 * near * (atWall ? 2.2 : 1);
    final ease = math.min(1.0, dt * 3);
    f
      ..vx += (drift - f.vx) * ease
      ..vy += (down - f.vy) * ease
      ..x += f.vx * dt
      ..y += f.vy * dt;
    if (tilt.abs() > .03) {
      if (tilt > 0 && f.x > width - wall) f.x = width - wall;
      if (tilt < 0 && f.x < wall) f.x = wall;
    } else {
      if (f.x < -6) f.x = width + 5;
      if (f.x > width + 6) f.x = -5;
    }
    if (f.y < 0) return;
    final i = (f.x / _cell).floor().clamp(0, heap.length - 1);
    if (f.y + f.radius < height - heap[i]) return;
    _land(i);
    _renew(f);
  }

  /// A flake becomes a little snow around its place, while there is room.
  void _land(int at) {
    final room = level * width - mass;
    if (room <= 0) return;
    final add = math.min(room, level * width / 260) / _cell;
    for (final (d, part) in const [(-1, .25), (0, .5), (1, .25)]) {
      final i = (at + d).clamp(0, heap.length - 1);
      heap[i] = math.min(top, heap[i] + add * part);
    }
  }

  /// The heap runs down: to the lower side, and off its own bumps.
  void _run(double dt) {
    final n = heap.length;
    final cell = _cell;
    final flow = Float64List(n + 1);
    for (var i = 0; i < n - 1; i++) {
      final pull = tilt * 1.1 - (heap[i + 1] - heap[i]) / cell;
      if (pull.abs() <= _grip) continue;
      final speed = (pull.abs() - _grip) * 1000;
      final share = math.min(.45, speed * dt / cell);
      // The fuller the next place, the less goes there.
      flow[i + 1] = pull > 0
          ? heap[i] * share * (1 - heap[i + 1] / top)
          : -heap[i + 1] * share * (1 - heap[i] / top);
      // Where it runs, it also evens out.
      flow[i + 1] += (heap[i] - heap[i + 1]) * share * .2;
    }
    for (var i = 1; i < n; i++) {
      final from = flow[i] > 0 ? i - 1 : i, to = flow[i] > 0 ? i : i - 1;
      // No higher than the top, whatever comes from both sides.
      final room = math.max(0.0, top - heap[to]);
      final moved = math.min(math.min(flow[i].abs(), heap[from]), room);
      if (flow[i] > 0) {
        heap[i - 1] -= moved;
        heap[i] += moved;
      } else {
        heap[i] -= moved;
        heap[i - 1] += moved;
      }
    }
  }
}

/// «الثلج» over the whole app. Touches pass through it; it rests while the app
/// is hidden or the switch is off.
class SnowLayer extends StatefulWidget {
  const SnowLayer({super.key, required this.child, required this.allowed});
  final Widget child;

  /// Asked all the time: false (not signed in, an employee) = no snow.
  final bool Function() allowed;

  @override
  State<SnowLayer> createState() => _SnowLayerState();
}

class _SnowLayerState extends State<SnowLayer> with WidgetsBindingObserver {
  final _field = SnowField();
  final _moved = Ping();

  /// The way from one drawing to the next: a short rest, then the next frame.
  /// About 30 a second, half the work of a Ticker for flakes this slow.
  Timer? _rest;
  int? _frame;
  Duration? _last;

  bool _hidden = false, _offer = false;
  Timer? _offerTimer;

  bool get _on =>
      homeMotion && !_hidden && HubPrefs.snow.value && widget.allowed();
  bool get _running => _rest != null || _frame != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HubPrefs.snow.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didUpdateWidget(SnowLayer old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    _hidden = switch (s) {
      AppLifecycleState.resumed || AppLifecycleState.inactive => false,
      _ => true,
    };
    _check();
  }

  void _check() {
    if (!mounted || _on == _running) return;
    if (_on) {
      _last = null;
      Tilt.start();
      _wait();
      _offerSoon();
    } else {
      _stop();
    }
    setState(() {});
  }

  void _stop() {
    _rest?.cancel();
    _rest = null;
    if (_frame case final f?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(f);
    }
    _frame = null;
    _offerTimer?.cancel();
    _offer = false;
    Tilt.stop();
  }

  void _wait() => _rest = Timer(const Duration(milliseconds: 26), () {
    _rest = null;
    _frame = SchedulerBinding.instance.scheduleFrameCallback(_draw);
  });

  void _draw(Duration now) {
    _frame = null;
    if (!mounted) return;
    if (!_on) {
      _stop();
      return setState(() {});
    }
    final dt = _last == null ? 0.0 : (now - _last!).inMicroseconds / 1e6;
    _last = now;
    _field.step(dt, Tilt.side ?? 0);
    _moved.ping();
    Velvet.instance.ride(now); // one picture for both
    _wait();
  }

  /// iPad / iPhone: the tilt needs one tap. Offered for a moment, until it is
  /// allowed, refused or closed; later from the settings.
  void _offerSoon() {
    _offerTimer?.cancel();
    _offerTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted || !Tilt.needsTap || !HubPrefs.offerTilt) return;
      setState(() => _offer = true);
      _offerTimer = Timer(const Duration(seconds: 14), () {
        if (mounted) setState(() => _offer = false);
      });
    });
  }

  Future<void> _answer(bool yes) async {
    final asked = yes ? Tilt.ask() : Future.value(false);
    setState(() => _offer = false);
    await HubPrefs.setOfferTilt(await asked);
    HubPrefs.tiltAnswered.ping();
  }

  @override
  void dispose() {
    _stop();
    HubPrefs.snow.removeListener(_check);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (_running)
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: SnowPainter(_field, HubColors.look, _moved),
              ),
            ),
          ),
        ),
      if (_running && _offer) _offerPill(context),
    ],
  );

  Widget _offerPill(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom:
        MediaQuery.paddingOf(context).bottom +
        (hubWide(context, MediaQuery.sizeOf(context).width) ? 40 : 88),
    child: Center(
      child: Material(
        color: HubColors.card2,
        shape: StadiumBorder(side: BorderSide(color: HubColors.edge)),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 4, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'ليتبع الثلج ميل الجهاز',
                style: TextStyle(fontSize: 13, color: HubColors.text),
              ),
              const SizedBox(width: 6),
              ActText(
                'السماح',
                key: const ValueKey('tiltAllow'),
                onTap: () => _answer(true),
              ),
              InkWell(
                key: const ValueKey('tiltClose'),
                customBorder: const CircleBorder(),
                onTap: () => _answer(false),
                child: Padding(
                  padding: const EdgeInsets.all(9),
                  child: Icon(Icons.close, size: 16, color: HubColors.label),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class SnowPainter extends CustomPainter {
  SnowPainter(this.field, this.look, Listenable moved) : super(repaint: moved);
  final SnowField field;
  final double look;

  @override
  void paint(Canvas canvas, Size size) {
    field.resize(size.width, size.height);
    // White; on the ivory look with a soft blue grey rim, to be seen at all.
    final light = 1 - look.clamp(0.0, 1.0);
    const rim = Color(0xFF8397B0);
    canvas.clipRect(Offset.zero & size);

    const kinds = 3;
    final places = [for (var k = 0; k < kinds; k++) <double>[]];
    for (final f in field.flakes) {
      if (f.y < -4) continue;
      places[(f.depth * kinds).floor().clamp(0, kinds - 1)]
        ..add(f.x)
        ..add(f.y);
    }
    for (var k = 0; k < kinds; k++) {
      final depth = (k + .5) / kinds;
      final at = Float32List.fromList(places[k]);
      void dots(double radius, Color c) => canvas.drawRawPoints(
        ui.PointMode.points,
        at,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2 * radius
          ..color = c,
      );
      final radius = .8 + depth * 1.3;
      if (light > 0) {
        dots(radius + .7, rim.withValues(alpha: (.2 + depth * .16) * light));
      }
      dots(
        radius,
        Colors.white.withValues(
          alpha: ui.lerpDouble(.26 + depth * .28, .9, light),
        ),
      );
    }

    final heap = field.heap;
    if (heap.isEmpty) return;
    final cell = size.width / heap.length, h = size.height;
    // Never quite level, as snow lies.
    double y(int i) =>
        h -
        heap[i.clamp(0, heap.length - 1)] *
            (.88 + .07 * math.sin(i * .45) + .05 * math.sin(i * 1.3 + 1));
    final edge = Path()..moveTo(-cell, y(0));
    for (var i = 0; i < heap.length; i++) {
      final x = (i + .5) * cell;
      edge.quadraticBezierTo(x, y(i), x + cell / 2, (y(i) + y(i + 1)) / 2);
    }
    final body = Path.from(edge)
      ..lineTo(size.width + cell, h + 1)
      ..lineTo(-cell, h + 1)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..color = Color.lerp(
          const Color(0xFFF0F3F7),
          const Color(0xFFFCFCFA),
          light,
        )!.withValues(alpha: .8 + .14 * light),
    );
    if (light > 0) {
      canvas.drawPath(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = rim.withValues(alpha: .4 * light),
      );
    }
  }

  @override
  bool shouldRepaint(SnowPainter old) => old.look != look || old.field != field;
}

/// «الثلج» in the settings, under «الشكل».
class SnowRow extends StatelessWidget {
  const SnowRow({super.key});

  Future<void> _allow(BuildContext context) async {
    final say = ScaffoldMessenger.of(context).showSnackBar;
    final ok = await Tilt.ask();
    await HubPrefs.setOfferTilt(ok);
    HubPrefs.tiltAnswered.ping();
    if (!ok) {
      say(
        const SnackBar(
          content: Text(
            'لم يُسمح بالميل، فيبقى الثلج يتساقط فقط. للسماح لاحقاً: أغلق التطبيق وافتحه ثم حاول مرة أخرى',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([HubPrefs.snow, HubPrefs.tiltAnswered]),
    builder: (context, _) {
      final on = HubPrefs.snow.value, ask = on && Tilt.needsTap;
      return DRow(
        key: const ValueKey('snowRow'),
        title: 'الثلج',
        sub: 'ثلج خفيف فوق الصفحات يتبع ميل الجهاز',
        end: [
          if (ask) ...[
            ActText(
              'السماح بالميل',
              key: const ValueKey('snowTilt'),
              onTap: () => _allow(context),
            ),
            const SizedBox(width: 8),
          ],
          MiniSwitch(
            key: const ValueKey('snow'),
            label: 'الثلج',
            value: on,
            onChanged: (v) {
              // From this very tap: iPad asks its question only inside one.
              if (v && Tilt.needsTap) _allow(context);
              HubPrefs.setSnow(v);
            },
          ),
        ],
      );
    },
  );
}
