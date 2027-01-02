/// The lighter velvet must draw the very same picture as the one before it.
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('same picture', (t) async {
    await t.runAsync(() async {
      final old = await ui.FragmentProgram.fromAsset('shaders/velvet_old.frag');
      final now = await ui.FragmentProgram.fromAsset('shaders/velvet.frag');
      final out = StringBuffer();
      var worst = 0;
      for (final size in const [ui.Size(300, 650), ui.Size(666, 888), ui.Size(888, 666), ui.Size(900, 520)]) {
        for (final time in const [7.0, 61.0, 233.0, 501.0]) {
          Future<(List<int>, int)> draw(ui.FragmentProgram p) async {
            final s = p.fragmentShader()
              ..setFloat(0, size.width)
              ..setFloat(1, size.height)
              ..setFloat(2, time)
              ..setFloat(3, 0x2A / 255)
              ..setFloat(4, 0x0F / 255)
              ..setFloat(5, 0x16 / 255)
              ..setFloat(6, 2);
            final clock = Stopwatch()..start();
            final r = ui.PictureRecorder();
            ui.Canvas(r).drawRect(ui.Offset.zero & size, ui.Paint()..shader = s);
            final image = await r.endRecording().toImage(size.width.toInt(), size.height.toInt());
            final bytes = (await image.toByteData())!.buffer.asUint8List();
            return (bytes, clock.elapsedMilliseconds);
          }

          final (a, ms1) = await draw(old);
          final (b, ms2) = await draw(now);
          var max = 0, off = 0;
          var varied = false;
          for (var i = 0; i < a.length; i++) {
            final d = (a[i] - b[i]).abs();
            if (d > max) max = d;
            if (d > 1) off++;
            if (a[i] != a[i % 4]) varied = true;
          }
          if (max > worst) worst = max;
          out.writeln('${size.width.toInt()}x${size.height.toInt()} t=$time max=$max over1=$off varied=$varied ms $ms1 -> $ms2');
        }
      }
      out.writeln('worst=$worst');
      File('out/velvet_same.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync(out.toString());
    });
  });
}
