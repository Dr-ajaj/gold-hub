import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'voice_note.dart';
import '../hub_prefs.dart';
import '../preview_data.dart';
import '../shop_link.dart';
import '../theme.dart';
import '../tool_screens_3.dart' show shopSettingsBackup;
import '../widgets.dart';
import 'restore.dart';
import 'shop_ui.dart';

/// The same maintenance text the «وضع الصيانة» tool starts with.
const maintenanceDefault =
    'التطبيق في الصيانة الآن، وسيعود بعد قليل. شكراً لصبركم.';

void _snack(BuildContext context, String t) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(backgroundColor: HubColors.line, content: Text(t)));

Future<void> _audit(
  SupabaseClient hub,
  String action,
  String shopId, [
  Map<String, dynamic> detail = const {},
]) async {
  try {
    await hub.from('audit_log').insert({
      'action': action,
      'shop_id': shopId,
      'detail': detail,
    });
  } catch (_) {}
}

// ================================================================ dev

/// «الصيانة والنسخة»: maintenance mode and pilot for this shop (same logic as
/// the hub-wide «وضع الصيانة» and «تجربة ميزة على محل» tools), the lowest
/// allowed build and the builds on the shop's devices.
class ShopDevTab extends StatefulWidget {
  const ShopDevTab({
    super.key,
    required this.shop,
    required this.hub,
    required this.link,
    required this.shopId,
    required this.minBuild,
    required this.latestBuild,
    required this.presence,
    required this.ownerMessage,
    required this.onChanged,
    this.embedded = false,
  });

  /// Inside a page that already scrolls: a plain column.
  final bool embedded;
  final HubShop shop;
  final SupabaseClient? hub;
  final ShopLink? link;
  final String shopId;
  final int? minBuild;
  final int latestBuild;
  final List<Map<String, dynamic>> presence;
  final String ownerMessage;
  final Future<void> Function() onChanged;

  @override
  State<ShopDevTab> createState() => _ShopDevTabState();
}

class _ShopDevTabState extends State<ShopDevTab> {
  late bool _maintenance = widget.shop.maintenance;
  late bool _pilot = widget.shop.pilot;
  late final _msg = TextEditingController(
    text: widget.shop.maintenance && widget.ownerMessage.isNotEmpty
        ? widget.ownerMessage
        : maintenanceDefault,
  );
  late final _min = TextEditingController(
    text: widget.minBuild == null ? '' : '${widget.minBuild}',
  );
  bool _working = false;

  bool get _preview => widget.hub == null || widget.link == null;

  @override
  void didUpdateWidget(covariant ShopDevTab old) {
    super.didUpdateWidget(old);
    if (old.minBuild != widget.minBuild) {
      _min.text = widget.minBuild == null ? '' : '${widget.minBuild}';
    }
  }

  @override
  void dispose() {
    _msg.dispose();
    _min.dispose();
    super.dispose();
  }

  bool _refuse() {
    if (_preview) {
      _snack(context, 'هذه معاينة، لا يوجد خادم');
      return true;
    }
    return blockedByReadOnly(context);
  }

  Future<void> _guarded(Future<void> Function() f) async {
    setState(() => _working = true);
    try {
      await f();
    } catch (e) {
      if (mounted) _snack(context, shopError(e));
    }
    if (mounted) setState(() => _working = false);
  }

  /// On: message to the owner + pause. Off: unpause + clear the message.
  Future<void> _setMaintenance(bool v) async {
    if (_refuse()) return;
    final s = widget.shop;
    if (!await confirmDialog(
      context,
      v ? 'صيانة لـ ${s.name}؟' : 'إنهاء الصيانة لـ ${s.name}؟',
      v
          ? 'يتوقف المحل مؤقتاً وتظهر له رسالة الصيانة.'
          : 'يعود المحل للعمل وتُزال الرسالة.',
    )) {
      return;
    }
    await _guarded(() async {
      final l = widget.link!;
      await l.setOwnerMessage(widget.shopId, v ? _msg.text : '');
      await l.setPaused(widget.shopId, v);
      await widget.hub!.from('shops').update({'maintenance': v}).eq('id', s.id);
      await _audit(widget.hub!, 'set_maintenance', s.id, {'on': v});
      setState(() => _maintenance = v);
      await widget.onChanged();
      if (mounted)
        _snack(context, v ? 'أصبح المحل في الصيانة' : 'انتهت الصيانة');
    });
  }

