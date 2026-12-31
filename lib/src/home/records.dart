import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../shell/ui.dart';
import '../theme.dart';
import '../tool_screens_2.dart' show askForm;
import '../widgets.dart';

/// «زبائن محتملين»، «المصاريف»، «تذكيرات الخدمات» (hub tables of v020):
/// one list page, told apart by [RecordKind].
class RecordKind {
  const RecordKind(
    this.table,
    this.title,
    this.add,
    this.fields,
    this.row,
    this.parse,
  );
  final String table, title, add;
  final List<String> fields;

  /// (title, second line) of a row.
  final (String, String) Function(Map<String, dynamic>) row;

  /// The new row from the form, or null when something needed is missing.
  final Map<String, dynamic>? Function(List<String>) parse;
}

String? _date(String s) =>
    DateTime.tryParse(s.trim()) == null ? null : s.trim();

final leadsKind = RecordKind(
  'leads',
  'زبائن محتملين',
  'زبون جديد',
  ['اسم المحل', 'رقم الجوال', 'ملاحظة', 'موعد المتابعة (سنة-شهر-يوم)'],
  (r) => (
    '${r['name']}',
    [
      '${r['phone'] ?? ''}',
      '${r['note'] ?? ''}',
      if (r['follow_on'] != null) 'متابعة ${dmy(r['follow_on'])}',
      if (r['started_on'] != null) 'بدأت التجربة ${dmy(r['started_on'])}',
    ].where((x) => x.isNotEmpty).join(' · '),
  ),
  (v) => v[0].trim().isEmpty
      ? null
      : {
          'name': v[0].trim(),
          'phone': v[1].trim(),
          'note': v[2].trim(),
          'follow_on': _date(v[3]),
        },
);

final expensesKind = RecordKind(
  'expenses',
  'المصاريف',
  'مصروف جديد',
  ['على ماذا؟', 'المبلغ', 'العملة'],
  (r) => (
    '${r['title']}',
    '${r['amount']} ${r['currency']} · ${dmy(r['spent_on'])}',
  ),
  (v) {
    final n = double.tryParse(v[1].trim());
    return v[0].trim().isEmpty || n == null || n <= 0
        ? null
        : {
            'title': v[0].trim(),
            'amount': n,
            'currency': v[2].trim().isEmpty ? 'USD' : v[2].trim().toUpperCase(),
          };
  },
);

final remindersKind = RecordKind(
  'reminders',
  'تذكيرات الخدمات',
  'تذكير جديد',
  ['ماذا تجدّد؟', 'التاريخ (سنة-شهر-يوم)'],
  (r) => ('${r['title']}', dmy(r['due_on'])),
  (v) => v[0].trim().isEmpty || _date(v[1]) == null
      ? null
      : {'title': v[0].trim(), 'due_on': _date(v[1])},
);

/// A request from the public trial page (v025) that nobody has started yet.
bool waitingTrial(Map<String, dynamic> r) =>
    r['source'] == 'trial' && r['started_on'] == null && r['done'] != true;

/// WhatsApp to the person who asked, with the message ready; he sends it.
Uri trialMessage(Map<String, dynamic> r) => Uri.https(
  'wa.me',
  '/${'${r['phone']}'.replaceAll(RegExp(r'[^0-9]'), '')}',
  {
    'text':
        'مرحباً، وصلنا طلبكم لتجربة البرنامج في «${r['name']}» لمدة ٧ أيام. سنرسل لكم رابط التجربة هنا.',
  },
);

class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key, required this.hub, required this.kind});
  final SupabaseClient? hub;
  final RecordKind kind;
  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final hub = widget.hub;
    if (hub == null) return [];
    return List<Map<String, dynamic>>.from(
      await hub.from(widget.kind.table).select().order('id', ascending: false),
    );
  }

  Future<void> _write(Future<void> Function(SupabaseClient) run) async {
    final hub = widget.hub;
    void say(String t) =>
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    if (hub == null) return say('هذه معاينة، لا يوجد خادم');
    if (blockedByReadOnly(context, 'office.leads')) return;
    try {
      await run(hub);
    } catch (_) {
      if (mounted) say('لم تُحفظ (يحتاج سيرفر القاعدة إلى v020)');
    }
    if (mounted) {
      setState(() {
        _f = _load();
      });
    }
  }

  Future<void> _startTrial(Map<String, dynamic> r) async {
    if (widget.hub == null || blockedByReadOnly(context, 'office.leads')) return;
    await launchUrl(trialMessage(r), mode: LaunchMode.externalApplication);
    await _write(
      (hub) => hub
          .from(widget.kind.table)
          .update({
            'started_on': DateTime.now().toIso8601String().substring(0, 10),
          })
          .eq('id', r['id']),
    );
  }

  Future<void> _add() async {
    final v = await askForm(context, widget.kind.add, widget.kind.fields);
    if (v == null) return;
    final row = widget.kind.parse(v);
    if (row == null) return;
    await _write((hub) => hub.from(widget.kind.table).insert(row));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: HubColors.bg,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          PageHead(
            widget.kind.title,
            leading: BackCircle(onTap: () => Navigator.maybePop(context)),
            end: OutlinePill(
              widget.kind.add,
              key: const ValueKey('addRecord'),
              small: true,
              onPressed: _add,
            ),
          ),
          FutureBuilder(
            future: _f,
            builder: (context, snap) {
              final rows = snap.data;
              return Sec(
                children: [
                  if (snap.hasError)
                    DRow(title: 'تعذّرت القراءة (يحتاج v020)')
                  else if (rows == null)
                    DRow(title: 'جارٍ القراءة…')
                  else if (rows.isEmpty)
                    DRow(title: 'لا يوجد شيء بعد')
                  else
                    for (final r in rows)
                      DRow(
                        title: widget.kind.row(r).$1,
                        sub: widget.kind.row(r).$2,
                        titleStyle: r['done'] == true
                            ? mutedStyle.copyWith(
                                decoration: TextDecoration.lineThrough,
                              )
                            : null,
                        end: [
                          if (waitingTrial(r))
                            OutlinePill(
                              'ابدأ التجربة',
                              key: ValueKey('startTrial_${r['id']}'),
                              small: true,
                              onPressed: () => _startTrial(r),
                            ),
                          if (r.containsKey('done'))
                            ActText(
                              r['done'] == true ? 'إرجاع' : 'تم',
                              onTap: () => _write(
                                (hub) => hub
                                    .from(widget.kind.table)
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
        ],
      ),
    ),
  );
}
