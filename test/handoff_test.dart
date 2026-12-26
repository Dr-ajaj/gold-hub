import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/handoff.dart';
import 'package:gold_hub/src/handoff_checks.dart';

void main() {
  final now = DateTime(2026, 12, 13, 12);

  test('22 wires, 15 automatic, and the server allows each', () {
    expect(handoffWires.length, 22);
    expect(handoffWires.where((w) => w.auto).length, 15);
    final sql = File(
      'supabase/migrations/20270111000000_v016_handoff_wires.sql',
    ).readAsStringSync();
    for (final w in handoffWires) {
      expect(sql, contains("'${w.id}'"));
    }
  });

  test('every automatic wire has a check, and only those', () {
    final r = evaluateHandoff(HandoffFacts());
    expect(r.keys.toSet(), {
      for (final w in handoffWires)
        if (w.auto) w.id,
    });
    expect(r.values.any((c) => c.done), isFalse);
    expect(handoffActions.keys.every(r.containsKey), isTrue);
  });

  test('checks read the facts', () {
    final r = evaluateHandoff(
      HandoffFacts()
        ..connected = true
        ..serverVersion = latestShopServerVersion - 1
        ..codes = 1
        ..hasPlan = true
        ..licensed = true
        ..contract = true
        ..payment = false,
    );
    expect(r['dev_email']!.done, isTrue);
    expect(r['server_version']!.done, isFalse);
    expect(r['second_code']!.detail, '١ من ٢');
    expect(r['plan']!.done, isTrue);
    expect(r['contract']!.detail, 'لا توجد دفعة');
  });

  test('project ref of a server address', () {
    expect(
      projectRef('https://cucqucdvfmxboltpdirp.supabase.co'),
      'cucqucdvfmxboltpdirp',
    );
    expect(projectRef('https://example.com'), isNull);
  });

  test('new shop: nothing done, next is the folder', () {
    final f = HandoffFile('gold_riyadh');
    expect(f.doneCount, 0);
    expect(f.complete, isFalse);
    expect(f.next!.id, 'folder');
    expect(f.summary, 'ناقص ٢٢ من ٢٢');
  });

  test('toggle marks done and back, with the time', () {
    var f = HandoffFile('x').toggle('folder', now);
    expect(f.of('folder').done, isTrue);
    expect(f.of('folder').at, now);
    expect(f.next!.id, 'server');
    f = f.toggle('folder', now);
    expect(f.of('folder').done, isFalse);
  });

  test('all done = خلص', () {
    var f = HandoffFile('x');
    for (final w in handoffWires) {
      f = f.toggle(w.id, now);
    }
    expect(f.complete, isTrue);
    expect(f.next, isNull);
    expect(f.missing, isEmpty);
    expect(f.summary, 'تم');
  });

  test('missing keeps order even if done out of order', () {
    final f = HandoffFile('x').toggle('site', now).toggle('server', now);
    expect(
      [for (final w in f.missing) w.id],
      [
        for (final w in handoffWires)
          if (w.id != 'site' && w.id != 'server') w.id,
      ],
    );
    expect(f.summary, 'ناقص ٢٠ من ٢٢');
  });

  test('note is trimmed and keeps done state', () {
    final f = HandoffFile('x')
        .toggle('server', now)
        .setNote('server', '  بانتظار إيميل المحل ', now);
    expect(f.of('server').note, 'بانتظار إيميل المحل');
    expect(f.of('server').done, isTrue);
  });

  test('unknown wire is refused', () {
    expect(() => HandoffFile('x').toggle('nope', now), throwsArgumentError);
  });

  test('memory store keeps each shop apart', () async {
    final s = MemoryHandoffStore();
    await s.save(HandoffFile('a').toggle('folder', now));
    expect((await s.load('a')).doneCount, 1);
    expect((await s.load('b')).doneCount, 0);
  });

  test('server rows round trip, unknown wire skipped', () {
    final f = HandoffFile('x')
        .toggle('folder', now)
        .setNote('server', 'ناقص إيميل', now);
    final rows = handoffToRows(f);
    expect(rows.length, 2);
    expect(rows.every((r) => r['shop_id'] == 'x'), isTrue);
    final back = handoffFromRows('x', [
      ...rows,
      {'wire': 'future_wire', 'done': true, 'note': '', 'updated_at': null},
    ]);
    expect(back.of('folder').done, isTrue);
    expect(back.of('server').note, 'ناقص إيميل');
    expect(back.of('server').done, isFalse);
    expect(back.states.containsKey('future_wire'), isFalse);
    expect(back.of('folder').at, now.toUtc());
  });
}