  Future<void> _setPilot(bool v) async {
    if (_refuse()) return;
    final s = widget.shop;
    await _guarded(() async {
      await widget.hub!.from('shops').update({'pilot': v}).eq('id', s.id);
      await _audit(widget.hub!, 'set_pilot', s.id, {'pilot': v});
      setState(() => _pilot = v);
      if (mounted) _snack(context, v ? 'أصبح محل تجربة' : 'رجع محل عادي');
    });
  }

  Future<void> _saveMin() async {
    final n = int.tryParse(_min.text.trim());
    if (n == null || n < 0) {
      _snack(context, 'اكتب رقم نسخة (build) صحيح');
      return;
    }
    if (_refuse()) return;
    if (n > 0 &&
        !await confirmDialog(
          context,
          'الحد الأدنى $n',
          'يُقفل أي جهاز في هذا المحل إصداره أقدم من $n حتى يُحدَّث.',
        )) {
      return;
    }
    await _guarded(() async {
      await widget.link!.setMinBuild(n);
      await widget.onChanged();
      if (mounted) _snack(context, 'حُفظ الحد الأدنى: $n');
    });
  }

  @override
  Widget build(BuildContext context) {
    final maint = Panel(
      key: ValueKey('maintenanceCard'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'وضع الصيانة',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    mutedText('يوقف المحل مؤقتاً مع رسالة الصيانة لصاحبه'),
                  ],
                ),
              ),
              Switch(
                value: _maintenance,
                activeTrackColor: HubColors.danger,
                onChanged: _working ? null : _setMaintenance,
              ),
            ],
          ),
          SizedBox(height: 12),
          TextField(
            controller: _msg,
            maxLines: 3,
            minLines: 2,
            decoration: ovalInput('رسالة الصيانة').copyWith(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(color: HubColors.outline, width: 1.4),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(color: HubColors.outline, width: 1.4),
              ),
            ),
          ),
          SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'محل تجربة',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    mutedText('تصله التغييرات أولاً، قبل باقي المحلات'),
                  ],
                ),
              ),
              Switch(
                value: _pilot,
                activeTrackColor: HubColors.sage,
                onChanged: _working ? null : _setPilot,
              ),
            ],
          ),
        ],
      ),
    );

    final groups = <String, List<int>>{};
    for (final p in widget.presence) {
      final b = (p['build'] as num?)?.toInt();
      final k = '${p['platform'] ?? '—'}';
      groups.putIfAbsent(k, () => []);
      if (b != null) groups[k]!.add(b);
    }
    final minB = widget.minBuild ?? 0;
    final version = Panel(
      key: ValueKey('versionCard'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cardTitle('الحد الأدنى للنسخة'),
          mutedText(
            widget.minBuild == null
                ? 'خادم هذا المحل لا يُرجع الحد الأدنى.'
                : 'يُطلب من أي جهاز أقدم التحديث قبل المتابعة. صفر = بلا حد.'
                      '${widget.latestBuild > 0 ? ' آخر نسخة منشورة: ${widget.latestBuild}' : ''}',
          ),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _min,
                  enabled: widget.minBuild != null,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  decoration: ovalInput('رقم النسخة (build)'),
                ),
              ),
              SizedBox(width: 10),
              ShopFillPill(
                'احفظ',
                onPressed: _working || widget.minBuild == null
                    ? null
                    : _saveMin,
              ),
            ],
          ),
          SizedBox(height: 18),
          cardTitle('النسخ على أجهزة المحل'),
          if (groups.isEmpty) mutedText('لا توجد أجهزة مسجّلة'),
          for (final e in groups.entries)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_platformAr(e.key)} · ${_devices(e.value.length)}',
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final b in (e.value.toSet().toList()..sort()))
                        PillTag(
                          '$b',
                          filled: minB > 0 && b < minB,
                          color: minB > 0 && b < minB ? HubColors.danger : null,
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, c) => scrollOrColumn(widget.embedded, [
        if (_working) ...[
          LinearProgressIndicator(minHeight: 2),
          SizedBox(height: 10),
        ],
        if (c.maxWidth >= 760)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: maint),
              SizedBox(width: 14),
              Expanded(child: version),
            ],
          )
        else ...[
          maint,
          SizedBox(height: 14),
          version,
        ],
      ]),
    );
  }
}

