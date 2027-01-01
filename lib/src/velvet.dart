import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// The living cloth of «العصر» (shaders/velvet.frag): its shader, its clock
/// and how it is laid on a page. One for the whole app, so every open page
/// shows the same cloth at the same moment.
///
/// A page that shows it live listens to it, and only then does the clock run:
/// about 20 pictures a second, together with the snow's own when it falls.
/// Nothing runs in the other looks, or while the app is hidden. The shader
/// draws each of those pictures once and keeps it: every frame in between (a
/// scroll at 120 a second) only lays that picture down. While a finger is on
/// the screen the cloth holds still, so the whole chip is the finger's.
class Velvet extends ChangeNotifier with WidgetsBindingObserver {
  Velvet._();
  static final instance = Velvet._();

  /// Told when the shader is there, also for pages that keep the cloth still.
  final ready = ValueNotifier<bool>(false);

  /// It could not be had, or this device draws without its graphics chip: the
  /// page shows the plain drawn folds instead.
  bool get failed => _failed;
  bool _failed = false;

  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  Future<void>? _loading;

  /// Every speed in the shader is a multiple of .01: after 200 pi seconds all
  /// of them are back where they were.
  static const round = 200 * math.pi;

  /// The first picture, and the one that stays when nothing may move.
  static const startAt = 7.0;

  double _seconds = startAt;
  double get seconds => _seconds;

