import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home/widgets.dart' show homeMotion;
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/snow.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/tilt.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  SnowField field([double w = 1180, double h = 820]) =>
      SnowField(random: math.Random(7))..resize(w, h);
  void run(SnowField f, double seconds, [double tilt = 0]) {
    for (var t = 0.0; t < seconds; t += 1 / 30) {
      f.step(1 / 30, tilt);
    }
  }

  double half(SnowField f, {required bool right}) {
    final n = f.heap.length;
    return [
      for (var i = 0; i < n; i++)
        if ((i >= n / 2) == right) f.heap[i],
    ].fold(0.0, (a, b) => a + b);
  }

  test('few flakes, on every size', () {
    for (final (w, h) in const [
      (390.0, 844.0),
      (1180.0, 820.0),
      (2560.0, 1440.0),
    ]) {
      expect(
        field(w, h).flakes.length,
        inInclusiveRange(SnowField.minFlakes, SnowField.maxFlakes),
      );
    }
  });

  test('without a tilt it falls and gathers a little along the bottom', () {
    final f = field();
    run(f, 60);
    expect(f.mass, greaterThan(0));
    expect(half(f, right: true) / half(f, right: false), closeTo(1, .4));
  });

  test('the heap never passes its height, however long it snows', () {
    for (final (w, h) in const [(390.0, 844.0), (1180.0, 820.0)]) {
      final f = field(w, h);
      for (final tilt in const [0.0, .9, -.9, .3, 0.0]) {
        for (var i = 0; i < 20; i++) {
          run(f, 10, tilt);
          expect(f.mass, lessThanOrEqualTo(SnowField.level * w + .01));
          expect(f.heap.reduce(math.max), lessThanOrEqualTo(f.top + .001));
          expect(f.heap.reduce(math.min), greaterThanOrEqualTo(0));
        }
      }
    }
    expect(field(390, 844).top, lessThan(19), reason: 'under the floating bar');
  });

  test('tilted, the heap runs to the lower side and back', () {
    for (final (w, h) in const [(390.0, 844.0), (1180.0, 820.0)]) {
      final f = field(w, h);
      run(f, 300);
      final before = f.mass;
      run(f, 8, .5);
      // One smooth heap, no row of bumps.
      var turns = 0;
      for (var i = 2; i < f.heap.length; i++) {
        final a = f.heap[i - 1] - f.heap[i - 2], b = f.heap[i] - f.heap[i - 1];
        if (a * b < 0 && math.min(a.abs(), b.abs()) > .8) turns++;
      }
      expect(turns, lessThan(4));
      expect(half(f, right: true), greaterThan(half(f, right: false) * 5));
      expect(f.mass, closeTo(before, before * .1), reason: 'moved, not lost');
      run(f, 10, -.5);
      expect(half(f, right: false), greaterThan(half(f, right: true) * 5));
      // Level again: it stays where it ran, only its edge flattens.
      run(f, 5);
      expect(f.heap.reduce(math.max), lessThanOrEqualTo(f.top + .001));
    }
  });

  test('the flakes drift to the lower side', () {
    for (final tilt in const [.4, -.4]) {
      final f = field();
      run(f, 3, tilt);
      final v = f.flakes.map((x) => x.vx).reduce((a, b) => a + b);
      expect(v.sign, tilt.sign);
    }
  });

  test('turned to another size, the snow stays inside', () {
    final f = field();
    run(f, 120, .6);
    f.resize(820, 1180);
    run(f, 1);
    expect(f.mass, lessThanOrEqualTo(SnowField.level * 1180 + .01));
    expect(f.heap.reduce(math.max), lessThanOrEqualTo(f.top + .001));
  });

  test('left is left however the device is turned', () {
    // Upright in portrait, right side lower.
    expect(sideTilt(60, 20, 0), greaterThan(.1));
    expect(sideTilt(60, -20, 0), lessThan(-.1));
    // Landscape, top of the device to the left: its bottom is the right side.
    expect(sideTilt(20, -60, 90), closeTo(.342, .01));
    expect(sideTilt(-20, -60, 90), closeTo(-.342, .01));
    // Landscape, top to the right (iPad says -90, others 270).
    for (final turned in const [-90.0, 270.0]) {
      expect(sideTilt(-20, 60, turned), closeTo(.342, .01));
      expect(sideTilt(20, 60, turned), closeTo(-.342, .01));
    }
    // Upside down.
    expect(sideTilt(-60, -20, 180), greaterThan(.1));
    // Flat on the table, and standing level: nothing.
    expect(sideTilt(0, 0, 90), closeTo(0, .001));
    expect(sideTilt(0, -80, 90), closeTo(0, .001));
  });

  testWidgets('the switch: on at first, kept, touches pass through', (t) async {
    homeMotion = true;
    addTearDown(() => homeMotion = false);
    SharedPreferences.setMockInitialValues({});
    await HubPrefs.load();
    expect(HubPrefs.snow.value, isTrue);
    var allowed = true, taps = 0;
    Widget app() => MaterialApp(
      theme: hubTheme(),
      builder: (_, child) => SnowLayer(allowed: () => allowed, child: child!),
      home: Scaffold(
        body: Column(
          children: [
            const SnowRow(),
            Expanded(
              child: GestureDetector(
                key: const ValueKey('page'),
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
              ),
            ),
          ],
        ),
      ),
    );
    final snow = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is SnowPainter,
    );
    await t.pumpWidget(app());
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 100));
    expect(snow, findsOneWidget);
    await t.tap(find.byKey(const ValueKey('page')));
    expect(taps, 1);
    // Hidden app: at rest.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isFalse);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(snow, findsOneWidget);
    // Off, and it stays off.
    await t.tap(find.byKey(const ValueKey('snow')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(snow, findsNothing);
    await HubPrefs.load();
    expect(HubPrefs.snow.value, isFalse);
    await HubPrefs.setSnow(true);
    await t.pump();
    expect(snow, findsOneWidget);
    // An employee has none.
    allowed = false;
    await t.pumpWidget(app());
    await t.pump();
    await t.pump();
    expect(snow, findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
