import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/handoff.dart';

void main() {
  final now = DateTime(2026, 12, 13, 12);

  test('the eight §23 wires, in order', () {
    expect(
      [for (final w in handoffWires) w.id],
      [
        'folder',
        'server',
        'dev_email',
        'site',
        'firebase',
        'android_key',
        'first_release',
        'ownership',
      ],
    );
  });

  test('new shop: nothing done, next is the folder', () {
    final f = HandoffFile('gold_riyadh');
    expect(f.doneCount, 0);
    expect(f.complete, isFalse);
    expect(f.next!.id, 'folder');
    expect(f.summary, 'ناقص ٨ من ٨');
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
    expect(f.summary, 'خلص');
  });

  test('missing keeps order even if done out of order', () {
    final f = HandoffFile('x').toggle('site', now).toggle('server', now);
    expect(
      [for (final w in f.missing) w.id],
      [
        'folder',
        'dev_email',
        'firebase',
        'android_key',
        'first_release',
        'ownership',
      ],
    );
    expect(f.summary, 'ناقص ٦ من ٨');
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
