import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../shop_link.dart';
import '../shop_tools_tab.dart' show ShopToolsTab;
import 'shop_ui.dart' show roleLabel;

// «ترجيع النسخ» + «تراجع / إعادة» (REFERENCE §35, 2026-12-19).
//
// A snapshot is the shop's settings as one map (the same shape as a row of
// the hub's `shop_backups.data`):
//   license      : admin_shops row (type, until, active, note, paused,
//                  owner_message, lock_grace_until, active_theme, shop_id)
//   plan         : 'trial' | 'basic' | 'full' | null      (from features)
//   staff_limit  : int | null (null = no limit)            (newer servers)
//   members      : admin_members rows
//   features     : [{key, title_ar, state, note}]          (newer servers)
//   app_config   : {min_build}
//   kind         : 'auto' | 'manual' | 'before_restore'    (backups only)
// Older backups only hold license, members and app_config: a part that a
// backup lacks is shown as «مو بهالنسخة» and can't be picked.

/// The parts a restore or an undo works on, in screen order.
const restoreSections = <(String, String)>[
  ('license', 'الترخيص والخطة'),
  ('members', 'الموظفين'),
  ('tools', 'الأدوات'),
  ('app', 'إعدادات التطبيق'),
];

String sectionName(String s) =>
    restoreSections.where((e) => e.$1 == s).map((e) => e.$2).firstOrNull ?? s;

/// Snapshot keys that belong to [section].
List<String> sectionKeys(String section) => switch (section) {
  'license' => const ['license', 'plan', 'staff_limit'],
  'members' => const ['members'],
  'tools' => const ['features'],
  'app' => const ['app_config'],
  _ => const [],
};

/// True when [snap] holds [section] (old backups lack plan/tools).
bool hasSection(Map<String, dynamic> snap, String section) => switch (section) {
  'license' => snap['license'] is Map,
  'members' => snap['members'] is List,
  'tools' => snap['features'] is List,
  'app' => snap['app_config'] is Map,
  _ => false,
};

/// Reads [sections] (all when null) of the shop as a snapshot.
/// Null when the shop server is not reachable.
Future<Map<String, dynamic>?> shopSnapshot(
  ShopLink l, {
  Set<String>? sections,
}) async {
  bool want(String s) => sections == null || sections.contains(s);
  final lic = await l.license();
  final uuid = lic?['shop_id'];
  if (lic == null || uuid == null) return null;
  final out = <String, dynamic>{};
  if (want('license')) out['license'] = lic;
  if (want('members')) out['members'] = await l.members('$uuid');
  if (want('license') || want('tools')) {
    try {
      final f = await l.features('$uuid');
      if (want('license')) out['plan'] = f?['plan'];
      if (want('tools')) {
        out['features'] = [
          for (final x in (f?['features'] as List? ?? const []))
            {
              'key': x['key'],
              'title_ar': x['title_ar'],
              'state': x['state'],
              'note': x['note'],
            },
        ];
      }
    } catch (_) {} // older server: no tool switches
  }
  if (want('license')) {
    try {
      out['staff_limit'] = await l.staffLimit('$uuid');
    } catch (_) {} // older server: no staff limit
  }
  if (want('app')) out['app_config'] = await l.appConfig();
  return out;
}

/// Only the keys of [sections] from [snap].
Map<String, dynamic> pickSections(
  Map<String, dynamic> snap,
  Iterable<String> sections,
) => {
  for (final s in sections)
    for (final k in sectionKeys(s))
      if (snap.containsKey(k)) k: snap[k],
};

// ---------------------------------------------------------------- diff

/// The member of [list] that is [m] (same id, else same e-mail).
Map? _match(List<Map> list, Map m) =>
    list.where((x) => x['id'] == m['id']).firstOrNull ??
    list
        .where(
          (x) => _s(x['email']).toLowerCase() == _s(m['email']).toLowerCase(),
        )
        .firstOrNull;

/// One difference between now and a snapshot.
class DiffLine {
  const DiffLine(this.section, this.what, {this.from, this.to});
  final String section, what;

  /// Value now and the value it goes back to (null = just [what]).
  final String? from, to;

