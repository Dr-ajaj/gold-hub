import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// The living cloth of «العصر» (shaders/velvet.frag): its shader, its clock
/// and how it is laid on a page. One for the whole app, so every open page
/// shows the same cloth at the same moment.
///
/// A page that shows it live listens to it, and only then does the clock run,
/// on every frame of the screen. Nothing runs in the other looks, or while
/// the app is hidden. Never keep it as a picture (`toImageSync`): in a browser
/// that reads it back from the graphics chip every time and stalls the page
/// (0.0.45).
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
  static double stretch(double dpr, {bool scrolling = false}) =>
      math.max(1, dpr / (scrolling ? 1.0 : 1.3));

  /// While a page scrolls, the cloth is drawn a size smaller (about 40% fewer
  /// dots to work out), so that the scroll can have the frame (owner,
  /// 2027-01-02: the highest frame rate comes first). It goes on moving.
  bool get scrolling => _scrollFrames > 0;

  /// Frames left before the full size comes back; a count, so that a page
  /// that goes away in the middle of a scroll leaves nothing behind.
  int _scrollFrames = 0;

  /// For a NotificationListener over the whole app.
  bool onScroll(ScrollNotification n) {
    if (n is ScrollUpdateNotification) _scrollFrames = 8;
    return false;
  }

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
    final s = stretch(dpr, scrolling: scrolling);
    final small = size / s;
    _set(shader, small, live ? _seconds : startAt, ground, dpr);
    final box = Offset.zero & size;
    final cloth = Paint()..shader = shader;
    // Drawn small into a layer that the graphics chip stretches over the page.
    final layer = Paint()..color = Color.fromRGBO(0, 0, 0, seen);
    if (s > 1) {
      layer.imageFilter = ui.ImageFilter.matrix(
        Matrix4.diagonal3Values(s, s, 1).storage,
        filterQuality: FilterQuality.low,
      );
    }
    canvas
      ..save()
      ..clipRect(box)
      ..saveLayer(box, layer)
      ..drawRect((Offset.zero & small).inflate(2), cloth)
      ..restore()
      ..restore();
    return true;
  }

  // ------------------------------------------------------------------ clock

  int? _frame;
  Duration? _last;
  bool _hidden = false;

  @visibleForTesting
  bool get running => _frame != null;

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) WidgetsBinding.instance.addObserver(this);
    super.addListener(listener);
    _check();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (hasListeners) return;
    WidgetsBinding.instance.removeObserver(this);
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

  bool get _wanted => hasListeners && !_hidden && _program != null;

  void _check() {
    if (_wanted == running) return;
    if (_wanted) {
      _last = null;
      _next();
    } else {
      SchedulerBinding.instance.cancelFrameCallbackWithId(_frame!);
      _frame = null;
    }
  }

  /// One step for every picture the screen shows (60, 120, whatever it does).
  void _next() =>
      _frame = SchedulerBinding.instance.scheduleFrameCallback((now) {
        _frame = null;
        _step(now);
        if (_frame == null && _wanted) _next();
      });

  void _step(Duration now) {
    final dt = _last == null
        ? 0.0
        : ((now - _last!).inMicroseconds / 1e6).clamp(0.0, .15);
    _last = now;
    _seconds = (_seconds + dt) % round;
    _shown = math.min(1, _shown + dt / .8);
    if (_scrollFrames > 0) _scrollFrames--;
    notifyListeners();
  }
}
