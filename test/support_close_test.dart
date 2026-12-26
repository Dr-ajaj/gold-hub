import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/tool_screens_4.dart';
import 'package:gold_hub/src/voice.dart';
import 'package:material_ui/material_ui.dart';

class _FakeMic extends Mic {
  @override
  Future<bool> start() async => true;
  @override
  Future<Uint8List?> stop() async => Uint8List(4);
  @override
  Future<void> cancel() async {}
}

void main() {
  testWidgets('record a voice reply, then close: all gone, one line stays', (t) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: SupportInboxScreen(preview: previewSupport(), mic: _FakeMic())));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('mic')));
    await t.pump(const Duration(seconds: 3));
    await t.tap(find.byKey(const ValueKey('recSend')));
    await t.pumpAndSettle();
    expect(find.text('0:03'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('closeThread')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('closeTitle')), 'السعر لا يتحدث');
    await t.tap(find.byKey(const ValueKey('closeConfirm')));
    await t.pumpAndSettle();
    expect(find.text('0:42'), findsNothing);
    expect(find.textContaining('السعر لا يتحدث'), findsOneWidget);
  });

  testWidgets('a picture waits with its words, the microphone stays; then both go', (t) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // A 1×1 png.
    final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
    await t.pumpWidget(MaterialApp(home: SupportInboxScreen(preview: previewSupport(), mic: _FakeMic(), pick: () async => png)));
    await t.pumpAndSettle();
    final pictures = find.byType(Image).evaluate().length;
    await t.tap(find.byIcon(Icons.photo_outlined).first);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('pendingPhoto')), findsOneWidget);
    expect(find.byKey(const ValueKey('mic')), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'هذه الشاشة');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('mic')), findsOneWidget);

    // A recording sends the waiting picture and words first.
    await t.tap(find.byKey(const ValueKey('mic')));
    await t.pump(const Duration(seconds: 5));
    await t.tap(find.byKey(const ValueKey('recSend')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('pendingPhoto')), findsNothing);
    expect(find.byType(Image).evaluate().length, pictures + 1);
    final words = t.getTopLeft(find.text('هذه الشاشة')).dy, voice = t.getTopLeft(find.text('0:05')).dy;
    expect(words < voice, isTrue);
  });
}