  @override
  String toString() => from == null && to == null ? what : '$what: $from ← $to';
}

String _s(Object? v) => v == null ? '' : '$v';

String _date(Object? v) {
  final d = DateTime.tryParse(_s(v));
  if (d == null) return 'لا يوجد';
  final l = d.toLocal();
  return '${l.year}-${l.month.toString().padLeft(2, '0')}-'
      '${l.day.toString().padLeft(2, '0')}';
}

String _licType(Object? t) => switch (t) {
  'permanent' => 'دائم',
  'until' => 'لحد تاريخ',
  'trial' => 'تجربة',
  _ => _s(t).isEmpty ? 'لا يوجد' : _s(t),
};

String _state(Object? s) => switch (s) {
  'on' => 'مفتوح',
  'off' => 'متوقف',
  _ => 'حسب الخطة',
};

/// What changes in [section] if the shop goes from [now] back to [target].
List<DiffLine> diffSection(
  String section,
  Map<String, dynamic> now,
  Map<String, dynamic> target,
) {
  final out = <DiffLine>[];
  void line(String what, String a, String b) {
    if (a != b) out.add(DiffLine(section, what, from: a, to: b));
  }

  switch (section) {
    case 'license':
      final a = (now['license'] as Map?) ?? const {};
      final b = (target['license'] as Map?) ?? const {};
      line('نوع الترخيص', _licType(a['type']), _licType(b['type']));
      if (a['type'] == 'until' || b['type'] == 'until') {
        line('لحد', _date(a['until']), _date(b['until']));
      }
      line(
        'الترخيص',
        a['active'] == false ? 'ملغى' : 'فعّال',
        b['active'] == false ? 'ملغى' : 'فعّال',
      );
      line(
        'الإيقاف',
        a['paused'] == true ? 'موقوف' : 'يعمل',
        b['paused'] == true ? 'موقوف' : 'يعمل',
      );
      line('ملاحظة', _s(a['note']), _s(b['note']));
      line('رسالة لصاحب المحل', _s(a['owner_message']), _s(b['owner_message']));
      line(
        'مهلة قبل القفل',
        _date(a['lock_grace_until']),
        _date(b['lock_grace_until']),
      );
      line(
        'الثيم',
        _s(a['active_theme']).isEmpty ? 'الأساسي' : _s(a['active_theme']),
        _s(b['active_theme']).isEmpty ? 'الأساسي' : _s(b['active_theme']),
      );
      if (target.containsKey('plan')) {
        line(
          'الخطة',
          ShopToolsTab.planName(now['plan'] as String?) ?? 'لا يوجد',
          ShopToolsTab.planName(target['plan'] as String?) ?? 'لا يوجد',
        );
      }
      if (target.containsKey('staff_limit')) {
        String lim(Object? v) => v == null ? 'بلا حد' : '$v';
        line(
          'حد الموظفين',
          lim(now['staff_limit']),
          lim(target['staff_limit']),
        );
      }
    case 'members':
      final a = [
        for (final m in (now['members'] as List? ?? const [])) m as Map,
      ];
      final b = [
        for (final m in (target['members'] as List? ?? const [])) m as Map,
      ];
      for (final m in b) {
        final cur = _match(a, m);
        final who = _s(m['email']);
        if (cur == null) {
          out.add(DiffLine(section, 'سيعود: $who (${roleLabel(m['role'])})'));
          continue;
        }
        line('صلاحية $who', roleLabel(cur['role']), roleLabel(m['role']));
        line(
          'حساب $who',
          cur['active'] == false ? 'موقف' : 'فعّال',
          m['active'] == false ? 'موقف' : 'فعّال',
        );
        line(
          'حظر $who',
          cur['blocked_by_developer'] == true ? 'محظور' : 'غير محظور',
          m['blocked_by_developer'] == true ? 'محظور' : 'غير محظور',
        );
      }
      for (final m in a) {
        if (_match(b, m) == null) {
          out.add(DiffLine(section, 'سيُزال: ${_s(m['email'])}'));
        }
      }
    case 'tools':
      final a = {
        for (final f in (now['features'] as List? ?? const []))
          (f as Map)['key']: f,
      };
      for (final f in (target['features'] as List? ?? const [])) {
        final cur = a[(f as Map)['key']];
        if (cur == null) continue; // a tool this server no longer has
        line(
          _s(f['title_ar'] ?? f['key']),
          _state(cur['state']),
          _state(f['state']),
        );
      }
    case 'app':
      line(
        'أقل نسخة مسموحة',
        _s((now['app_config'] as Map?)?['min_build']),
        _s((target['app_config'] as Map?)?['min_build']),
      );
  }
  return out;
}

