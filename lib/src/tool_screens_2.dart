import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'hub_prefs.dart';
import 'shop_link.dart';
import 'shop_lists.dart';
import 'theme.dart';
import 'widgets.dart';

// Hub-only tools (tables in the hub's own server, migration v003).

class ToolFrame2 extends StatelessWidget {
  ToolFrame2(this.title, this.children, {this.action});
  final String title;
  final List<Widget> children;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: EmbeddedTool.of(context)
        ? null
        : AppBar(
            title: Text(title, style: TextStyle(fontWeight: FontWeight.w700)),
          ),
    body: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 900),
        child: ListView(padding: EdgeInsets.all(20), children: children),
      ),
    ),
    floatingActionButton: action,
  );
}

Widget muted(String t) =>
    Text(t, style: TextStyle(color: HubColors.label, fontSize: 13));

InputDecoration pillInput(String hint) => InputDecoration(
  hintText: hint,
  filled: true,
  fillColor: HubColors.bg,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(22),
    borderSide: BorderSide(color: HubColors.outline),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(22),
    borderSide: BorderSide(color: HubColors.outline, width: 1.4),
  ),
);

/// Small form dialog: returns the typed values or null.
Future<List<String>?> askForm(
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
              padding: EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: cs[i],
                decoration: pillInput(hints[i]),
                maxLines: hints[i].startsWith('نص') ? 4 : 1,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: Text('إلغاء'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: Size(110, 46)),
          onPressed: () => Navigator.pop(c, true),
          child: Text('حفظ'),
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

String dayOf(Object? v) => '${v ?? '—'}'.split('T').first;

/// «سجّل دفعة» of one shop (hub `payments` + audit). True when saved.
/// Same form and table as the «الدفعات والتذكير» tool.
Future<bool> recordPayment(
  BuildContext context,
  SupabaseClient? hub,
  HubShop s,
  Map<String, dynamic>? bill,
) async {
  if (blockedByReadOnly(context, 'money.pay')) return false;
  final v = await askForm(
    context,
    'دفعة جديدة · ${s.name}',
    [
      'المبلغ',
      'العملة',
      'مكان الدفع (نقداً، تحويل، حوالة…)',
      'ملاحظة (مثلاً: اشتراك 2027)',
    ],
    initial: ['${bill?['amount'] ?? ''}', '${bill?['currency'] ?? 'USD'}'],
  );
  final amount = double.tryParse(v?[0] ?? '');
  if (v == null || amount == null || hub == null) return false;
  final row = {
    'shop_id': s.id,
    'amount': amount,
    'currency': v[1].isEmpty ? 'USD' : v[1].toUpperCase(),
    'period_note': v[3],
  };
  final via = v[2].trim();
  try {
    await hub.from('payments').insert({
      ...row,
      if (via.isNotEmpty) 'paid_via': via,
    });
  } on PostgrestException catch (e) {
    // Server without v010 (no paid_via column): keep the place in the note.
    if (via.isEmpty || !e.message.contains('paid_via')) rethrow;
    await hub.from('payments').insert({
      ...row,
      'period_note': [via, v[3]].where((x) => x.isNotEmpty).join(' · '),
    });
  }
  await hub.from('audit_log').insert({
    'action': 'payment',
    'shop_id': s.id,
    'detail': {'amount': amount, 'currency': v[1]},
  });
  return true;
}

/// «موعد الدفعة» of one shop (hub `billing`). True when saved.
Future<bool> editPaymentDue(
  BuildContext context,
  SupabaseClient? hub,
  HubShop s,
  Map<String, dynamic>? bill,
) async {
  if (blockedByReadOnly(context, 'money.pay')) return false;
  final picked = await showDatePicker(
    context: context,
    initialDate: DateTime.tryParse('${bill?['next_due']}') ?? DateTime.now(),
    firstDate: DateTime(2025),
    lastDate: DateTime(2035),
  );
  if (picked == null || !context.mounted) return false;
  if (!HubPrefs.can('money.edit')) {
    // The amount belongs to «تعديل السعر والعقد».
    if (hub == null) return false;
    await hub.from('billing').upsert({
      'shop_id': s.id,
      'next_due': dayOf(picked.toIso8601String()),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    return true;
  }
  final v = await askForm(
    context,
    'المبلغ المعتاد · ${s.name}',
    ['المبلغ', 'العملة'],
    initial: ['${bill?['amount'] ?? ''}', '${bill?['currency'] ?? 'USD'}'],
  );
  if (v == null || hub == null) return false;
  await hub.from('billing').upsert({
    'shop_id': s.id,
    'next_due': dayOf(picked.toIso8601String()),
    'amount': double.tryParse(v[0]),
    'currency': v[1].isEmpty ? 'USD' : v[1].toUpperCase(),
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  });
  return true;
}

/// Bumps when a payment is deleted: the totals elsewhere read again.
final paymentsChanged = ValueNotifier<int>(0);

/// «حذف دفعة» (the admin's alone): asks, deletes the hub's `payments` row and
/// writes it down with what it was. True when it is gone.
Future<bool> deletePayment(
  BuildContext context,
  SupabaseClient? hub,
  HubShop s,
  Map<String, dynamic> p, {
  bool invoice = false,
}) async {
  if (blockedByReadOnly(context)) return false;
  void say(String t) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    }
  }

  final note = '${p['period_note'] ?? ''}'.trim();
  final ok = await confirmDialog(
    context,
    invoice ? 'حذف الفاتورة؟' : 'حذف الدفعة؟',
    '${s.name}: ${p['amount']} ${p['currency'] ?? 'USD'} بتاريخ ${dayOf(p['paid_on'])}'
        '${note.isEmpty ? '' : ' ($note)'}.\n\n'
        'الدفعة وفاتورتها سطر واحد: تُحذفان معاً من السجل ومن المجاميع، ولا يمكن '
        'التراجع. موعد الدفعة القادمة وترخيص المحل لا يتغيّران.',
  );
  if (!ok || !context.mounted) return false;
  if (hub == null) {
    say('هذه معاينة، لا يوجد خادم');
    return false;
  }
  try {
    final gone = await hub
        .from('payments')
        .delete()
        .eq('id', p['id'] as Object)
        .select('id');
    if (gone.isEmpty) {
      say('لم تُحذف: السطر غير موجود أو لا تملك الصلاحية');
      return false;
    }
  } catch (e) {
    say('تعذّر الحذف: $e');
    return false;
  }
  try {
    await hub.from('audit_log').insert({
      'action': 'payment_delete',
      'shop_id': s.id,
      'detail': {
        'id': p['id'],
        'amount': p['amount'],
        'currency': p['currency'],
        'paid_on': p['paid_on'],
        'note': note,
      },
    });
  } catch (_) {}
  paymentsChanged.value++;
  say('حُذفت');
  return true;
}

/// The small × of a payment.
Widget deletePaymentButton(Object? id, VoidCallback onTap) => Tooltip(
  message: 'حذف',
  child: InkWell(
    key: ValueKey('deletePayment_$id'),
    customBorder: const CircleBorder(),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(7),
      child: Icon(Icons.delete_outline, size: 18, color: HubColors.danger),
    ),
  ),
);