String _platformAr(String p) => switch (p.toLowerCase()) {
  'android' => 'أندرويد',
  'ios' => 'آيفون',
  'windows' => 'ويندوز',
  'macos' => 'ماك',
  'linux' => 'لينكس',
  'web' => 'متصفح',
  _ => p,
};

String _devices(int n) => switch (n) {
  1 => 'جهاز واحد',
  2 => 'جهازين',
  _ => '$n أجهزة',
};

// ================================================================ backups

/// «النسخ الاحتياطي» of this shop: the hub's `shop_backups` rows for it
/// (license, plan, staff, tools, app config), a backup now, copy as JSON,
/// «رجّع» (pick what to bring back, see the difference first) and
/// «سجل التغييرات» with «تراجع» (REFERENCE §35).
class ShopBackupsTab extends StatefulWidget {
  const ShopBackupsTab({
    super.key,
    required this.shop,
    required this.hub,
    required this.link,
    this.embedded = false,
    this.onChanged,
  });
  final HubShop shop;
  final SupabaseClient? hub;
  final ShopLink? link;

  /// Inside a page that already scrolls: a plain column.
  final bool embedded;

  /// After a restore or an undo changed the shop (the page reloads).
  final VoidCallback? onChanged;
  @override
  State<ShopBackupsTab> createState() => _ShopBackupsTabState();
}