/// Every difference of [sections] (only those [target] holds).
List<DiffLine> diffSnapshots(
  Map<String, dynamic> now,
  Map<String, dynamic> target, [
  Iterable<String>? sections,
]) => [
  for (final s in sections ?? restoreSections.map((e) => e.$1))
    if (hasSection(target, s)) ...diffSection(s, now, target),
];

// ---------------------------------------------------------------- apply

/// Puts [sections] of the shop back to [target]. [now] is the shop as it is.
/// Calls the same `admin_*` functions the hub uses for each change; the
/// link is [ShopLink.quiet] meanwhile so they aren't tracked one by one.
Future<void> applySnapshot(
  ShopLink l,
  Map<String, dynamic> now,
  Map<String, dynamic> target,
  Set<String> sections,
) async {
  final shopId = _s((now['license'] as Map?)?['shop_id']);
  final was = l.quiet;
  l.quiet = true;
  try {
    if (sections.contains('license') && hasSection(target, 'license')) {
      final a = (now['license'] as Map?) ?? const {};
      final b = target['license'] as Map;
      if (a['type'] != b['type'] ||
          _s(a['until']) != _s(b['until']) ||
          a['active'] != b['active'] ||
          _s(a['note']) != _s(b['note'])) {
        await l.setLicense(
          shopId,
          type: _s(b['type']),
          until: b['until'] as String?,
          active: b['active'] != false,
          note: _s(b['note']),
        );
      }
      if ((a['paused'] == true) != (b['paused'] == true)) {
        await l.setPaused(shopId, b['paused'] == true);
      }
      if (_s(a['owner_message']) != _s(b['owner_message'])) {
        // With the time it still had; one whose time has passed stays off.
        final until = DateTime.tryParse(_s(b['owner_message_until']));
        final left = until?.difference(DateTime.now()).inMinutes;
        await l.setOwnerMessage(
          shopId,
          left != null && left < 1 ? '' : _s(b['owner_message']),
          minutes: left != null && left >= 1 && _s(b['owner_message']).isNotEmpty
              ? left
              : null,
        );
      }
      if (_s(a['lock_grace_until']) != _s(b['lock_grace_until'])) {
        await l.setLockGrace(
          shopId,
          DateTime.tryParse(_s(b['lock_grace_until'])),
        );
      }
      if (_s(a['active_theme']) != _s(b['active_theme'])) {
        final t = _s(b['active_theme']);
        await l.setTheme(shopId, t.isEmpty ? null : t);
      }
      if (target.containsKey('plan') && now['plan'] != target['plan']) {
        await l.setPlan(shopId, target['plan'] as String?);
      }
      if (target.containsKey('staff_limit') &&
          now['staff_limit'] != target['staff_limit']) {
        await l.setStaffLimit(shopId, (target['staff_limit'] as num?)?.toInt());
      }
    }
    if (sections.contains('members') && hasSection(target, 'members')) {
      final a = [
        for (final m in (now['members'] as List? ?? const [])) m as Map,
      ];
      final b = [for (final m in target['members'] as List) m as Map];
      for (final m in a) {
        if (_match(b, m) == null) {
          await l.removeMember('${m['id']}', _s(m['email']));
        }
      }
      for (final m in b) {
        final cur = _match(a, m);
        if (cur == null) {
          await l.saveMember(
            shopId: shopId,
            email: _s(m['email']),
            role: _s(m['role']),
            active: m['active'] != false,
          );
          continue;
        }
        if (cur['role'] != m['role'] ||
            (cur['active'] != false) != (m['active'] != false)) {
          await l.saveMember(
            shopId: shopId,
            memberId: '${cur['id']}',
            email: _s(cur['email']),
            role: _s(m['role']),
            active: m['active'] != false,
          );
        }
        if ((cur['blocked_by_developer'] == true) !=
            (m['blocked_by_developer'] == true)) {
          await l.setBlocked(
            '${cur['id']}',
            _s(cur['email']),
            m['blocked_by_developer'] == true,
            _s(m['blocked_reason']),
          );
        }
      }
    }
    if (sections.contains('tools') && hasSection(target, 'tools')) {
      final a = {
        for (final f in (now['features'] as List? ?? const []))
          (f as Map)['key']: f,
      };
      for (final f in target['features'] as List) {
        final cur = a[(f as Map)['key']];
        if (cur == null) continue;
        if (cur['state'] != f['state'] || _s(cur['note']) != _s(f['note'])) {
          await l.setFeature(
            shopId,
            _s(f['key']),
            _s(f['state']).isEmpty ? 'auto' : _s(f['state']),
            note: f['note'] as String?,
          );
        }
      }
    }
    if (sections.contains('app') && hasSection(target, 'app')) {
      final b = (target['app_config'] as Map)['min_build'];
      if (b is num && (now['app_config'] as Map?)?['min_build'] != b) {
        await l.setMinBuild(b.toInt());
      }
    }
  } finally {
    l.quiet = was;
  }
}