// ---------------------------------------------------------------- payments

class PaymentsScreen extends StatefulWidget {
  PaymentsScreen({super.key, this.hub, this.shops = const [], this.preview});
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
          .limit(1000),
    );
    return (b, p);
  }

  Future<void> _addPayment(HubShop s, Map<String, dynamic>? bill) async {
    if (await recordPayment(context, widget.hub, s, bill) && mounted) {
      setState(() => _f = _load());
    }
  }

  Future<void> _editDue(HubShop s, Map<String, dynamic>? bill) async {
    if (await editPaymentDue(context, widget.hub, s, bill) && mounted) {
      setState(() => _f = _load());
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _f,
    builder: (context, snap) {
      if (!snap.hasData) {
        return ToolFrame2('الدفعات والتذكير', [
          snap.hasError
              ? Panel(child: muted('تعذّر التحميل'))
              : Center(child: CircularProgressIndicator()),
        ]);
      }
      final (bills, pays) = snap.data!;
      final today = DateTime.now();
      return ToolFrame2('الدفعات والتذكير', [
        ShopGroups(
          shops: widget.shops,
          cards: true,
          builder: (s) => _card(
            s,
            bills.where((b) => b['shop_id'] == s.id).firstOrNull,
            [
              for (final p in pays)
                if (p['shop_id'] == s.id) p,
            ],
            DateTime(today.year, today.month, today.day),
          ),
        ),
      ]);
    },
  );

  /// With many shops each card is one line until it is pressed.
  bool get _short => widget.shops.length > 4;
  final _open = <String>{}, _allOf = <String>{};

  Future<void> _delete(HubShop s, Map<String, dynamic> p) async {
    if (await deletePayment(context, widget.hub, s, p) && mounted) {
      setState(() => _f = _load());
    }
  }

  Widget _card(
    HubShop s,
    Map<String, dynamic>? bill,
    List<Map<String, dynamic>> pays,
    DateTime today,
  ) {
    final due = DateTime.tryParse('${bill?['next_due']}');
    final days = due?.difference(today).inDays;
    final open = !_short || _open.contains(s.id);
    final mine = _allOf.contains(s.id) ? pays : pays.take(5).toList();
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                s.name,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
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
            if (_short) ...[
              SizedBox(width: 8),
              Icon(
                open ? Icons.expand_less : Icons.expand_more,
                size: 20,
                color: HubColors.label,
              ),
            ],
          ],
        ),
        SizedBox(height: 4),
        muted(
          due == null
              ? 'لا يوجد موعد دفعة محدد'
              : 'الدفعة الجاية: ${dayOf(bill?['next_due'])} · ${bill?['amount'] ?? '—'} ${bill?['currency'] ?? ''}',
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: 14),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_short)
              InkWell(
                key: ValueKey('payCard_${s.id}'),
                onTap: () => setState(
                  () => open ? _open.remove(s.id) : _open.add(s.id),
                ),
                child: head,
              )
            else
              head,
            if (open) ...[
              SizedBox(height: 10),
              for (final p in mine)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 18,
                        color: HubColors.sage,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${p['amount']} ${p['currency']}${(p['period_note'] ?? '').toString().isEmpty ? '' : ' · ${p['period_note']}'}',
                        ),
                      ),
                      muted(dayOf(p['paid_on'])),
                      if (HubPrefs.admin) ...[
                        SizedBox(width: 4),
                        deletePaymentButton(p['id'], () => _delete(s, p)),
                      ],
                    ],
                  ),
                ),
              if (pays.isEmpty) muted('لا توجد دفعات مسجّلة بعد'),
              if (pays.length > 5)
                ShowAllRow(
                  open: _allOf.contains(s.id),
                  count: pays.length,
                  onTap: () => setState(
                    () => _allOf.contains(s.id)
                        ? _allOf.remove(s.id)
                        : _allOf.add(s.id),
                  ),
                ),
              if (HubPrefs.can('money.pay')) ...[
                SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: FilledButton(
                          onPressed: () => _addPayment(s, bill),
                          child: Text('سجّل دفعة'),
                        ),
                      ),
                    ),
                    SizedBox(width: 10),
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
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- notes

