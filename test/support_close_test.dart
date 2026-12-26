import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/chat_kit.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/support_inbox.dart';
import 'package:gold_hub/src/tool_screens_4.dart' show ServerRows;
import 'package:gold_hub/src/voice.dart';
import 'package:material_ui/material_ui.dart';

class _FakeMic extends Mic {
  @override
  Future<bool> start() async => true;
  @override
  Stream<double> get levels => Stream.periodic(const Duration(milliseconds: 90), (i) => (i % 10) / 10);
  @override
  String get wave => '0f8';
  @override
  Future<Uint8List?> stop() async => Uint8List(4);
  @override
  Future<void> cancel() async {}
}

final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

void main() {
  Finder k(String key) => find.byKey(ValueKey(key));

  Future<void> open(WidgetTester t, {List<Map<String, dynamic>>? people = previewSupportPeople, String? person = 'owner'}) async {
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: SupportInboxScreen(preview: previewSupport(), previewPeople: people, mic: _FakeMic(), pick: () async => _png),
    ));
    await t.pumpAndSettle();
    if (person != null) {
      await t.tap(k('person_$person'));
      await t.pumpAndSettle();
    }
  }

  testWidgets('everyone of the shop is in the list; a conversation opens on its own page', (t) async {
    await open(t, person: null);
    for (final p in ['owner', 'm1', 'm2', 'm3']) {
      expect(k('person_$p'), findsOneWidget);
    }
    expect(find.text('ابدأ محادثة'), findsNWidgets(3));
    expect(find.byType(Badge), findsOneWidget);
    await t.tap(k('person_m2'));
    await t.pumpAndSettle();
    expect(find.text('اكتب أول رسالة'), findsOneWidget);
    await t.enterText(k('supText'), 'مرحباً ماريا');
    await t.pump();
    await t.tap(k('supSend'));
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('أنا: مرحباً ماريا'), findsOneWidget);
    await t.tap(k('person_owner'));
    await t.pumpAndSettle();
    expect(find.text('مرحباً ماريا'), findsNothing, reason: 'each conversation is its own');
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byType(Badge), findsNothing, reason: 'opened = read');
  });

  testWidgets('a server before v182: the owner only', (t) async {
    await open(t, people: null, person: null);
    expect(k('person_owner'), findsOneWidget);
    expect(find.text('ابدأ محادثة'), findsNothing);
  });

  testWidgets('record a voice reply, then close: all gone, one line stays', (t) async {
    await open(t);
    await t.tap(k('supMic'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    final live = t.widget<WaveBars>(find.descendant(of: k('supWave'), matching: find.byType(WaveBars))).levels;
    expect(live.any((x) => x > 0), isTrue);
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    await t.tap(k('supSendVoice'));
    await t.pumpAndSettle();
    expect(find.text('0:03'), findsOneWidget);
    expect(t.widgetList<VoiceNote>(find.byType(VoiceNote)).singleWhere((v) => v.seconds == 3).wave, '0f8');
    await t.tap(k('closeThread'));
    await t.pumpAndSettle();
    await t.enterText(k('closeTitle'), 'السعر لا يتحدث');
    await t.tap(k('closeConfirm'));
    await t.pumpAndSettle();
    expect(find.textContaining('السعر لا يتحدث'), findsOneWidget);
    await t.tap(k('person_owner'));
    await t.pumpAndSettle();
    expect(find.text('0:42'), findsNothing);
  });

  testWidgets('a picture waits with its words, the microphone stays; then both go', (t) async {
    await open(t);
    await t.tap(k('supPhoto'));
    await t.pumpAndSettle();
    expect(k('supPending'), findsOneWidget);
    expect(k('supMicBeside'), findsOneWidget);
    await t.enterText(k('supText'), 'هذه الشاشة');
    await t.pumpAndSettle();

    // A recording sends the waiting picture and words first.
    await t.tap(k('supMicBeside'));
    await t.pump();
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await t.tap(k('supSendVoice'));
    await t.pumpAndSettle();
    expect(k('supPending'), findsNothing);
    final words = t.getTopLeft(find.text('هذه الشاشة')).dy, voice = t.getTopLeft(find.text('0:05')).dy;
    expect(words < voice, isTrue);

    // The picture opens, and closes.
    await t.tap(find.byType(Image).last);
    await t.pumpAndSettle();
    expect(k('photoPage'), findsOneWidget);
    await t.tap(k('photoClose'));
    await t.pumpAndSettle();
    expect(k('photoPage'), findsNothing);
  });

  testWidgets('answering a message', (t) async {
    await open(t);
    final last = find.textContaining('إضافة موظف جديد');
    await t.drag(last, const Offset(90, 0));
    await t.pumpAndSettle();
    expect(k('supReply'), findsOneWidget);
    await t.enterText(k('supText'), 'أكيد');
    await t.pump();
    await t.tap(k('supSend'));
    await t.pumpAndSettle();
    expect(k('supReply'), findsNothing);
    expect(find.byType(QuoteBox), findsOneWidget);
  });

  testWidgets('the shop\'s words in my language; mine stay', (t) async {
    final asked = <String>[];
    await t.pumpWidget(MaterialApp(
      home: SupportChatScreen(
        person: SupportPerson(shop: previewSupport().first.shop, shopUuid: 'u1', shopName: 'x', full: true),
        rows: <ServerRows>[...previewSupport()].first.rows,
        demo: true,
        mic: _FakeMic(),
        translate: (texts, to) async {
          asked.addAll(texts);
          return [for (final x in texts) '$to $x'];
        },
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(k('chatTranslate'));
    await t.pumpAndSettle();
    await t.tap(k('lang_en'));
    await t.pumpAndSettle();
    expect(asked, hasLength(2));
    expect(find.textContaining('en مرحباً'), findsOneWidget);
    expect(find.textContaining('أصلحته'), findsOneWidget);
    expect(find.textContaining('en أهلاً'), findsNothing);
  });

  testWidgets('wide: the list stays beside the conversation; Enter sends', (t) async {
    await open(t, person: null);
    t.view.physicalSize = const Size(1366, 800);
    await t.pumpAndSettle();
    await t.tap(k('person_m2'));
    await t.pumpAndSettle();
    expect(k('person_owner'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    await t.enterText(k('supText'), 'مرحباً ماريا');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(find.text('أنا: مرحباً ماريا'), findsOneWidget, reason: 'the list hears it');
    await t.enterText(k('supText'), 'لم تُرسل');
    await t.tap(k('person_m1'));
    await t.pumpAndSettle();
    expect(find.text('مرحباً ماريا'), findsNothing);
    expect(find.text('لم تُرسل'), findsNothing, reason: 'words written to one person never go to another');
    await t.tap(k('person_m2'));
    await t.pumpAndSettle();
    await t.tap(k('closeThread'));
    await t.pumpAndSettle();
    await t.tap(k('closeConfirm'));
    await t.pumpAndSettle();
    expect(k('supText'), findsNothing);
    expect(k('person_m2'), findsOneWidget);
    // Narrow again: the list alone.
    t.view.physicalSize = const Size(420, 900);
    await t.pumpAndSettle();
    expect(k('person_owner'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
