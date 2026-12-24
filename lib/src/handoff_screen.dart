import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'handoff.dart';
import 'shop_link.dart';
import 'theme.dart';
import 'tool_screens_2.dart';
import 'tools_section.dart';
import 'widgets.dart';

// «ملف تسليم محل جديد» (REFERENCE.md §23), stage 1: demo mode only.
// Built from the hub's existing pieces (Panel, PillTabs, IconCapsule,
// PillTag, pillInput): no new look.

class HandoffScreen extends StatefulWidget {
  HandoffScreen({
    super.key,
    this.hub,
    this.shops = const [],
    HandoffStore? store,
  }) : store = store ?? MemoryHandoffStore();
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final HandoffStore store;
  @override
  State<HandoffScreen> createState() => _HandoffScreenState();
}

class _HandoffScreenState extends State<HandoffScreen> {
  int _i = 0;
  HandoffFile? _f;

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
    }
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
    final f = _f;
    return ToolFrame2('ملف تسليم محل جديد', [
      muted(
        'لكل محل جديد: التطبيق نفسه + أسلاكه (§23). الضغط على السلك يعلّمه منجزاً أو ناقصاً، والقلم لإضافة ملاحظة.',
      ),
      if (_demo) ...[
        SizedBox(height: 6),
        muted('وضع تجريبي: لا تُحفظ العلامات على الخادم.'),
      ],
      SizedBox(height: 14),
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
          for (final w in handoffWires) _row(f, w),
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

  Widget _row(HandoffFile f, HandoffWire w) {
    final s = f.of(w.id);
    return Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: Material(
        color: HubColors.card,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          key: ValueKey('wire_${w.id}'),
          borderRadius: BorderRadius.circular(28),
          onTap: () => _set(f.toggle(w.id, DateTime.now())),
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
                      Text(
                        w.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 2),
                      muted(w.hint),
                      if (s.note.isNotEmpty) ...[
                        SizedBox(height: 4),
                        Text(
                          '📝 ${s.note}',
                          style: TextStyle(fontSize: 13, color: HubColors.text),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(width: 8),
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
    );
  }

  IconData _icon(String id) => switch (id) {
    'folder' => Icons.folder_outlined,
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
