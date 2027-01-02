import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/backdrop.dart';
import 'package:gold_hub/src/home/widgets.dart' show homeMotion;
import 'package:gold_hub/src/raised.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/velvet.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final velvet = Velvet.instance;

  Future<ByteData> drawn(double seconds, Size size) async {
    final p = await ui.FragmentProgram.fromAsset('shaders/velvet.frag');
    final s = p.fragmentShader();
    for (final (i, v) in [
      size.width,
      size.height,
      seconds,
      0x2A / 255,
      0x0F / 255,
      0x16 / 255,
      1.0,
    ].indexed) {
      s.setFloat(i, v);
    }
    final r = ui.PictureRecorder();
    Canvas(r).drawRect(Offset.zero & size, Paint()..shader = s);
    final image = await r.endRecording().toImage(
      size.width.round(),
      size.height.round(),
    );
    return (await image.toByteData())!;
  }

  int apart(ByteData a, ByteData b) {
    var most = 0;
    for (var i = 0; i < a.lengthInBytes; i++) {
      final d = (a.getUint8(i) - b.getUint8(i)).abs();
      if (d > most) most = d;
    }
    return most;
  }

  testWidgets('the cloth is drawn, moves, and starts over without a jump', (
    t,
  ) async {
    await t.runAsync(() async {
      const size = Size(144, 100);
      final a = await drawn(7, size);
      expect(Velvet.looksDrawn(a), isTrue);
      expect(apart(a, await drawn(10, size)), greaterThan(20));
      expect(apart(a, await drawn(7 + Velvet.round, size)), lessThan(6));
    });
    expect(Velvet.looksDrawn(ByteData(64 * 4)), isFalse);
  });

  testWidgets('words outside the boxes stay readable on the cloth', (t) async {
    addTearDown(() => HubColors.at(2));
    HubColors.at(1);
    await t.runAsync(() async {
      for (final size in const [Size(236, 164), Size(78, 169)]) {
        for (final at in const [0.0, 7.0, 60.0, 300.0]) {
          final b = await drawn(at, size);
          final light = [
            for (var i = 0; i < b.lengthInBytes; i += 4)
              Color.fromARGB(
                255,
                b.getUint8(i),
                b.getUint8(i + 1),
                b.getUint8(i + 2),
              ).computeLuminance(),
          ]..sort();
          final brightest = light[(light.length * .995).floor()] + .05;
          double against(Color c) => (c.computeLuminance() + .05) / brightest;
          expect(against(HubColors.text), greaterThan(5.5));
          expect(against(HubColors.label), greaterThan(4));
          // Restful: most of the page is nearly black.
          expect(light[light.length ~/ 2], lessThan(.02));
        }
      }
    });
  });

  Widget page({bool calm = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: const Size(800, 600), disableAnimations: calm),
      child: const HubBackdrop(child: SizedBox.expand()),
    ),
  );

  testWidgets('the clock runs only for a live «العصر» on screen', (t) async {
    homeMotion = true;
    addTearDown(() {
      homeMotion = false;
      HubColors.at(2);
    });
    await t.runAsync(velvet.load);
    expect(velvet.failed, isFalse);

    for (final other in const [0.0, 2.0]) {
      HubColors.at(other);
      await t.pumpWidget(page());
      expect(velvet.running, isFalse);
    }

    HubColors.at(1);
    await t.pumpWidget(page(calm: true));
    expect(velvet.running, isFalse);

    await t.pumpWidget(page());
    expect(velvet.running, isTrue);
    final from = velvet.seconds;
    var pictures = 0;
    void count() => pictures++;
    velvet.addListener(count);
    for (var i = 0; i < 120; i++) {
      await t.pump(const Duration(microseconds: 16667));
    }
    velvet.removeListener(count);
    expect(velvet.seconds - from, closeTo(2, .15));
    expect(pictures, inInclusiveRange(115, 121), reason: 'every frame');

    // It goes on moving under a finger.
    final finger = await t.startGesture(const Offset(400, 300));
    final held = velvet.seconds;
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(microseconds: 16667));
    }
    expect(velvet.seconds, greaterThan(held));
    await finger.up();

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(velvet.running, isTrue);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(velvet.running, isFalse);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(velvet.running, isTrue);

    await t.pumpWidget(const SizedBox());
    expect(velvet.running, isFalse);
  });

  testWidgets('a raised box takes no room and only its picture leans', (
    t,
  ) async {
    homeMotion = true;
    addTearDown(() => homeMotion = false);
    Widget box({bool calm = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: calm),
        child: Center(
          child: Lifted(
            child: Container(
              key: const ValueKey('box'),
              decoration: RaisedBox(),
              child: const SizedBox(width: 300, height: 120),
            ),
          ),
        ),
      ),
    );
    Matrix4 lean() => t
        .widget<Transform>(
          find.descendant(
            of: find.byType(Lifted),
            matching: find.byType(Transform),
          ),
        )
        .transform;
    final at = find.byKey(const ValueKey('box'));

    await t.pumpWidget(box());
    await t.pump(const Duration(milliseconds: 16));
    expect(lean(), isNot(Matrix4.identity()), reason: 'settles in');
    expect(t.getSize(at), const Size(302, 122));
    await t.pumpAndSettle();
    expect(lean(), Matrix4.identity());

    final finger = await t.startGesture(
      t.getTopLeft(at) + const Offset(20, 20),
    );
    await t.pumpAndSettle();
    expect(lean(), isNot(Matrix4.identity()));
    expect(t.getSize(at), const Size(302, 122));
    await finger.up();
    await t.pumpAndSettle();
    expect(lean(), Matrix4.identity());

    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(box(calm: true));
    await t.startGesture(t.getCenter(at));
    await t.pump(const Duration(milliseconds: 100));
    expect(lean(), Matrix4.identity());
  });

  test('boxes in «ليلي» are nearly the black of the page', () {
    addTearDown(() => HubColors.at(2));
    HubColors.at(2);
    final b = RaisedBox();
    expect(b.faceTop.computeLuminance(), inExclusiveRange(0, .005));
    expect(
      b.faceBottom.computeLuminance(),
      lessThan(b.faceTop.computeLuminance()),
    );
    expect(
      b.frameTop.computeLuminance(),
      greaterThan(b.frameBottom.computeLuminance()),
    );
  });

  test('drawn a size smaller only while a page scrolls', () {
    expect(Velvet.stretch(2), closeTo(2 / 1.3, 1e-9));
    expect(Velvet.stretch(2, scrolling: true), 2);
    expect(Velvet.stretch(1, scrolling: true), 1);
    expect(velvet.scrolling, isFalse);
  });
}