class NotesScreen extends StatefulWidget {
  NotesScreen({super.key, this.hub, this.shops = const [], this.preview});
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
    if (s == null) return [];
    return List<Map<String, dynamic>>.from(
      await widget.hub!
          .from('shop_notes')
          .select()
          .eq('shop_id', s.id)
          .order('created_at', ascending: false),
    );
  }

  Future<void> _add() async {
    if (blockedByReadOnly(context, 'shop.notes')) return;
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
  Widget build(BuildContext context) => ToolFrame2('ملاحظات وتواصل', [
    ShopChips(
      shops: widget.shops,
      selected: _shop?.id ?? '',
      onPick: (id) => setState(() {
        _i = widget.shops.indexWhere((s) => s.id == id);
        _f = _load();
      }),
    ),
    SizedBox(height: 14),
    TextField(
      controller: _c,
      minLines: 2,
      maxLines: 4,
      decoration: pillInput('ملاحظة جديدة: اتصال، طلب، أمر يجب تذكّره…'),
    ),
    SizedBox(height: 10),
    SizedBox(
      height: 50,
      child: FilledButton(onPressed: _add, child: Text('أضف الملاحظة')),
    ),
    SizedBox(height: 16),
    FutureBuilder<List<Map<String, dynamic>>>(
      future: _f,
      builder: (context, snap) {
        if (!snap.hasData) return Center(child: CircularProgressIndicator());
        if (snap.data!.isEmpty)
          return Panel(child: muted('لا توجد ملاحظات بعد'));
        return Column(
          children: [
            for (final n in snap.data!)
              Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Panel(
                  padding: EdgeInsets.fromLTRB(18, 14, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${n['body']}'),
                      SizedBox(height: 6),
                      muted(fmtDate(n['created_at'])),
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
  TemplatesScreen({super.key, this.hub, this.preview});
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
    if (blockedByReadOnly(context, 'office.templates')) return;
    final v = await askForm(context, t == null ? 'قالب جديد' : 'تعديل القالب', [
      'العنوان',
      'نص الرسالة',
    ], initial: t == null ? [] : ['${t['title']}', '${t['body']}']);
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
    if (blockedByReadOnly(context, 'office.templates')) return;
    if (widget.hub == null ||
        !await confirmDialog(context, 'احذف القالب؟', '${t['title']}')) {
      return;
    }
    await widget.hub!.from('message_templates').delete().eq('id', t['id']);
    setState(() => _f = _load());
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('قوالب الرسائل', [
    if (HubPrefs.admin)
      muted('تظهر القوالب في شاشة «رسائل وثيمات وإقفال» لإرسالها بضغطة.'),
    SizedBox(height: 12),
    SizedBox(
      height: 50,
      child: FilledButton(onPressed: _edit, child: Text('قالب جديد')),
    ),
    SizedBox(height: 16),
    FutureBuilder<List<Map<String, dynamic>>>(
      future: _f,
      builder: (context, snap) {
        if (!snap.hasData) return Center(child: CircularProgressIndicator());
        if (snap.data!.isEmpty) return Panel(child: muted('لا توجد قوالب بعد'));
        return Column(
          children: [
            for (final t in snap.data!)
              Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Panel(
                  padding: EdgeInsets.fromLTRB(18, 14, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${t['title']}',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      muted('${t['body']}'),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => _edit(t),
                            child: Text('تعديل'),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: HubColors.danger,
                            ),
                            onPressed: () => _delete(t),
                            child: Text('حذف'),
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
  AuditScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<Map<String, dynamic>>? preview;
  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

String auditActionAr(Object? a) => switch (a) {
  'connect' => 'اتصال بالسيرفر',
  'set_license' => 'تعديل الترخيص',
  'records_clean' => 'تنظيف السجلات',
  'shop_export' => 'نسخة كاملة من المحل',
  'shop_reset' => 'تصفير كامل لبيانات المحل',
  'delete_account' => 'حذف حساب',
  'create_account' => 'إنشاء حساب بكلمة سر',
  'set_pause' => 'إيقاف/تشغيل',
  'set_owner_message' => 'رسالة للمالك',
  'set_lock_grace' => 'مهلة',
  'set_theme' => 'ثيم',
  'activity_delete' => 'حذف سطر من سجل المحل',
  'activity_clear' => 'حذف من سجل المحل',
  'set_block' => 'حظر موظف',
  'payment' => 'دفعة',
  'payment_delete' => 'حذف دفعة',
  'set_karats' => 'عيارات المحل',
  'set_auto_clean' => 'التنظيف التلقائي',
  'move_country' => 'نقل المحل إلى قسم آخر',
  'support_reply' => 'رد على رسالة دعم',
  'support_accept' => 'قبول طلب محادثة',
  'support_open' => 'فتح جلسة دعم',
  'support_end' => 'إنهاء جلسة دعم',
  'device_block' => 'حظر/فك جهاز',
  'device_rules' => 'حماية الأجهزة',
  'device_delete' => 'حذف جهاز',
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
        for (final r in snap.data ?? <Map<String, dynamic>>[])
          if (_i == 0 || r['shop_id'] == widget.shops[_i - 1].id) r,
      ];
      return ToolFrame2('السجل والتصدير', [
        ShopChips(
          shops: widget.shops,
          lead: const [('', 'الكل')],
          selected: _i == 0 ? '' : widget.shops[_i - 1].id,
          onPick: (id) => setState(
            () => _i = widget.shops.indexWhere((s) => s.id == id) + 1,
          ),
        ),
        SizedBox(height: 12),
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
                            'نُسخ ${rows.length} سطر، الصقه في Excel',
                          ),
                        ),
                      );
                    }
                  },
          ),
        ),
        SizedBox(height: 14),
        if (!snap.hasData)
          Center(child: CircularProgressIndicator())
        else if (rows.isEmpty)
          Panel(child: muted('لا توجد عمليات بعد'))
        else
          Panel(
            padding: EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Icon(Icons.circle, size: 8, color: HubColors.sage),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${auditActionAr(r['action'])} · ${names[r['shop_id']] ?? ''}',
                          ),
                        ),
                        muted(fmtDate(r['at'])),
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