class _ShopBackupsTabState extends State<ShopBackupsTab> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  late Future<List<Map<String, dynamic>>> _h = _loadHistory();
  bool _taking = false, _working = false;

  bool get _preview => widget.hub == null || widget.link == null;

  @override
  void initState() {
    super.initState();
    UndoStack.changed.addListener(_onUndo);
  }

  @override
  void dispose() {
    UndoStack.changed.removeListener(_onUndo);
    super.dispose();
  }

  // The arrows in the page head changed the shop: show the new history.
  void _onUndo() {
    if (!mounted || _working) return;
    setState(() {
      _h = _loadHistory();
    });
  }

  Future<List<Map<String, dynamic>>> _load() async {
    if (widget.hub == null) {
      return [
        for (final b in previewBackups)
          if (b['shop_id'] == widget.shop.id) b,
      ];
    }
    return List<Map<String, dynamic>>.from(
      await widget.hub!
          .from('shop_backups')
          .select('id, shop_id, taken_at, kind:data->>kind')
          .eq('shop_id', widget.shop.id)
          .order('taken_at', ascending: false)
          .limit(30),
    );
  }

  Future<List<Map<String, dynamic>>> _loadHistory() async {
    if (!HubPrefs.admin) return const [];
    if (widget.hub == null) {
      final rows = previewHistory();
      UndoStack.of(widget.shop.id)
          .seed([for (final r in rows.reversed) ?UndoEntry.fromAudit(r)]);
      return rows;
    }
    return loadHistory(widget.hub!, widget.shop.id);
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      _f = _load();
      _h = _loadHistory();
    });
  }

  Future<void> _take() async {
    if (_preview) return _snack(context, 'هذه معاينة، لا يوجد خادم');
    if (blockedByReadOnly(context, 'care.backup')) return;
    setState(() => _taking = true);
    try {
      final data = await shopSettingsBackup(widget.link!);
      if (data == null) {
        if (mounted) _snack(context, 'المحل غير متصل، لم تُنشأ نسخة');
      } else {
        await widget.hub!.from('shop_backups').insert({
          'shop_id': widget.shop.id,
          'data': data,
        });
        await _audit(widget.hub!, 'backup', widget.shop.id);
        if (mounted) _snack(context, 'حُفظت نسخة');
      }
    } catch (e) {
      if (mounted) _snack(context, shopError(e));
    }
    if (mounted) setState(() => _taking = false);
    _refresh();
  }

  Future<Map<String, dynamic>> _data(Map<String, dynamic> b) async {
    if (widget.hub == null) return previewBackupData(b['id']);
    final r = await widget.hub!
        .from('shop_backups')
        .select('data')
        .eq('id', b['id'])
        .single();
    return (r['data'] as Map).cast();
  }

  Future<void> _copy(Map<String, dynamic> b) async {
    if (widget.hub == null) {
      return _snack(context, 'هذه معاينة، لا توجد نسخة حقيقية');
    }
    try {
      final data = await _data(b);
      await Clipboard.setData(
        ClipboardData(text: const JsonEncoder.withIndent('  ').convert(data)),
      );
      if (mounted) _snack(context, 'نُسخت النسخة (JSON)');
    } catch (e) {
      if (mounted) _snack(context, 'تعذّر النسخ: $e');
    }
  }

  /// «رجّع»: shows what differs, then puts the picked parts back. A backup
  /// of the shop as it is now («قبل ترجيع») is taken first.
  Future<void> _restore(Map<String, dynamic> b) async {
    if (!_preview && blockedByReadOnly(context)) return;
    setState(() => _working = true);
    try {
      final target = await _data(b);
      final now = _preview
          ? previewSnapshotNow()
          : await shopSnapshot(widget.link!);
      if (now == null) {
        if (mounted) _snack(context, 'المحل غير متصل');
        return;
      }
      if (!mounted) return;
      final pick = await showModalBottomSheet<Set<String>>(
        context: context,
        isScrollControlled: true,
        backgroundColor: HubColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (_) => RestoreSheet(
          title: 'ترجيع نسخة ${fmtDate(b['taken_at'])}',
          now: now,
          target: target,
        ),
      );
      if (pick == null || pick.isEmpty || !mounted) return;
      if (_preview) return _snack(context, 'هذه معاينة، لم يتغير شيء');
      final hub = widget.hub!, l = widget.link!;
      await hub.from('shop_backups').insert({
        'shop_id': widget.shop.id,
        'data': {...now, 'kind': 'before_restore'},
      });
      await applySnapshot(l, now, target, pick);
      final after = await shopSnapshot(l, sections: pick);
      await l.logChange(
        'restore',
        {'backup_id': b['id'], 'taken_at': b['taken_at']},
        UndoEntry(
          label: 'ترجيع نسخة',
          sections: pick.toList(),
          before: pickSections(now, pick),
          after: pickSections(after ?? target, pick),
        ),
      );
      if (mounted) _snack(context, 'استُعيدت النسخة ✓ (ويمكنك التراجع من ↶)');
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) _snack(context, shopError(e));
    } finally {
      if (mounted) setState(() => _working = false);
      _refresh();
    }
  }

  /// «تراجع» on a row of «سجل التغييرات».
  Future<void> _undoRow(UndoEntry e) async {
    if (_preview) return _snack(context, 'هذه معاينة، لم يتغير شيء');
    if (blockedByReadOnly(context)) return;
    setState(() => _working = true);
    final err = await applyUndo(widget.link!, e, push: true);
    if (mounted) {
      setState(() => _working = false);
      _snack(context, err == null ? 'استُعيد: ${e.label} ✓' : 'تعذّر: $err');
    }
    if (err == null) widget.onChanged?.call();
    _refresh();
  }

  static String _kind(Object? k) => switch (k) {
    'auto' => 'تلقائية',
    'manual' => 'يدوية',
    'before_restore' => 'قبل ترجيع',
    _ => '',
  };

  @override
  Widget build(BuildContext context) => scrollOrColumn(widget.embedded, [
    if (_working) ...[
      LinearProgressIndicator(minHeight: 2),
      SizedBox(height: 10),
    ],
    Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cardTitle(
            'نسخ إعدادات ${widget.shop.name}',
            trailing: ShopFillPill(
              _taking ? 'جارٍ الأخذ…' : 'خذ نسخة الآن',
              onPressed: _taking ? null : _take,
            ),
          ),
          mutedText(
            'فيها: الترخيص والخطة، الموظفين وصلاحياتهن، الأدوات، وإعدادات التطبيق. '
            'لا تضم المبيعات ولا الزبائن. تُنشأ تلقائياً مرة يومياً عند فتح القاعدة، ولا تُمسح.',
          ),
          SizedBox(height: 12),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _f,
            builder: (context, snap) {
              if (snap.hasError) {
                return mutedText('تعذّر جلب النسخ من القاعدة');
              }
              if (!snap.hasData) {
                return Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snap.data!.isEmpty) return mutedText('لا توجد نسخ بعد');
              return Column(
                children: [
                  for (final b in snap.data!)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(Icons.backup_outlined, color: HubColors.line),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                text: fmtDate(b['taken_at']),
                                children: [
                                  if (_kind(b['kind']).isNotEmpty)
                                    TextSpan(
                                      text: ' · ${_kind(b['kind'])}',
                                      style: TextStyle(
                                        color: HubColors.label,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (HubPrefs.admin) ...[
                          ShopFillPill(
                            'استعادة',
                            onPressed: _working ? null : () => _restore(b),
                          ),
                          SizedBox(width: 6),
                          OutlinePill('انسخ', onPressed: () => _copy(b)),
                          ],
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
    // Undoing and putting back is the admin's.
    if (HubPrefs.admin) ...[
    SizedBox(height: 12),
    Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cardTitle('سجل التغييرات'),
          mutedText('لأي تغيير بالخطأ: «تراجع» هنا، أو ↶ أعلى الصفحة.'),
          SizedBox(height: 8),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _h,
            builder: (context, snap) {
              if (snap.hasError) return mutedText('تعذّر جلب السجل');
              if (!snap.hasData) {
                return Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snap.data!.isEmpty) return mutedText('لا توجد تغييرات بعد');
              return Column(
                children: [for (final r in snap.data!) _historyRow(r)],
              );
            },
          ),
        ],
      ),
    ),
    ],
  ]);

  Widget _historyRow(Map<String, dynamic> r) {
    final e = UndoEntry.fromAudit(r);
    final lines = e?.lines ?? const <DiffLine>[];
    final dim = e == null;
    return Opacity(
      opacity: dim ? 0.5 : 1,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: HubColors.edge)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    actionLabel('${r['action']}'),
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  for (final d in lines.take(3)) DiffText(d),
                  if (lines.length > 3)
                    mutedText('و${lines.length - 3} تغييرات أخرى'),
                  Text(
                    fmtDate(r['at']),
                    style: TextStyle(color: HubColors.label, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            if (e == null)
              mutedText('لا يمكن استعادته')
            else
              OutlinePill(
                'تراجع',
                small: true,
                onPressed: _working ? null : () => _undoRow(e),
              ),
          ],
        ),
      ),
    );
  }
}

