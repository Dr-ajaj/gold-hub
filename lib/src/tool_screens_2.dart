import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shop_link.dart';
import 'theme.dart';
import 'widgets.dart';

// Hub-only tools (tables in the hub's own server, migration v003).

class _Frame extends StatelessWidget {
  const _Frame(this.title, this.children, {this.action});
  final String title;
  final List<Widget> children;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(padding: const EdgeInsets.all(20), children: children),
      ),
    ),
    floatingActionButton: action,
  );
}

Widget _muted(String t) =>
    Text(t, style: const TextStyle(color: HubColors.label, fontSize: 13));

InputDecoration _pillInput(String hint) => InputDecoration(
  hintText: hint,
  filled: true,
  fillColor: HubColors.bg,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(22),
    borderSide: const BorderSide(color: HubColors.outline),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(22),
    borderSide: const BorderSide(color: HubColors.outline, width: 1.4),
  ),
);

/// Small form dialog: returns the typed values or null.
Future<List<String>?> _ask(
  BuildContext context,
  String title,
  List<String> hints, {
  List<String> initial = const [],
}) async {
  final cs = [
    for (var i = 0; i < hints.length; i++)
      TextEditingController(text: i < initial.length ? initial[i] : ''),
  ];
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: HubColors.bg,
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < hints.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: cs[i],
                decoration: _pillInput(hints[i]),
                maxLines: hints[i].startsWith('نص') ? 4 : 1,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(110, 46)),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
  final v = [for (final c in cs) c.text.trim()];
  for (final c in cs) {
    c.dispose();
  }
  return ok == true ? v : null;
}

String _day(Object? v) => '${v ?? '—'}'.split('T').first;

