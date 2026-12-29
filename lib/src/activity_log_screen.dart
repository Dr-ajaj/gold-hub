import 'package:material_ui/material_ui.dart';

import 'finger_pager.dart';
import 'shell/ui.dart';
import 'theme.dart';
import 'widgets.dart';

/// «سجل النشاط» of one shop: the developer deletes rows, never edits them.
class ActivityLogScreen extends StatefulWidget {
  const ActivityLogScreen({
    super.key,
    required this.shopName,
    required this.load,
    required this.delete,
    required this.clear,
  });
  final String shopName;
  final Future<List<Map<String, dynamic>>> Function() load;

  /// Null (an employee): the log is only read.
  final Future<void> Function(String id)? delete;

  /// Deletes everything older than the given time.
  final Future<void> Function(DateTime before)? clear;

  @override
  State<ActivityLogScreen> createState() => _ActivityLogState();
}

const _verbs = {
  'add': 'أضاف',
  'edit': 'عدّل',
  'delete': 'حذف',
  'login': 'دخل',
  'logout': 'خرج',
};

/// Arabic one-liner of a log row (same wording as the shop app).
String activityText(String? entity, Map? details) {
  final row = (details?['new'] ?? details?['old']) as Map?;
  String n(Object? v) => (num.tryParse('${v ?? 0}') ?? 0).toStringAsFixed(2);
  String of(String name, String Function(Map r) f) =>
      row == null ? name : '$name: ${f(row)}';
  return switch (entity) {
    'sales' => of(
      'بيع',
      (r) => '${n(r['weight'])} غ · ${n(r['received_usd'])} \$',
    ),
    'purchases' => of('شراء', (r) => '${n(r['weight'])} غ عيار ${r['karat']}'),
    'expenses' => of(
      'مصروف',
      (r) => '${r['category']} · ${n(r['amount_usd'])} \$',
    ),
    'customers' => of('زبون', (r) => '${r['name'] ?? ''}'),
    'members' => of('عضو', (r) => '${r['email'] ?? ''}'),
    'sale_payments' => of(
      'دفعة بيع',
      (r) =>
          '${n(r['amount'])} ${r['currency'] == 'USD' ? '\$' : r['currency']}',
    ),
    'cash_closes' => of('إغلاق الصندوق', (r) => '${r['date'] ?? ''}'),
    'shop_settings' => 'إعدادات المحل',
    'stock_opening' => of(
      'مخزون البداية',
      (r) => 'عيار ${r['karat']} · ${n(r['grams'])} غ',
    ),
    'storage_prune' => 'تنظيف التخزين',
    'storage_reset' => 'تصفير البيانات',
    // v202 «حذف الحساب»: details has the e-mail itself.
    'account' => 'حساب الدخول: ${details?['email'] ?? ''}',
    // v202 «حذف» in «الأجهزة».
    'device' => 'جهاز: ${[details?['label'], details?['email']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · ')}',
    _ => entity ?? '',
  };
}

class _ActivityLogState extends State<ActivityLogScreen> {
  List<Map<String, dynamic>>? _rows;
  String _filter = 'all';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await widget.load();
    if (mounted) setState(() => _rows = r);
  }

  Future<void> _run(
    String title,
    String body,
    Future<void> Function() op,
  ) async {
    if (blockedByReadOnly(context)) return;
    if (!await confirmDialog(context, title, body) || !mounted) return;
    setState(() => _busy = true);
    try {
      await op();
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لم يُحذف شيء، رفض خادم المحل الطلب')),
        );
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _row(Map<String, dynamic> e) {
    final who = '${e['email'] ?? ''}'.split('@').first;
    final what = activityText(e['entity'] as String?, e['details'] as Map?);
    return DRow(
      key: ValueKey('log_${e['id']}'),
      title: '$who ${_verbs[e['action']] ?? ''} · $what',
      sub: fmtDate(e['at']),
      end: [
        if (widget.delete != null)
        OutlinedButton(
          onPressed: _busy
              ? null
              : () =>
                    _run('حذف السطر؟', what, () => widget.delete!('${e['id']}')),
          child: Text('احذف', style: TextStyle(color: HubColors.danger)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const kinds = ['all', 'add', 'edit', 'delete'];
    List<Map<String, dynamic>> rows(String f) => [
      for (final e in _rows ?? const <Map<String, dynamic>>[])
        if (f == 'all' || e['action'] == f) e,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('سجل النشاط')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: _rows == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(widget.shopName, style: mutedStyle),
                    const SizedBox(height: 10),
                    SegBar(
                      keyPrefix: 'log',
                      options: const [
                        ('all', 'الكل'),
                        ('add', 'إضافة'),
                        ('edit', 'تعديل'),
                        ('delete', 'حذف'),
                      ],
                      selected: _filter,
                      onTap: (v) => setState(() => _filter = v),
                    ),
                    const SizedBox(height: 10),
                    FingerPager(
                      key: const ValueKey('logPager'),
                      tall: true,
                      gap: 32,
                      index: kinds.indexOf(_filter),
                      count: kinds.length,
                      onChanged: (i) => setState(() => _filter = kinds[i]),
                      builder: (_, k) {
                        final shown = rows(kinds[k]);
                        return Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (shown.isEmpty)
                                const DRow(title: 'السجل فارغ'),
                              for (final (i, e) in shown.indexed) ...[
                                if (i > 0)
                                  Divider(height: 1, color: HubColors.edge),
                                _row(e),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                    if (widget.clear != null) ...[
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _run(
                              'حذف الأقدم من 6 أشهر؟',
                              widget.shopName,
                              () => widget.clear!(
                                DateTime.now().subtract(
                                  const Duration(days: 183),
                                ),
                              ),
                            ),
                      child: const Text('احذف الأقدم من 6 أشهر'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _run(
                              'إفراغ السجل كله؟',
                              '${widget.shopName}: لا يمكن استرجاعه.',
                              () => widget.clear!(
                                DateTime.now().add(const Duration(days: 1)),
                              ),
                            ),
                      child: Text(
                        'أفرغ السجل كله',
                        style: TextStyle(color: HubColors.danger),
                      ),
                    ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}