/// One line of a difference: «what: now ← back to» (old red, new green).
class DiffText extends StatelessWidget {
  const DiffText(this.d, {super.key});
  final DiffLine d;
  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      style: TextStyle(color: HubColors.label, fontSize: 12.5, height: 1.6),
      children: [
        TextSpan(text: d.what),
        if (d.from != null || d.to != null) ...[
          TextSpan(text: ': '),
          TextSpan(
            text: d.from!.isEmpty ? 'فاضي' : d.from,
            style: TextStyle(color: HubColors.danger),
          ),
          TextSpan(text: ' ← '),
          TextSpan(
            text: d.to!.isEmpty ? 'فاضي' : d.to,
            style: TextStyle(color: HubColors.sage),
          ),
        ],
      ],
    ),
  );
}

/// «ترجيع نسخة»: each part with what would change; pops the picked parts.
class RestoreSheet extends StatefulWidget {
  const RestoreSheet({
    super.key,
    required this.title,
    required this.now,
    required this.target,
  });
  final String title;
  final Map<String, dynamic> now, target;
  @override
  State<RestoreSheet> createState() => _RestoreSheetState();
}

class _RestoreSheetState extends State<RestoreSheet> {
  // Parts with a difference start picked.
  late final Set<String> _pick = {
    for (final (s, _) in restoreSections)
      if (hasSection(widget.target, s) &&
          diffSection(s, widget.now, widget.target).isNotEmpty)
        s,
  };

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 4),
              mutedText('حدّد ما تريد استعادته. ما لم تحدده يبقى كما هو الآن.'),
              SizedBox(height: 8),
              for (final (s, name) in restoreSections) _part(s, name),
              Container(
                margin: EdgeInsets.symmetric(vertical: 12),
                padding: EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: HubColors.card2,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: mutedText(
                  'قبل الاستعادة تُؤخذ نسخة من الوضع الحالي («قبل ترجيع»)، '
                  'فإذا غيّرت رأيك استعدتها، أو اضغط ↶. كلمات السر لا تتغير.',
                ),
              ),
              SizedBox(
                height: 48,
                child: FilledButton(
                  key: ValueKey('restorePicked'),
                  onPressed: _pick.isEmpty
                      ? null
                      : () => Navigator.pop(context, _pick),
                  style: FilledButton.styleFrom(shape: StadiumBorder()),
                  child: Text(
                    _pick.isEmpty
                        ? 'لا يوجد ما تختاره'
                        : 'استعادة المحدد (${_pick.length})',
                  ),
                ),
              ),
              SizedBox(height: 8),
              SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    shape: StadiumBorder(),
                    foregroundColor: HubColors.text,
                  ),
                  child: Text('إلغاء'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _part(String s, String name) {
    final has = hasSection(widget.target, s);
    final lines = has ? diffSection(s, widget.now, widget.target) : const [];
    final can = has && lines.isNotEmpty;
    return Container(
      padding: EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: HubColors.edge)),
      ),
      child: Opacity(
        opacity: can ? 1 : 0.5,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              key: ValueKey('restore_$s'),
              value: _pick.contains(s),
              onChanged: can
                  ? (v) => setState(
                      () => v == true ? _pick.add(s) : _pick.remove(s),
                    )
                  : null,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: TextStyle(fontWeight: FontWeight.w600)),
                  if (!has)
                    mutedText('غير موجود في هذه النسخة (نسخة قديمة)')
                  else if (lines.isEmpty)
                    mutedText('كما هو الآن')
                  else
                    for (final d in lines) DiffText(d),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ================================================================ notes

