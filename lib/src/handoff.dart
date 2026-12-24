/// «ملف تسليم محل جديد» (REFERENCE.md §23): one checklist per client that
/// tracks each «wire» a new shop needs on top of the same app base.
///
/// Pure logic, no Flutter and no server: the store is a «socket». Stage 1
/// uses [MemoryHandoffStore] (demo mode); the server store comes later,
/// alone, on a test server first (§23 stage 2).
library;

/// One wire of §23 that a new shop needs.
class HandoffWire {
  const HandoffWire(this.id, this.title, this.hint);
  final String id;
  final String title;

  /// What «done» means, in one line.
  final String hint;
}

/// The wires, in the order they are done (§23).
const handoffWires = <HandoffWire>[
  HandoffWire(
    'folder',
    'مجلد المحل',
    'ملف المحل بالتطبيق: الاسم، الألوان، اللوغو، الأيقونة',
  ),
  HandoffWire(
    'server',
    'سيرفر Supabase خاص',
    'مشروع على إيميل المحل نفسه، وكل ترقيات الجداول مطبّقة',
  ),
  HandoffWire(
    'dev_email',
    'إيميل المطوّر',
    'إيميل المطوّر مضاف بجدول developers بسيرفر المحل',
  ),
  HandoffWire(
    'site',
    'مسار الموقع',
    'مجلد المحل بالموقع: صفحة التنزيل ونسخة الويب',
  ),
  HandoffWire(
    'firebase',
    'تطبيق Firebase',
    'تطبيق ويب للمحل بمشروع Firebase، والإشعارات مربوطة بالقاعدة',
  ),
  HandoffWire(
    'android_key',
    'مفتاح توقيع أندرويد',
    'مفتاح خاص بالمحل محفوظ كسر (لا في الكود)، وهو نفسه لكل إصدار',
  ),
  HandoffWire(
    'first_release',
    'أول نسخة للمحل',
    'بُني التطبيق ونُزّل عند صاحب المحل وفُتح معه',
  ),
  HandoffWire(
    'ownership',
    'تسليم ملكية السيرفر',
    'أصبح مشروع Supabase باسم صاحب المحل، ويدخل المطوّر ببريده فقط',
  ),
];

/// The saved state of one wire for one shop.
class WireState {
  const WireState({this.done = false, this.note = '', this.at});
  final bool done;
  final String note;

  /// When it was last changed.
  final DateTime? at;

  WireState copyWith({bool? done, String? note, DateTime? at}) => WireState(
    done: done ?? this.done,
    note: note ?? this.note,
    at: at ?? this.at,
  );
}

/// The checklist of one shop.
class HandoffFile {
  HandoffFile(this.shopId, [Map<String, WireState>? states])
    : states = Map.unmodifiable(states ?? const {});
  final String shopId;
  final Map<String, WireState> states;

  WireState of(String wireId) => states[wireId] ?? const WireState();

  int get doneCount => handoffWires.where((w) => of(w.id).done).length;
  int get total => handoffWires.length;
  bool get complete => doneCount == total;

  /// The wires still missing, in order.
  List<HandoffWire> get missing => [
    for (final w in handoffWires)
      if (!of(w.id).done) w,
  ];

  /// The first wire to do next, or null when all are done.
  HandoffWire? get next {
    final m = missing;
    return m.isEmpty ? null : m.first;
  }

  /// Short status: «خلص» / «ناقص ٢ من ٥».
  String get summary => complete
      ? 'تم'
      : 'ناقص ${arabicDigits(total - doneCount)} من ${arabicDigits(total)}';

  HandoffFile withWire(String wireId, WireState s) {
    if (!handoffWires.any((w) => w.id == wireId)) {
      throw ArgumentError('سلك غير معروف: $wireId');
    }
    return HandoffFile(shopId, {...states, wireId: s});
  }

  HandoffFile toggle(String wireId, DateTime now) =>
      withWire(wireId, of(wireId).copyWith(done: !of(wireId).done, at: now));

  HandoffFile setNote(String wireId, String note, DateTime now) =>
      withWire(wireId, of(wireId).copyWith(note: note.trim(), at: now));
}

String arabicDigits(int n) {
  const d = '٠١٢٣٤٥٦٧٨٩';
  return n.toString().split('').map((c) => d[int.parse(c)]).join();
}

/// Server rows (hub table `shop_handoff`, migration v007) → one checklist.
/// Unknown wires are skipped, so an old app never breaks on a new wire.
HandoffFile handoffFromRows(String shopId, List<Map<String, dynamic>> rows) =>
    HandoffFile(shopId, {
      for (final r in rows)
        if (handoffWires.any((w) => w.id == r['wire']))
          r['wire'] as String: WireState(
            done: r['done'] == true,
            note: (r['note'] ?? '') as String,
            at: DateTime.tryParse('${r['updated_at']}'),
          ),
    });

/// One checklist → rows to upsert (only wires that were touched).
List<Map<String, dynamic>> handoffToRows(HandoffFile f) => [
  for (final e in f.states.entries)
    {
      'shop_id': f.shopId,
      'wire': e.key,
      'done': e.value.done,
      'note': e.value.note,
      'updated_at': (e.value.at ?? DateTime.now()).toUtc().toIso8601String(),
    },
];

/// Where the checklists are kept (the «socket»).
abstract class HandoffStore {
  Future<HandoffFile> load(String shopId);
  Future<void> save(HandoffFile file);
}

/// Demo-mode store: in memory only, nothing leaves the app.
class MemoryHandoffStore implements HandoffStore {
  MemoryHandoffStore([Map<String, HandoffFile>? seed]) : _m = {...?seed};
  final Map<String, HandoffFile> _m;
  @override
  Future<HandoffFile> load(String shopId) async =>
      _m[shopId] ?? HandoffFile(shopId);
  @override
  Future<void> save(HandoffFile file) async => _m[file.shopId] = file;
}