// ---------------------------------------------------------------- payments

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({
    super.key,
    this.hub,
    this.shops = const [],
    this.preview,
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;

  /// Preview: (billing rows, payment rows).
  final (List<Map<String, dynamic>>, List<Map<String, dynamic>>)? preview;
  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  late Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _f =
      _load();

  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>
  _load() async {
    if (widget.preview != null) return widget.preview!;
    final h = widget.hub!;
    final b = List<Map<String, dynamic>>.from(await h.from('billing').select());
    final p = List<Map<String, dynamic>>.from(
      await h
          .from('payments')
          .select()
          .order('paid_on', ascending: false)
          .limit(200),
    );
    return (b, p);
  }

  Future<void> _addPayment(HubShop s, Map<String, dynamic>? bill) async {
    final v = await _ask(
      context,
      'دفعة جديدة · ${s.name}',
      ['المبلغ', 'العملة', 'ملاحظة (مثلاً: اشتراك كانون الثاني)'],
      initial: ['${bill?['amount'] ?? ''}', '${bill?['currency'] ?? 'USD'}'],
    );
    final amount = double.tryParse(v?[0] ?? '');
    if (v == null || amount == null || widget.hub == null) return;
    await widget.hub!.from('payments').insert({
      'shop_id': s.id,
      'amount': amount,
      'currency': v[1].isEmpty ? 'USD' : v[1].toUpperCase(),
      'period_note': v[2],
    });
    await widget.hub!.from('audit_log').insert({
      'action': 'payment',
      'shop_id': s.id,
      'detail': {'amount': amount, 'currency': v[1]},
    });
    setState(() => _f = _load());
  }

  Future<void> _editDue(HubShop s, Map<String, dynamic>? bill) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse('${bill?['next_due']}') ?? DateTime.now(),
      firstDate: DateTime(2025),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    final v = await _ask(
      context,
      'المبلغ المعتاد · ${s.name}',
      ['المبلغ', 'العملة'],
      initial: ['${bill?['amount'] ?? ''}', '${bill?['currency'] ?? 'USD'}'],
    );
    if (v == null || widget.hub == null) return;
    await widget.hub!.from('billing').upsert({
      'shop_id': s.id,
      'next_due': _day(picked.toIso8601String()),
      'amount': double.tryParse(v[0]),
      'currency': v[1].isEmpty ? 'USD' : v[1].toUpperCase(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    setState(() => _f = _load());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _f,
    builder: (context, snap) {
      if (!snap.hasData) {
        return _Frame('الدفعات والتذكير', [
          snap.hasError
              ? Panel(child: _muted('ما زبط التحميل'))
              : const Center(child: CircularProgressIndicator()),
        ]);
      }
      final (bills, pays) = snap.data!;
      final today = DateTime.now();
      return _Frame('الدفعات والتذكير', [
        for (final s in widget.shops)
          ...() {
            final bill = bills.where((b) => b['shop_id'] == s.id).firstOrNull;
            final due = DateTime.tryParse('${bill?['next_due']}');
            final days = due == null
                ? null
                : due
                      .difference(DateTime(today.year, today.month, today.day))
                      .inDays;
            final mine = pays
                .where((p) => p['shop_id'] == s.id)
                .take(5)
                .toList();
            return [
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          s.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        if (days != null)
                          PillTag(
                            days < 0
                                ? 'متأخر ${-days} يوم'
                                : days == 0
                                ? 'مستحق اليوم'
                                : 'باقي $days يوم',
                            color: days <= 0
                                ? HubColors.danger
                                : days <= 7
                                ? HubColors.line
                                : HubColors.sage,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    _muted(
                      due == null
                          ? 'ما في موعد دفعة محدد'
                          : 'الدفعة الجاية: ${_day(bill?['next_due'])} · ${bill?['amount'] ?? '—'} ${bill?['currency'] ?? ''}',
                    ),
                    const SizedBox(height: 10),
                    for (final p in mine)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check_circle_outline,
                              size: 18,
                              color: HubColors.sage,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${p['amount']} ${p['currency']}${(p['period_note'] ?? '').toString().isEmpty ? '' : ' · ${p['period_note']}'}',
                              ),
                            ),
                            _muted(_day(p['paid_on'])),
                          ],
                        ),
                      ),
                    if (mine.isEmpty) _muted('لسا ما في دفعات مسجّلة'),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 50,
                            child: FilledButton(
                              onPressed: () => _addPayment(s, bill),
                              child: const Text('سجّل دفعة'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 50,
                            child: OutlinePill(
                              'موعد الدفعة',
                              onPressed: () => _editDue(s, bill),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ];
          }(),
      ]);
    },
  );
}

// ---------------------------------------------------------------- notes

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<Map<String, dynamic>>? preview;
  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  int _i = 0;
  final _c = TextEditingController();
  late Future<List<Map<String, dynamic>>> _f = _load();

  HubShop? get _shop => widget.shops.isEmpty ? null : widget.shops[_i];

  Future<List<Map<String, dynamic>>> _load() async {
    if (widget.preview != null) return widget.preview!;
    final s = _shop;
    if (s == null) return const [];
    return List<Map<String, dynamic>>.from(
      await widget.hub!
          .from('shop_notes')
          .select()
          .eq('shop_id', s.id)
          .order('created_at', ascending: false),
    );
  }

  Future<void> _add() async {
    final t = _c.text.trim();
    if (t.isEmpty || widget.hub == null || _shop == null) return;
    await widget.hub!.from('shop_notes').insert({
      'shop_id': _shop!.id,
      'body': t,
    });
    _c.clear();
    setState(() => _f = _load());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Frame('ملاحظات وتواصل', [
    PillTabs(
      labels: [for (final s in widget.shops) s.name],
      index: _i,
      onTap: (i) => setState(() {
        _i = i;
        _f = _load();
      }),
    ),
    const SizedBox(height: 14),
    TextField(
      controller: _c,
      minLines: 2,
      maxLines: 4,
      decoration: _pillInput('ملاحظة جديدة: اتصال، طلب، شي لازم تتذكره…'),
    ),
    const SizedBox(height: 10),
    SizedBox(
      height: 50,
      child: FilledButton(onPressed: _add, child: const Text('ضيف الملاحظة')),
    ),
    const SizedBox(height: 16),
    FutureBuilder<List<Map<String, dynamic>>>(
      future: _f,
      builder: (context, snap) {
        if (!snap.hasData)
          return const Center(child: CircularProgressIndicator());
        if (snap.data!.isEmpty)
          return Panel(child: _muted('لسا ما في ملاحظات'));
        return Column(
          children: [
            for (final n in snap.data!)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${n['body']}'),
                      const SizedBox(height: 6),
                      _muted(fmtDate(n['created_at'])),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  ]);
}

// ---------------------------------------------------------------- templates

class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({super.key, this.hub, this.preview});
  final SupabaseClient? hub;
  final List<Map<String, dynamic>>? preview;
  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

/// Reads the saved templates (used by the broadcast screen too).
Future<List<Map<String, dynamic>>> loadTemplates(SupabaseClient hub) async =>
    List<Map<String, dynamic>>.from(
      await hub.from('message_templates').select().order('title'),
    );

class _TemplatesScreenState extends State<TemplatesScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() async =>
      widget.preview ?? await loadTemplates(widget.hub!);

  Future<void> _edit([Map<String, dynamic>? t]) async {
    final v = await _ask(context, t == null ? 'قالب جديد' : 'تعديل القالب', [
      'العنوان',
      'نص الرسالة',
    ], initial: t == null ? const [] : ['${t['title']}', '${t['body']}']);
    if (v == null || v[0].isEmpty || v[1].isEmpty || widget.hub == null) return;
    final row = {'title': v[0], 'body': v[1]};
    if (t == null) {
      await widget.hub!.from('message_templates').insert(row);
    } else {
      await widget.hub!.from('message_templates').update(row).eq('id', t['id']);
    }
    setState(() => _f = _load());
  }

  Future<void> _delete(Map<String, dynamic> t) async {
    if (widget.hub == null ||
        !await confirmDialog(context, 'احذف القالب؟', '${t['title']}')) {
      return;
    }
    await widget.hub!.from('message_templates').delete().eq('id', t['id']);
    setState(() => _f = _load());
  }

  @override
  Widget build(BuildContext context) => _Frame('قوالب الرسائل', [
    _muted('القوالب بتطلع بشاشة «رسائل وثيمات وإقفال» لتبعتها بكبسة.'),
    const SizedBox(height: 12),
    SizedBox(
      height: 50,
      child: FilledButton(onPressed: _edit, child: const Text('قالب جديد')),
    ),
    const SizedBox(height: 16),
    FutureBuilder<List<Map<String, dynamic>>>(
      future: _f,
      builder: (context, snap) {
        if (!snap.hasData)
          return const Center(child: CircularProgressIndicator());
        if (snap.data!.isEmpty) return Panel(child: _muted('لسا ما في قوالب'));
        return Column(
          children: [
            for (final t in snap.data!)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  padding: const EdgeInsets.fromLTRB(18, 14, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${t['title']}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      _muted('${t['body']}'),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => _edit(t),
                            child: const Text('تعديل'),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: HubColors.danger,
                            ),
                            onPressed: () => _delete(t),
                            child: const Text('حذف'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  ]);
}

// ---------------------------------------------------------------- audit log

class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<Map<String, dynamic>>? preview;
  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

String auditActionAr(Object? a) => switch (a) {
  'connect' => 'اتصال بالسيرفر',
  'set_license' => 'تعديل الترخيص',
  'set_pause' => 'إيقاف/تشغيل',
  'set_owner_message' => 'رسالة للمالك',
  'set_lock_grace' => 'مهلة',
  'set_theme' => 'ثيم',
  'set_block' => 'حظر موظف',
  'payment' => 'دفعة',
  _ => '$a',
};

/// CSV of audit rows (Excel opens it; UTF-8 BOM for Arabic).
String auditCsv(List<Map<String, dynamic>> rows, Map<String, String> names) {
  String q(Object? v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
  return '﻿${[
    'التاريخ,المحل,العملية,التفاصيل',
    for (final r in rows) [q(fmtDate(r['at'])), q(names[r['shop_id']] ?? r['shop_id']), q(auditActionAr(r['action'])), q(r['detail'])].join(','),
  ].join('\r\n')}';
}

class _AuditScreenState extends State<AuditScreen> {
  int _i = 0; // 0 = all shops
  late final Future<List<Map<String, dynamic>>> _f = _load();

  Future<List<Map<String, dynamic>>> _load() async =>
      widget.preview ??
      List<Map<String, dynamic>>.from(
        await widget.hub!
            .from('audit_log')
            .select()
            .order('at', ascending: false)
            .limit(1000),
      );

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _f,
    builder: (context, snap) {
      final names = {for (final s in widget.shops) s.id: s.name};
      final rows = [
        for (final r in snap.data ?? const <Map<String, dynamic>>[])
          if (_i == 0 || r['shop_id'] == widget.shops[_i - 1].id) r,
      ];
      return _Frame('السجل والتصدير', [
        PillTabs(
          labels: ['الكل', for (final s in widget.shops) s.name],
          index: _i,
          onTap: (i) => setState(() => _i = i),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 50,
          child: OutlinePill(
            'انسخ السجل (CSV لـ Excel)',
            onPressed: rows.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(
                      ClipboardData(text: auditCsv(rows, names)),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: HubColors.line,
                          content: Text(
                            'انتسخ ${rows.length} سطر، الصقه بـ Excel',
                          ),
                        ),
                      );
                    }
                  },
          ),
        ),
        const SizedBox(height: 14),
        if (!snap.hasData)
          const Center(child: CircularProgressIndicator())
        else if (rows.isEmpty)
          Panel(child: _muted('لسا ما في عمليات'))
        else
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.circle,
                          size: 8,
                          color: HubColors.sage,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${auditActionAr(r['action'])} · ${names[r['shop_id']] ?? ''}',
                          ),
                        ),
                        _muted(fmtDate(r['at'])),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ]);
    },
  );
}