  /// 0 .. 1: the cloth comes up softly over the page's colour.
  double _shown = 0;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final p = await ui.FragmentProgram.fromAsset('shaders/velvet.frag');
      if (kIsWeb && !await _drawsWell(p)) throw StateError('slow');
      _program = p;
      _shader = p.fragmentShader();
      ready.value = true;
      _check();
    } catch (_) {
      _failed = true;
      ready.value = true;
    }
  }

  /// The cloth as last drawn, for each size of page: when, and the picture.
  final _drawn = <(int, int, int), (double, ui.Image)>{};

  /// How often the shader has drawn (for the tests).
  @visibleForTesting
  int draws = 0;

  ui.Image _picture(
    ui.FragmentShader shader,
    Size small,
    double time,
    Color ground,
    double dpr,
  ) {
    final w = (small.width * dpr).ceil(), h = (small.height * dpr).ceil();
    final key = (w, h, ground.toARGB32());
    final had = _drawn[key];
    if (had != null && had.$1 == time) return had.$2;
    _set(shader, small, time, ground, dpr);
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..scale(w / small.width, h / small.height)
      ..drawRect((Offset.zero & small).inflate(2), Paint()..shader = shader);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(w, h);
    picture.dispose();
    draws++;
    _drawn.remove(key)?.$2.dispose();
    // A page and the shorter one opened above the bar: a few sizes are enough.
    while (_drawn.length >= 3) {
      _drawn.remove(_drawn.keys.first)?.$2.dispose();
    }
    _drawn[key] = (time, image);
    return image;
  }

  /// A tiny trial in this very browser. Without a graphics chip one page would
  /// take seconds; a shader the browser refuses leaves the picture empty.
  static Future<bool> _drawsWell(ui.FragmentProgram p) async {
    const side = 64;
    final shader = p.fragmentShader();
    _set(shader, const Size(64, 64), startAt, const Color(0xFF2A0F16), 1);
    Future<(int, ByteData?)> once() async {
      final clock = Stopwatch()..start();
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
          .drawRect(Offset.zero & const Size(64, 64), Paint()..shader = shader);
      final picture = recorder.endRecording();
      final image = picture.toImageSync(side, side);
      final bytes = await image.toByteData();
      image.dispose();
      picture.dispose();
      return (clock.elapsedMilliseconds, bytes);
    }

    try {
      final (_, bytes) = await once();
      if (bytes == null || !looksDrawn(bytes)) return false;
      final a = (await once()).$1, b = (await once()).$1;
      return math.min(a, b) < 40;
    } finally {
      shader.dispose();
    }
  }

  /// Solid, and not one flat colour.
  @visibleForTesting
  static bool looksDrawn(ByteData rgba) {
    final first = rgba.getUint32(0);
    var varied = false;
    for (var i = 0; i < rgba.lengthInBytes; i += 4) {
      if (rgba.getUint8(i + 3) != 255) return false;
      varied |= rgba.getUint32(i) != first;
    }
    return varied;
  }

  static void _set(
    ui.FragmentShader s,
    Size size,
    double time,
    Color ground,
    double dots,
  ) => s
    ..setFloat(0, size.width)
    ..setFloat(1, size.height)
    ..setFloat(2, time)
    ..setFloat(3, ground.r)
    ..setFloat(4, ground.g)
    ..setFloat(5, ground.b)
    ..setFloat(6, dots);

  /// How far the drawn cloth is stretched: 1.3 dots a point are enough for
  /// soft cloth, so a sharp screen costs little more than a plain one.
  @visibleForTesting
  static double stretch(double dpr) => math.max(1, dpr / 1.3);

  /// Lays the cloth over [box] of a page; false = not there (yet). [live] says
  /// whether it moves, [show] how much of it is seen (the looks blending).
  bool paint(
    Canvas canvas,
    Size size, {
    required Color ground,
    required double show,
    required double dpr,
    required bool live,
  }) {
    final shader = _shader;
    if (shader == null) {
      unawaited(load());
      return false;
    }
    final seen = show * (live ? Curves.easeOut.transform(_shown) : 1);
    if (seen <= 0) return true;
    final small = size / stretch(dpr);
    final image = _picture(
      shader,
      small,
      live ? _seconds : startAt,
      ground,
      dpr,
    );
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(0, 0, 0, seen),
    );
    return true;
  }

  // ------------------------------------------------------------------ clock

  Timer? _rest;
  int? _frame;
  Duration? _last;
  bool _hidden = false;

  @visibleForTesting
  bool get running => _rest != null || _frame != null;

  /// Fingers on the screen, and the time since the last one left it.
  final _fingers = <int>{};
  final _since = Stopwatch();

  /// A fling goes on a moment after the finger has left.
  static const _after = Duration(milliseconds: 600);

  bool get _busy =>
      _fingers.isNotEmpty || (_since.isRunning && _since.elapsed < _after);

  void _touch(PointerEvent e) {
    if (e is PointerDownEvent) {
      _fingers.add(e.pointer);
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      if (_fingers.remove(e.pointer)) {
        _since
          ..reset()
          ..start();
      }
    }
  }

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) {
      WidgetsBinding.instance.addObserver(this);
      GestureBinding.instance.pointerRouter.addGlobalRoute(_touch);
    }
    super.addListener(listener);
    _check();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (hasListeners) return;
    WidgetsBinding.instance.removeObserver(this);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touch);
    _fingers.clear();
    _check();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _hidden = switch (state) {
      AppLifecycleState.resumed || AppLifecycleState.inactive => false,
      _ => true,
    };
    _check();
  }

  void _check() {
    final on = hasListeners && !_hidden && _program != null;
    if (on == running) return;
    if (on) {
      _last = null;
      _wait(const Duration(milliseconds: 34));
    } else {
      _rest?.cancel();
      _rest = null;
      if (_frame case final f?) {
        SchedulerBinding.instance.cancelFrameCallbackWithId(f);
      }
      _frame = null;
    }
  }

  void _wait(Duration d) {
    _rest?.cancel();
    _rest = Timer(d, () {
      _rest = null;
      _frame = SchedulerBinding.instance.scheduleFrameCallback((now) {
        _frame = null;
        _step(now);
        _wait(const Duration(milliseconds: 34));
      });
    });
  }

  /// The snow draws at [now] anyway: the cloth moves with that same picture
  /// and keeps its own clock quiet.
  void ride(Duration now) {
    if (!running) return;
    if (_frame case final f?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(f);
      _frame = null;
    }
    _step(now);
    _wait(const Duration(milliseconds: 120));
  }

  void _step(Duration now) {
    // Held while a finger works; the first coming up of the cloth is let be.
    if (_busy && _shown >= 1) {
      _last = null;
      return;
    }
    final dt = _last == null
        ? 0.0
        : ((now - _last!).inMicroseconds / 1e6).clamp(0.0, .15);
    _last = now;
    _seconds = (_seconds + dt) % round;
    _shown = math.min(1, _shown + dt / .8);
    notifyListeners();
  }
}
