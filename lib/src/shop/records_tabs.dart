import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../export/save_file.dart';
import '../hub_prefs.dart';
import '../home/renew.dart';
import '../preview_data.dart';
import '../shell/ui.dart';
import '../shop_link.dart';
import '../theme.dart';
import '../tool_screens_2.dart' show askForm, deletePayment, deletePaymentButton;
import '../widgets.dart';

void _say(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// The lines of the invoice of one `payments` row.
List<(String, String)> receiptLines(String shop, Map<String, dynamic> p) => [
  ('رقم الفاتورة', '${p['id'] ?? '—'}'),
  ('المحل', shop),
  ('التاريخ', dmy(p['paid_on'])),
  ('المبلغ', '${p['amount']} ${p['currency'] ?? 'USD'}'),
  if ('${p['period_note'] ?? ''}'.isNotEmpty) ('البيان', '${p['period_note']}'),
];

/// «الفواتير»: every payment of this shop, each can be issued again as PDF.
class ShopReceiptsTab extends StatefulWidget {
  const ShopReceiptsTab({super.key, required this.shop, required this.hub});
  final HubShop shop;
  final SupabaseClient? hub;
  @override
  State<ShopReceiptsTab> createState() => _ShopReceiptsTabState();
}

class _ShopReceiptsTabState extends State<ShopReceiptsTab> {
  late Future<List<Map<String, dynamic>>> _f = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final hub = widget.hub;
    if (hub == null) {
      return [
        for (final p in previewBilling.$2)
          if (p['shop_id'] == widget.shop.id) p,
      ];
    }
    return List<Map<String, dynamic>>.from(
      await hub
          .from('payments')
          .select()
          .eq('shop_id', widget.shop.id)
          .order('id', ascending: false),
    );
  }

  /// The admin's alone; the shop's totals follow (`paymentsChanged`).
  Future<void> _delete(Map<String, dynamic> p) async {
    if (await deletePayment(context, widget.hub, widget.shop, p, invoice: true) &&
        mounted) {
      setState(() {
        _f = _load();
      });
    }
  }

  Future<void> _issue(Map<String, dynamic> p) async {
    try {
      final pdf = await receiptPdf(receiptLines(widget.shop.name, p));
      await saveBytesFile(
        'invoice-${widget.shop.id}-${p['id'] ?? p['paid_on']}.pdf',
        pdf,
      );
      if (mounted) _say(context, 'حُفظت الفاتورة');
    } catch (_) {
      if (mounted) _say(context, 'تعذّر إنشاء الفاتورة');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _f,
    builder: (context, snap) {
      if (snap.hasError) return DRow(title: 'تعذّرت القراءة');
      if (!snap.hasData) return DRow(title: 'جارٍ القراءة…');
      if (snap.data!.isEmpty) return DRow(title: 'لا توجد فواتير بعد');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in snap.data!)
            DRow(
              title: '${p['amount']} ${p['currency'] ?? 'USD'}',
              ltrTitle: true,
              sub: [
                dmy(p['paid_on']),
                if ('${p['period_note'] ?? ''}'.isNotEmpty)
                  '${p['period_note']}',
              ].join(' · '),
              end: [
                ActText('فاتورة PDF', onTap: () => _issue(p)),
                if (HubPrefs.admin)
                  deletePaymentButton(p['id'], () => _delete(p)),
              ],
            ),
        ],
      );
    },
  );
}

/// «الزيارات»: when the shop was visited and what it asked for.
class ShopVisitsTab extends StatefulWidget {
  const ShopVisitsTab({super.key, required this.shop, required this.hub});
  final HubShop shop;
  final SupabaseClient? hub;
  @override
  State<ShopVisitsTab> createState() => _ShopVisitsTabState();
}

class _ShopVisitsTabState extends State<ShopVisitsTab> {
  late Future<List<Map<String, dynamic>>> _f = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final hub = widget.hub;
    if (hub == null) return [];
    return List<Map<String, dynamic>>.from(
      await hub
          .from('shop_visits')
          .select()
          .eq('shop_id', widget.shop.id)
          .order('visited_on', ascending: false),
    );
  }

  Future<void> _write(Future<void> Function(SupabaseClient hub) run) async {
    final hub = widget.hub;
    if (hub == null) return _say(context, 'هذه معاينة، لا يوجد خادم');
    if (blockedByReadOnly(context, 'shop.notes')) return;
    try {
      await run(hub);
    } catch (_) {
      if (mounted) _say(context, 'لم تُحفظ (يحتاج سيرفر القاعدة إلى v022)');
    }
    if (mounted) {
      setState(() {
        _f = _load();
      });
    }
  }

  Future<void> _add() async {
    final now = DateTime.now().toIso8601String().split('T').first;
    final v = await askForm(
      context,
      'زيارة · ${widget.shop.name}',
      ['التاريخ (سنة-شهر-يوم)', 'ماذا طلب؟'],
      initial: [now, ''],
    );
    if (v == null) return;
    await _write(
      (hub) => hub.from('shop_visits').insert({
        'shop_id': widget.shop.id,
        'visited_on': DateTime.tryParse(v[0].trim()) == null
            ? now
            : v[0].trim(),
        'request': v[1].trim(),
      }),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FutureBuilder(
        future: _f,
        builder: (context, snap) {
          if (snap.hasError) {
            return DRow(title: 'تعذّرت القراءة (يحتاج v022)');
          }
          if (!snap.hasData) return DRow(title: 'جارٍ القراءة…');
          if (snap.data!.isEmpty) return DRow(title: 'لا توجد زيارات بعد');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final r in snap.data!)
                DRow(
                  dot: r['done'] == true ? HubColors.sage : HubColors.warn,
                  title: '${r['request']}'.isEmpty
                      ? 'زيارة'
                      : '${r['request']}',
                  sub: dmy(r['visited_on']),
                  end: [
                    ActText(
                      r['done'] == true ? 'إرجاع' : 'تم الطلب',
                      onTap: () => _write(
                        (hub) => hub
                            .from('shop_visits')
                            .update({'done': r['done'] != true})
                            .eq('id', r['id']),
                      ),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
      DRow(
        title: '',
        end: [ActText('زيارة جديدة', key: ValueKey('addVisit'), onTap: _add)],
      ),
    ],
  );
}
