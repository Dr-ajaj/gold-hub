import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'handoff.dart';
import 'handoff_checks.dart';
import 'shop_link.dart';
import 'raised.dart';
import 'theme.dart';
import 'tool_screens_2.dart';
import 'tools_section.dart';
import 'widgets.dart';

// «ملف تسليم محل جديد» (REFERENCE.md §23, §59).
// Built from the hub's existing pieces (Panel, PillTabs, IconCapsule,
// PillTag, pillInput): no new look.

class HandoffScreen extends StatefulWidget {
  HandoffScreen({
    super.key,
    this.hub,
    this.shops = const [],
    HandoffStore? store,
    this.checker,
  }) : store = store ?? MemoryHandoffStore();
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final HandoffStore store;

  /// Null = demo: the automatic wires show what the store holds.
  final HandoffChecker? checker;
  @override
  State<HandoffScreen> createState() => _HandoffScreenState();
}

class _HandoffScreenState extends State<HandoffScreen> {
  int _i = 0;
  HandoffFile? _f;
  Map<String, CheckResult> _checks = const {};
  bool _checking = false;
  String? _running;

  /// The saved file with the automatic wires as they were just checked.
  HandoffFile? get _view {
    var v = _f;
    if (v == null || widget.checker == null) return v;
    for (final w in handoffWires.where((w) => w.auto)) {
      v = v!.withWire(
        w.id,
        v.of(w.id).copyWith(done: _checks[w.id]?.done ?? false),
      );
    }
    return v;
  }

  HubShop? get _shop => widget.shops.isEmpty ? null : widget.shops[_i];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String? _err;

  bool get _demo => widget.store is MemoryHandoffStore;

  Future<void> _load() async {
    final s = _shop;
    if (s == null) return;
    try {
      final f = await widget.store.load(s.id);
      if (!mounted) return;
      setState(() {
        _f = f;
        _err = null;
      });
    } catch (e) {
      if (mounted) setState(() => _err = 'تعذّر التحميل: $e');
      return;
    }
    await _check();
  }

  Future<void> _check() async {
    final s = _shop, c = widget.checker;
    if (s == null || c == null) return;
    setState(() {
      _checking = true;
      _checks = const {};
    });
    Map<String, CheckResult> r = const {};
    try {
      r = await c.check(s);
    } catch (e) {
      if (mounted) setState(() => _err = 'تعذّر الفحص: $e');
    }
    // Another shop was picked meanwhile.
    if (!mounted || _shop?.id != s.id) return;
    setState(() {
      _checks = r;
      _checking = false;
    });
  }

  Future<void> _run(HandoffWire w) async {
    final s = _shop!, c = widget.checker;
    if (_running != null || blockedByReadOnly(context)) return;
    if (!await confirmDialog(
      context,
      '${w.title}: ${s.name}',
      handoffActions[w.id]!,
    )) {
      return;
    }
    if (c == null || !mounted) return;
    setState(() => _running = w.id);
    final why = await c.run(s, w.id);
    if (!mounted) return;
    setState(() {
      _running = null;
      _err = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: why == null ? HubColors.line : HubColors.danger,
        content: Text(why ?? '${w.title}: تم ✓'),
      ),
    );
    await _check();
  }