// ---------------------------------------------------------------- undo

/// One change that can be taken back: [before] and [after] hold the keys of
/// [sections] (see [pickSections]).
class UndoEntry {
  UndoEntry({
    required this.label,
    required this.sections,
    required this.before,
    required this.after,
    DateTime? at,
  }) : at = at ?? DateTime.now();
  final String label;
  final List<String> sections;
  final Map<String, dynamic> before, after;
  final DateTime at;

  Map<String, dynamic> toJson() => {
    'sections': sections,
    'before': before,
    'after': after,
  };

  /// From an `audit_log` row whose detail has `undo` (null otherwise).
  static UndoEntry? fromAudit(Map<String, dynamic> row) {
    final u = (row['detail'] as Map?)?['undo'];
    if (u is! Map || u['before'] is! Map || u['after'] is! Map) return null;
    return UndoEntry(
      label: actionLabel('${row['action']}'),
      sections: [for (final s in (u['sections'] as List? ?? const [])) '$s'],
      before: (u['before'] as Map).cast(),
      after: (u['after'] as Map).cast(),
      at: DateTime.tryParse('${row['at']}')?.toLocal(),
    );
  }

  /// What this change did, line by line (before → after).
  List<DiffLine> get lines => diffSnapshots(before, after, sections);
}

/// «↶ تراجع / ↷ إعادة» of one shop, kept while the hub is open.
class UndoStack {
  UndoStack._();
  static final _all = <String, UndoStack>{};
  static UndoStack of(String shopId) => _all.putIfAbsent(shopId, UndoStack._);

  /// Clears every shop's stack (tests).
  static void resetAll() => _all.clear();

  /// Bumps on every change of any stack (the arrows listen to it).
  static final changed = ValueNotifier<int>(0);
  static void _bump() => changed.value++;

  final List<UndoEntry> _undo = [], _redo = [];
  bool seeded = false;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  UndoEntry? get nextUndo => _undo.lastOrNull;
  UndoEntry? get nextRedo => _redo.lastOrNull;

  /// A new change: the «إعادة» list empties (same as any editor).
  void push(UndoEntry e) {
    _undo.add(e);
    if (_undo.length > 50) _undo.removeAt(0);
    _redo.clear();
    _bump();
  }

  /// The latest tracked changes from `audit_log`, oldest first (on open).
  void seed(Iterable<UndoEntry> oldestFirst) {
    if (seeded) return;
    seeded = true;
    if (_undo.isEmpty) _undo.addAll(oldestFirst);
    _bump();
  }

  UndoEntry? takeUndo() {
    final e = _undo.isEmpty ? null : _undo.removeLast();
    if (e != null) _redo.add(e);
    _bump();
    return e;
  }

  UndoEntry? takeRedo() {
    final e = _redo.isEmpty ? null : _redo.removeLast();
    if (e != null) _undo.add(e);
    _bump();
    return e;
  }