/// «ملاحظات الدعم»: the hub's `shop_notes` for this shop (same table as the
/// «ملاحظات وتواصل» tool), newest first, and a new note.
class ShopNotesTab extends StatefulWidget {
  const ShopNotesTab({
    super.key,
    required this.shop,
    required this.hub,
    this.embedded = false,
  });
  final HubShop shop;
  final SupabaseClient? hub;

  /// Inside a page that already scrolls: a plain column.
  final bool embedded;
  @override
  State<ShopNotesTab> createState() => _ShopNotesTabState();
}

class _ShopNotesTabState extends State<ShopNotesTab> {
  final _c = TextEditingController();
  late Future<List<Map<String, dynamic>>> _f = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    if (widget.hub == null) return previewNotes;
    return List<Map<String, dynamic>>.from(
      await widget.hub!
          .from('shop_notes')
          .select()
          .eq('shop_id', widget.shop.id)
          .order('created_at', ascending: false),
    );
  }

  Future<void> _add({String? audio, String? mime}) async {
    if (widget.hub == null) return _snack(context, 'هذه معاينة، لا يوجد خادم');
    if (blockedByReadOnly(context, 'shop.notes')) return;
    var t = _c.text.trim();
    if (t.isEmpty && audio != null) t = 'ملاحظة صوتية';
    if (t.isEmpty) return;
    try {
      await widget.hub!.from('shop_notes').insert({
        'shop_id': widget.shop.id,
        'body': t,
        'audio': ?audio,
        'audio_mime': ?mime,
      });
      _c.clear();
      if (mounted) _snack(context, 'أُضيفت الملاحظة');
    } catch (e) {
      if (mounted) _snack(context, 'لم تُحفظ: $e');
    }
    if (mounted) setState(() => _f = _load());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => scrollOrColumn(widget.embedded, [
    Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cardTitle('ملاحظات الدعم'),
          mutedText('تراها أنت فقط، ولا تصل إلى المحل'),
          SizedBox(height: 8),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _f,
            builder: (context, snap) {
              if (snap.hasError) {
                return mutedText('تعذّر جلب الملاحظات من القاعدة');
              }
              if (!snap.hasData) {
                return Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snap.data!.isEmpty) return mutedText('لا توجد ملاحظات بعد');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final n in snap.data!)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${n['body']}',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          mutedText(fmtDate(n['created_at'])),
                          if (n['audio'] != null)
                            VoicePlay(
                              base64: '${n['audio']}',
                              mime: '${n['audio_mime'] ?? 'audio/mp4'}',
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          SizedBox(height: 12),
          TextField(
            controller: _c,
            minLines: 2,
            maxLines: 4,
            decoration: ovalInput('أضف ملاحظة').copyWith(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(color: HubColors.outline, width: 1.4),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(color: HubColors.outline, width: 1.4),
              ),
            ),
          ),
          SizedBox(height: 10),
          Row(
            children: [
              ShopFillPill('أضف', onPressed: _add),
              const SizedBox(width: 8),
              VoiceRecordButton(
                onDone: (audio, mime) => _add(audio: audio, mime: mime),
              ),
            ],
          ),
        ],
      ),
    ),
  ]);
}
