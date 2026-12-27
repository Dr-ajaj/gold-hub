import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shop_link.dart';
import 'theme.dart';
import 'tool_screens_2.dart';
import 'widgets.dart';

// «تقارير الأعطال» (2026-12-13, REFERENCE §24). Errors from shop apps,
// one row per kind (same type + same place in the code) with a counter.
// Stage 1: screen + preview. The hub table + shop wire come next.

class CrashRow {
  CrashRow(this.m);
  final Map<String, dynamic> m;
  String get id => '${m['id']}';
  String get shopId => '${m['shop_id']}';
  String get kind => '${m['kind'] ?? ''}';
  String get message => '${m['message'] ?? ''}';
  String get stack => '${m['stack'] ?? ''}';
  String get platform => '${m['platform'] ?? ''}';
  String get version => '${m['app_version'] ?? ''}';
  int get count => (m['count'] as num?)?.toInt() ?? 1;
  bool get resolved => m['resolved_at'] != null;
  DateTime? get firstAt => DateTime.tryParse('${m['first_at']}');
}

/// New = first seen in the last 24 hours.
bool crashIsNew(CrashRow r, DateTime now) {
  final f = r.firstAt;
  return f != null && now.difference(f) < const Duration(hours: 24);
}

/// Open first, newest «last seen» first.
List<CrashRow> sortCrashes(List<CrashRow> rows) =>
    [...rows]
      ..sort((a, b) => '${b.m['last_at']}'.compareTo('${a.m['last_at']}'));

const _platformAr = {
  'android': 'أندرويد',
  'windows': 'ويندوز',
  'web': 'ويب',
  'ios': 'آيفون',
  'macos': 'ماك',
};

class CrashReportsScreen extends StatefulWidget {
  CrashReportsScreen({
    super.key,
    this.hub,
    this.shops = const [],
    this.preview,
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<Map<String, dynamic>>? preview;
  @override
  State<CrashReportsScreen> createState() => _CrashReportsState();
}

class _CrashReportsState extends State<CrashReportsScreen> {
  int _tab = 0;
  final _open = <String>{};
  late Future<(List<CrashRow>, String?)> _f = _load();

  Future<(List<CrashRow>, String?)> _load() async {
    if (widget.preview != null) {
      return ([for (final m in widget.preview!) CrashRow(m)], null);
    }
    try {
      final r = await widget.hub!
          .from('crash_reports')
          .select()
          .order('last_at', ascending: false)
          .limit(300);
      return ([for (final m in r) CrashRow(m)], null);
    } on PostgrestException catch (e) {
      return (
        <CrashRow>[],
        e.code == '42P01' || e.code == 'PGRST205'
            ? 'لا يوجد جدول الأعطال في القاعدة بعد (المرحلة القادمة)'
            : e.message,
      );
    } catch (e) {
      return (<CrashRow>[], '$e');
    }
  }

  String _shopName(String id) =>
      widget.shops.where((s) => s.id == id).firstOrNull?.name ??
      (id == 'dar_dahab' ? 'دار دهب' : id);

  Future<void> _resolve(CrashRow r) async {
    if (blockedByReadOnly(context, 'care.crashes')) return;
    if (widget.hub == null) {
      setState(() => r.m['resolved_at'] = DateTime.now().toIso8601String());
      return;
    }
    try {
      await widget.hub!
          .from('crash_reports')
          .update({'resolved_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', r.id);
      if (mounted) setState(() => _f = _load());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('تقارير الأعطال', [
    Padding(
      padding: EdgeInsets.only(bottom: 14),
      child: muted(
        'الأخطاء التي حدثت في تطبيقات المحلات. يُعدّ الخطأ المتكرر مرة واحدة مع عدّاد. لا تضم أي بيع أو زبون أو رقم.',
      ),
    ),
    FutureBuilder<(List<CrashRow>, String?)>(
      future: _f,
      builder: (context, snap) {
        if (!snap.hasData) {
          return Padding(
            padding: EdgeInsets.all(30),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final (all, note) = snap.data!;
        if (note != null) return Panel(child: muted(note));
        final open = sortCrashes(all.where((r) => !r.resolved).toList());
        final done = sortCrashes(all.where((r) => r.resolved).toList());
        final list = _tab == 0 ? open : done;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PillTabs(
              labels: ['مفتوحة (${open.length})', 'حُلّت (${done.length})'],
              index: _tab,
              onTap: (i) => setState(() => _tab = i),
            ),
            SizedBox(height: 14),
            if (list.isEmpty)
              Panel(
                child: muted(
                  _tab == 0 ? 'لا توجد أعطال مفتوحة 👌' : 'لا يوجد شيء بعد',
                ),
              ),
            for (final r in list) _card(r),
          ],
        );
      },
    ),
  ]);

  Widget _card(CrashRow r) {
    final expanded = _open.contains(r.id);
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _shopName(r.shopId),
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
                if (!r.resolved && crashIsNew(r, DateTime.now()))
                  Padding(
                    padding: EdgeInsetsDirectional.only(end: 6),
                    child: PillTag('جديد', color: HubColors.danger),
                  ),
                PillTag('${r.count} مرة'),
              ],
            ),
            SizedBox(height: 8),
            Text(
              r.kind,
              textDirection: TextDirection.ltr,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            SizedBox(height: 4),
            Text(
              r.message,
              textDirection: TextDirection.ltr,
              maxLines: expanded ? null : 2,
              overflow: expanded ? null : TextOverflow.ellipsis,
            ),
            SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                PillTag(_platformAr[r.platform] ?? r.platform),
                PillTag('نسخة ${r.version}'),
              ],
            ),
            SizedBox(height: 8),
            muted(
              'أول مرة: ${fmtDate(r.m['first_at'])}   ·   آخر مرة: ${fmtDate(r.m['last_at'])}',
            ),
            if (expanded) ...[
              SizedBox(height: 10),
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: HubColors.bg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SelectableText(
                  r.stack,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ],
            SizedBox(height: 12),
            Row(
              children: [
                OutlinePill(
                  expanded ? 'إخفاء التفاصيل' : 'التفاصيل',
                  onPressed: () => setState(
                    () => expanded ? _open.remove(r.id) : _open.add(r.id),
                  ),
                ),
                Spacer(),
                if (!r.resolved)
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: Size(130, 46)),
                    onPressed: () => _resolve(r),
                    child: Text('حُلّت'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