  /// Puts back what [takeUndo] / [takeRedo] took when applying failed.
  void giveBack(UndoEntry e, {required bool wasUndo}) {
    if (wasUndo) {
      _redo.remove(e);
      _undo.add(e);
    } else {
      _undo.remove(e);
      _redo.add(e);
    }
    _bump();
  }
}

/// The shop's latest `audit_log` rows (newest first), for «سجل التغييرات».
/// Also fills the shop's «↶ تراجع» list once per run of the hub.
Future<List<Map<String, dynamic>>> loadHistory(
  SupabaseClient hub,
  String shopId, {
  int limit = 20,
}) async {
  final rows = List<Map<String, dynamic>>.from(
    await hub
        .from('audit_log')
        .select('at, action, detail')
        .eq('shop_id', shopId)
        .order('at', ascending: false)
        .limit(limit),
  );
  UndoStack.of(shopId).seed([
    for (final r in rows.reversed)
      if (r['action'] != 'undo' && r['action'] != 'redo')
        ?UndoEntry.fromAudit(r),
  ]);
  return rows;
}

/// Undo ([redo] false) or redo [e] on the shop. Returns null or an error.
/// [push]: a «تراجع» from the history list goes on the «↶» list too.
Future<String?> applyUndo(
  ShopLink l,
  UndoEntry e, {
  bool redo = false,
  bool push = false,
}) async {
  final secs = e.sections.toSet();
  final now = await shopSnapshot(l, sections: secs);
  if (now == null) return 'المحل غير متصل';
  try {
    await applySnapshot(l, now, redo ? e.after : e.before, secs);
    await l.logChange(
      redo ? 'redo' : 'undo',
      {'of': e.label},
      UndoEntry(
        label: redo ? 'إعادة' : 'تراجع',
        sections: e.sections,
        before: pickSections(now, secs),
        after: redo ? e.after : e.before,
      ),
      push: push,
    );
    return null;
  } on PostgrestException catch (x) {
    return x.message;
  } catch (x) {
    return '$x';
  }
}

/// Arabic name of an `audit_log` action (the history list).
String actionLabel(String a) => switch (a) {
  'set_license' => 'الترخيص',
  'set_pause' => 'إيقاف المحل',
  'set_owner_message' => 'رسالة لصاحب المحل',
  'set_karats' => 'عيارات المحل',
  'set_auto_clean' => 'التنظيف التلقائي',
  'set_lock_grace' => 'مهلة قبل القفل',
  'set_theme' => 'الثيم',
  'activity_delete' => 'حذف سطر من سجل المحل',
  'activity_clear' => 'حذف من سجل المحل',
  'set_block' => 'حظر موظف',
  'set_min_build' => 'أقل نسخة مسموحة',
  'set_web_skip' => 'نسخة الويب',
  'set_feature' => 'أداة',
  'set_staff_limit' => 'حد الموظفين',
  'set_plan' => 'الخطة',
  'add_member' => 'إضافة موظف',
  'save_member' => 'تعديل موظف',
  'remove_member' => 'إزالة موظف',
  'delete_account' => 'حذف حساب',
  'create_account' => 'إنشاء حساب بكلمة سر',
  'shop_reset' => 'تصفير كامل لبيانات المحل',
  'restore' => 'ترجيع نسخة',
  'undo' => 'تراجع',
  'redo' => 'إعادة',
  'set_password' => 'كلمة سر موظف',
  'support_reply' => 'رد على رسالة دعم',
  'support_accept' => 'قبول طلب محادثة',
  'support_open' => 'فتح جلسة دعم',
  'support_end' => 'إنهاء جلسة دعم',
  'backup' => 'نسخة احتياطية',
  'connect' => 'اتصال بالمحل',
  'device_block' => 'حظر جهاز',
  'device_delete' => 'حذف جهاز',
  'approve_user' => 'قبول حساب',
  'reject_user' => 'رفض حساب',
  'confirm_email' => 'تأكيد إيميل',
  'set_member_access' => 'مدة دخول حساب',
  'connect_hub_push' => 'ربط الإشعارات',
  _ => a,
};
