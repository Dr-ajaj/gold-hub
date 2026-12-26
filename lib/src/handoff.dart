/// «ملف تسليم محل جديد» (REFERENCE.md §23): one checklist per client that
/// tracks each «wire» a new shop needs on top of the same app base.
///
/// Pure logic, no Flutter and no server: the store is a «socket». [MemoryHandoffStore]
/// is the demo mode; the automatic wires are checked in `handoff_checks.dart`.
/// Every new step a shop needs is added here (and to a hub migration).
library;

/// One wire of §23 that a new shop needs.
class HandoffWire {
  const HandoffWire(
    this.id,
    this.title,
    this.hint, {
    this.group = '',
    this.auto = false,
  });
  final String group;

  /// Checked by the hub itself, not ticked by hand.
  final bool auto;
  final String id;
  final String title;

  /// What «done» means, in one line.
  final String hint;
}

/// The wires, in the order they are done (§23, §56).
const handoffWires = <HandoffWire>[
  HandoffWire(
    'folder',
    'مجلد المحل',
    'الاسم والشعار والألوان والأيقونة',
    group: 'التجهيز',
  ),
  HandoffWire(
    'server',
    'سيرفر المحل',
    'السيرفر يردّ',
    group: 'التجهيز',
    auto: true,
  ),
  HandoffWire(
    'server_version',
    'ترقيات السيرفر',
    'كلها مطبّقة',
    group: 'التجهيز',
    auto: true,
  ),
  HandoffWire(
    'dev_email',
    'اتصال القاعدة بالمحل',
    'حساب المطوّر يدخل',
    group: 'التجهيز',
    auto: true,
  ),
  HandoffWire(
    'email_sender',
    'خدمة الإيميل',
    'المرسل المجاني مربوط',
    group: 'التجهيز',
  ),
  HandoffWire(
    'second_code',
    'رمز الدخول الثاني',
    'مفعّل على موبايلين',
    group: 'التجهيز',
    auto: true,
  ),
  HandoffWire(
    'owner',
    'حساب صاحب المحل',
    'مضاف ودخل التطبيق',
    group: 'المالك والاشتراك',
    auto: true,
  ),
  HandoffWire(
    'profile',
    'بيانات المحل',
    'الهاتف والعنوان',
    group: 'المالك والاشتراك',
    auto: true,
  ),
  HandoffWire(
    'plan',
    'الباقة والترخيص',
    'محددة وسارية',
    group: 'المالك والاشتراك',
    auto: true,
  ),
  HandoffWire(
    'contract',
    'العقد والدفعة',
    'مسجّلان',
    group: 'المالك والاشتراك',
    auto: true,
  ),
  HandoffWire(
    'features',
    'أقسام الباقة',
    'مطابقة لما هو مفعّل',
    group: 'المالك والاشتراك',
    auto: true,
  ),
  HandoffWire(
    'pieces',
    'المعروضات والقطع',
    'أُدخلت وراجعها المالك',
    group: 'المالك والاشتراك',
  ),
  HandoffWire(
    'site',
    'صفحة المحل ونسخة الويب',
    'منشورتان',
    group: 'النسخة',
    auto: true,
  ),
  HandoffWire(
    'android_key',
    'مفتاح توقيع أندرويد',
    'محفوظ كسرّ',
    group: 'النسخة',
  ),
  HandoffWire(
    'first_release',
    'أول دخول من جهاز المحل',
    'ظهر جهاز للمحل',
    group: 'النسخة',
    auto: true,
  ),
  HandoffWire(
    'firebase',
    'الإشعارات',
    'مربوطة بالقاعدة',
    group: 'النسخة',
    auto: true,
  ),
  HandoffWire(
    'devices',
    'حماية الأجهزة',
    'الأعداد مضبوطة',
    group: 'النسخة',
    auto: true,
  ),
  HandoffWire(
    'trial_data',
    'مسح بيانات التجربة',
    'لا مبيعات ولا حسابات تجريبية',
    group: 'التسليم',
  ),
  HandoffWire(
    'backup',
    'نسخة احتياطية من الإعدادات',
    'محفوظة بالقاعدة',
    group: 'التسليم',
    auto: true,
  ),
  HandoffWire(
    'ownership',
    'نقل السيرفر لحساب المالك',
    'تم النقل',
    group: 'التسليم',
  ),
  HandoffWire(
    'dev_access',
    'بقاء المطوّر والقفل',
    'الفحص الدوري ناجح',
    group: 'التسليم',
    auto: true,
  ),
  HandoffWire('lock_test', 'تجربة القفل', 'جُرّبت فعلياً', group: 'التسليم'),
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