  Future<void> _set(HandoffFile f) async {
    if (!_demo && blockedByReadOnly(context)) return;
    final old = _f;
    setState(() {
      _f = f;
      _err = null;
    });
    try {
      await widget.store.save(f);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _f = old;
        _err = 'لم يُحفظ: $e';
      });
    }
  }

  Future<void> _note(HandoffWire w) async {
    final r = await askForm(
      context,
      w.title,
      ['ملاحظة (ما الناقص، ومن يجب أن ينفّذه…)'],
      initial: [_f!.of(w.id).note],
    );
    if (r == null) return;
    await _set(_f!.setNote(w.id, r.first, DateTime.now()));
  }

  @override
  Widget build(BuildContext context) {
    final f = _view;
    return ToolFrame2('ملف تسليم محل جديد', [
      if (widget.shops.isEmpty)
        Panel(child: muted('لا توجد محلات بعد'))
      else ...[
        PillTabs(
          labels: [for (final s in widget.shops) s.name],
          index: _i,
          onTap: (i) {
            setState(() {
              _i = i;
              _f = null;
              _checks = const {};
            });
            _load();
          },
        ),
        SizedBox(height: 14),
        if (_err != null)
          Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(_err!, style: TextStyle(color: HubColors.danger)),
          ),
        if (f == null && _err == null)
          Center(child: CircularProgressIndicator())
        else if (f != null) ...[
          _progress(f),
          SizedBox(height: 14),
          for (final (n, w) in handoffWires.indexed) ...[
            if (n == 0 || handoffWires[n - 1].group != w.group) _group(f, w),
            _row(f, w),
          ],
        ],
      ],
    ]);
  }

  Widget _progress(HandoffFile f) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _shop!.name,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            PillTag(f.summary, color: HubColors.line, filled: f.complete),
            if (_checking)
              Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              IconButton(
                tooltip: 'فحص الآن',
                icon: Icon(Icons.refresh, color: HubColors.line),
                onPressed: _check,
              ),
          ],
        ),
        SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: f.doneCount / f.total,
            minHeight: 8,
            color: HubColors.line,
            backgroundColor: HubColors.bg,
          ),
        ),
        SizedBox(height: 10),
        muted(
          f.next == null
              ? 'اكتملت جميع الأسلاك، المحل جاهز للتسليم ✓'
              : 'الخطوة الجاية: ${f.next!.title}',
        ),
      ],
    ),
  );

  Widget _group(HandoffFile f, HandoffWire first) {
    final all = handoffWires.where((w) => w.group == first.group);
    final done = all.where((w) => f.of(w.id).done).length;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(12, 8, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              first.group,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
          muted('${arabicDigits(done)} / ${arabicDigits(all.length)}'),
        ],
      ),
    );
  }

  Widget _row(HandoffFile f, HandoffWire w) {
    final s = f.of(w.id);
    final found = w.auto ? _checks[w.id]?.detail : null;
    final canRun = handoffActions.containsKey(w.id) && !s.done && !_checking;
    return Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: RaisedBox(radius: 28),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('wire_${w.id}'),
            borderRadius: BorderRadius.circular(28),
            onTap: w.auto
                ? _check
                : () => _set(_f!.toggle(w.id, DateTime.now())),
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(10, 10, 8, 10),
              child: Row(
                children: [
                  IconCapsule(
                    s.done ? Icons.check : _icon(w.id),
                    filled: s.done,
                    size: 44,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            text: w.title,
                            children: [
                              if (w.auto)
                                TextSpan(
                                  text: '  تلقائي',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w400,
                                    color: HubColors.line,
                                  ),
                                ),
                            ],
                          ),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 2),
                        muted(found ?? w.hint),
                        if (s.note.isNotEmpty) ...[
                          SizedBox(height: 4),
                          Text(
                            '📝 ${s.note}',
                            style: TextStyle(
                              fontSize: 13,
                              color: HubColors.text,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(width: 8),
                  if (_running == w.id)
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else if (canRun)
                    InkWell(
                      key: ValueKey('run_${w.id}'),
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => _run(w),
                      child: PillTag(
                        'تنفيذ',
                        color: HubColors.line,
                        filled: true,
                      ),
                    )
                  else
                    PillTag(
                      s.done ? 'تم' : 'ناقص',
                      color: s.done ? HubColors.line : HubColors.outline,
                      filled: s.done,
                    ),
                  IconButton(
                    tooltip: 'ملاحظة',
                    icon: Icon(Icons.edit_outlined, color: HubColors.line),
                    onPressed: () => _note(w),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _icon(String id) => switch (id) {
    'folder' => Icons.folder_outlined,
    'server_version' => Icons.upgrade,
    'email_sender' => Icons.mail_outline,
    'second_code' => Icons.phonelink_lock,
    'owner' => Icons.person_outline,
    'profile' => Icons.storefront_outlined,
    'plan' => Icons.workspace_premium_outlined,
    'contract' => Icons.description_outlined,
    'features' => Icons.widgets_outlined,
    'pieces' => Icons.diamond_outlined,
    'devices' => Icons.devices_outlined,
    'trial_data' => Icons.cleaning_services_outlined,
    'backup' => Icons.backup_outlined,
    'dev_access' => Icons.verified_user_outlined,
    'lock_test' => Icons.lock_outline,
    'server' => Icons.dns_outlined,
    'dev_email' => Icons.alternate_email,
    'site' => Icons.language,
    'firebase' => Icons.notifications_active_outlined,
    'android_key' => Icons.vpn_key_outlined,
    'first_release' => Icons.install_mobile_outlined,
    'ownership' => Icons.handshake_outlined,
    _ => Icons.circle_outlined,
  };
}
