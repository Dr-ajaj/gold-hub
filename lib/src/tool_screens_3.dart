import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alerts.dart';
import 'export/save_file.dart';
import 'hub_prefs.dart';
import 'insights.dart';
import 'push_setup.dart';
import 'security.dart';
import 'shop_link.dart';
import 'shop_themes.dart';
import 'theme.dart';
import 'tool_screens_2.dart';
import 'widgets.dart';

// Batch 3 of the hub tools (2026-12-10). Shop data comes only through the
// shops' existing developer functions; everything else is in the hub (v004).

/// One shop read live: snapshot + database size + (optional) activity.
class LiveShop {
  LiveShop(this.shop, this.snap, {this.storage, this.activity = const []});
  final HubShop shop;
  final ShopSnapshot snap;
  final Map<String, dynamic>? storage;
  final List<Map<String, dynamic>> activity;
  num? get storagePct => storage?['pct'] as num?;
  int? score(DateTime now) => healthScore(snap, now, storagePct: storagePct);
}

Future<List<LiveShop>> loadLive(
  SupabaseClient hub,
  List<HubShop> shops, {
  bool activity = false,
}) => Future.wait([
  for (final s in shops)
    () async {
      final l = ShopLink(s, hub);
      final snap = await snapshotOf(l);
      final uuid = snap.license?['shop_id'];
      if (!snap.connected || uuid == null) return LiveShop(s, snap);
      final r = await Future.wait<Object?>([
        l.storage('$uuid'),
        if (activity) l.activity('$uuid'),
      ]);
      return LiveShop(
        s,
        snap,
        storage: r[0] as Map<String, dynamic>?,
        activity: activity ? r[1] as List<Map<String, dynamic>> : const [],
      );
    }(),
]);

List<Map<String, dynamic>> _rows(Object? r) => [
  for (final x in (r as List? ?? const [])) (x as Map).cast(),
];

Widget _title(String t) =>
    Text(t, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700));

Widget _gap([double h = 12]) => SizedBox(height: h);

Widget _info(String t) =>
    Padding(padding: EdgeInsets.only(bottom: 14), child: muted(t));

/// Loading / error / data wrapper used by every screen here.
Widget _future<T>(Future<T> f, List<Widget> Function(T data) build) =>
    FutureBuilder<T>(
      future: f,
      builder: (context, snap) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: snap.hasError
            ? [Panel(child: muted('ما زبط التحميل: ${snap.error}'))]
            : !snap.hasData
            ? [
                Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ]
            : build(snap.data as T),
      ),
    );

/// Thin progress bar (flat, no gradient).
Widget _bar(double v, Color c) => ClipRRect(
  borderRadius: BorderRadius.circular(99),
  child: LinearProgressIndicator(
    value: v.clamp(0, 1),
    minHeight: 10,
    color: c,
    backgroundColor: HubColors.bg,
  ),
);

Color _pctColor(num pct) => pct >= 90
    ? HubColors.danger
    : pct >= 80
    ? HubColors.line
    : HubColors.sage;

String _mb(Object? b) =>
    b is num ? '${(b / 1048576).toStringAsFixed(1)} ميغا' : '—';

Future<void> _audit(
  SupabaseClient hub,
  String action, [
  String? shopId,
  Map<String, dynamic> detail = const {},
]) async {
  try {
    await hub.from('audit_log').insert({
      'action': action,
      if (shopId != null) 'shop_id': shopId,
      'detail': detail,
    });
  } catch (_) {}
}

void _snack(BuildContext context, String t) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(backgroundColor: HubColors.line, content: Text(t)));

// ================================================================ server health

class ServerHealthScreen extends StatefulWidget {
  ServerHealthScreen({
    super.key,
    this.hub,
    this.shops = const [],
    this.preview,
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<LiveShop>? preview;
  @override
  State<ServerHealthScreen> createState() => _ServerHealthState();
}

class _ServerHealthState extends State<ServerHealthScreen> {
  late Future<List<LiveShop>> _f = widget.preview != null
      ? Future.value(widget.preview)
      : loadLive(widget.hub!, widget.shops);

  Widget _row(String k, Widget v) => Padding(
    padding: EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: muted(k)),
        v,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ToolFrame2('صحة السيرفرات', [
    _info(
      'حجم قاعدة بيانات كل محل من حد الخطة المجانية، وجلب الأسعار، والأجهزة. (الحجم بيطلع للمحلات على 1.3.12 وفوق)',
    ),
    _future(
      _f,
      (list) => [
        for (final x in list) ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: _title(x.shop.name)),
                    PillTag(
                      x.snap.connected ? 'متصل' : 'مو متصل',
                      color: x.snap.connected
                          ? HubColors.sage
                          : HubColors.danger,
                    ),
                  ],
                ),
                _gap(),
                if (x.storage == null)
                  muted(
                    x.snap.connected
                        ? 'الحجم ما بيبين (نسخة السيرفر أقدم)'
                        : 'وصّل المحل من لوحة مطوّر المحل',
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(child: Text('المساحة: ${x.storagePct}%')),
                      muted(
                        '${_mb(x.storage!['used_bytes'])} من ${_mb(x.storage!['limit_bytes'])}',
                      ),
                    ],
                  ),
                  _gap(8),
                  _bar((x.storagePct ?? 0) / 100, _pctColor(x.storagePct ?? 0)),
                  _gap(8),
                  _row(
                    'سجلات (أسعار، دخول، نشاط)',
                    Text(_mb(x.storage!['logs_bytes'])),
                  ),
                  _row(
                    'بيانات البيع والزباين',
                    Text(_mb(x.storage!['data_bytes'])),
                  ),
                ],
                if (x.snap.connected) ...[
                  _row(
                    'جلب الأسعار',
                    PillTag(
                      x.snap.priceHealth.isEmpty
                          ? 'غير معروف'
                          : x.snap.priceHealth.any((h) => h['alert'] == true)
                          ? 'متوقف'
                          : 'شغّال',
                      color: x.snap.priceHealth.any((h) => h['alert'] == true)
                          ? HubColors.danger
                          : HubColors.sage,
                    ),
                  ),
                  _row(
                    'أجهزة متصلة هلق',
                    Text(
                      '${x.snap.presence.where((p) => p['online'] == true).length} من ${x.snap.presence.length}',
                    ),
                  ),
                ],
              ],
            ),
          ),
          _gap(14),
        ],
      ],
    ),
  ]);
}

// ================================================================ health score

class HealthScoreScreen extends StatefulWidget {
  HealthScoreScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<LiveShop>? preview;
  @override
  State<HealthScoreScreen> createState() => _HealthScoreState();
}

class _HealthScoreState extends State<HealthScoreScreen> {
  late final Future<List<LiveShop>> _f = widget.preview != null
      ? Future.value(widget.preview)
      : loadLive(widget.hub!, widget.shops);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return ToolFrame2('تقييم صحة المحل', [
      _info(
        'علامة من 100: بتنقص مع كل تنبيه (خطير 35، انتباه 15، للعلم 5) ومع امتلاء المساحة.',
      ),
      _future(
        _f,
        (list) => [
          for (final x in list) ...[
            Panel(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 78,
                    height: 78,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _scoreColor(x.score(now)),
                        width: 4,
                      ),
                    ),
                    child: Text(
                      '${x.score(now) ?? '—'}',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _title(x.shop.name),
                        Text(
                          healthWord(x.score(now)),
                          style: TextStyle(
                            color: _scoreColor(x.score(now)),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        _gap(6),
                        for (final a in alertsFor(x.snap, now))
                          muted('• ${a.title}: ${a.detail}'),
                        if ((x.storagePct ?? 0) >= 80)
                          muted('• المساحة ${x.storagePct}%'),
                        if (x.snap.connected &&
                            alertsFor(x.snap, now).isEmpty &&
                            (x.storagePct ?? 0) < 80)
                          muted('ما في ملاحظات ✓'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _gap(14),
          ],
        ],
      ),
    ]);
  }
}

Color _scoreColor(int? s) => s == null
    ? HubColors.outline
    : s >= 65
    ? HubColors.sage
    : s >= 40
    ? HubColors.line
    : HubColors.danger;

// ================================================================ compare

class CompareScreen extends StatefulWidget {
  CompareScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final (List<LiveShop>, List<Map<String, dynamic>>)? preview;
  @override
  State<CompareScreen> createState() => _CompareState();
}

class _CompareState extends State<CompareScreen> {
  late final Future<(List<LiveShop>, List<Map<String, dynamic>>)> _f =
      widget.preview != null ? Future.value(widget.preview) : _load();

  Future<(List<LiveShop>, List<Map<String, dynamic>>)> _load() async {
    final live = await loadLive(widget.hub!, widget.shops);
    List<Map<String, dynamic>> pays = const [];
    try {
      pays = _rows(await widget.hub!.from('payments').select());
    } catch (_) {}
    return (live, pays);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return ToolFrame2('مقارنة المحلات', [
      _future(_f, (d) {
        final (list, pays) = d;
        String paid(String id) {
          final mine = [
            for (final p in pays)
              if (p['shop_id'] == id) p,
          ];
          final cur = {for (final p in mine) '${p['currency']}'};
          if (mine.isEmpty) return '—';
          final sum = mine.fold<double>(
            0,
            (a, p) => a + (double.tryParse('${p['amount']}') ?? 0),
          );
          return cur.length == 1
              ? '${sum.toStringAsFixed(0)} ${cur.first}'
              : '${mine.length} دفعات';
        }

        final metrics = <(String, String Function(LiveShop))>[
          (
            'الدولة',
            (x) => x.shop.country == 'SY'
                ? 'سوريا'
                : x.shop.country == 'SA'
                ? 'السعودية'
                : x.shop.country,
          ),
          ('الصحة /100', (x) => '${x.score(now) ?? '—'}'),
          ('الأجهزة', (x) => '${x.snap.presence.length}'),
          (
            'متصل هلق',
            (x) =>
                '${x.snap.presence.where((p) => p['online'] == true).length}',
          ),
          (
            'مستخدمين نشطين (7 أيام)',
            (x) => '${activeUsers(x.snap.authEvents, now)}',
          ),
          (
            'دخول ناجح (7 أيام)',
            (x) =>
                '${perDay([for (final e in x.snap.authEvents)
                  if (e['outcome'] == 'success') e], now).fold(0, (a, b) => a + b)}',
          ),
          ('المساحة', (x) => x.storagePct == null ? '—' : '${x.storagePct}%'),
          (
            'الترخيص لـ',
            (x) => x.snap.license == null
                ? '—'
                : x.snap.license!['type'] == 'until'
                ? dayOf(x.snap.license!['until'])
                : 'دائم',
          ),
          ('مجموع الدفعات', (x) => paid(x.shop.id)),
        ];
        return [
          Panel(
            padding: EdgeInsets.all(12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingTextStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: HubColors.text,
                ),
                dataTextStyle: TextStyle(color: HubColors.text),
                columns: [
                  DataColumn(label: Text('')),
                  for (final x in list) DataColumn(label: Text(x.shop.name)),
                ],
                rows: [
                  for (final (k, f) in metrics)
                    DataRow(
                      cells: [
                        DataCell(muted(k)),
                        for (final x in list)
                          DataCell(
                            Text(
                              x.snap.connected ||
                                      k == 'الدولة' ||
                                      k == 'مجموع الدفعات'
                                  ? f(x)
                                  : '—',
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ];
      }),
    ]);
  }
}

// ================================================================ usage

class UsageScreen extends StatefulWidget {
  UsageScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<LiveShop>? preview;
  @override
  State<UsageScreen> createState() => _UsageState();
}

class _UsageState extends State<UsageScreen> {
  late final Future<List<LiveShop>> _f = widget.preview != null
      ? Future.value(widget.preview)
      : loadLive(widget.hub!, widget.shops, activity: true);

  Widget _bars(String title, List<int> v, DateTime now) {
    final top = v.fold(1, (a, b) => a > b ? a : b);
    const days = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(title)),
            muted('المجموع ${v.fold(0, (a, b) => a + b)}'),
          ],
        ),
        _gap(8),
        SizedBox(
          height: 90,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < v.length; i++)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        '${v[i]}',
                        style: TextStyle(fontSize: 11, color: HubColors.label),
                      ),
                      Container(
                        height: 60 * v[i] / top + 2,
                        margin: EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                          color: HubColors.line,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      Text(
                        days[now
                                .subtract(Duration(days: v.length - 1 - i))
                                .weekday -
                            1],
                        style: TextStyle(fontSize: 11, color: HubColors.label),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return ToolFrame2('إحصائيات الاستعمال', [
      _info(
        'آخر 7 أيام لكل محل: الدخول الناجح، والعمليات جوّا التطبيق (بيع، تعديل…).',
      ),
      _future(
        _f,
        (list) => [
          for (final x in list) ...[
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: _title(x.shop.name)),
                      PillTag(
                        '${activeUsers(x.snap.authEvents, now)} مستخدم نشط',
                      ),
                    ],
                  ),
                  _gap(),
                  if (!x.snap.connected)
                    muted('مو متصل')
                  else ...[
                    _bars(
                      'الدخول',
                      perDay([
                        for (final e in x.snap.authEvents)
                          if (e['outcome'] == 'success') e,
                      ], now),
                      now,
                    ),
                    _gap(14),
                    _bars('العمليات', perDay(x.activity, now), now),
                  ],
                ],
              ),
            ),
            _gap(14),
          ],
        ],
      ),
    ]);
  }
}

// ================================================================ weekly report

class WeeklyReportScreen extends StatefulWidget {
  WeeklyReportScreen({
    super.key,
    this.hub,
    this.shops = const [],
    this.preview,
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final String? preview;
  @override
  State<WeeklyReportScreen> createState() => _WeeklyState();
}

class _WeeklyState extends State<WeeklyReportScreen> {
  late final Future<String> _f = widget.preview != null
      ? Future.value(widget.preview)
      : _load();

  Future<String> _load() async {
    final hub = widget.hub!;
    final now = DateTime.now();
    final live = await loadLive(hub, widget.shops);
    Future<List<Map<String, dynamic>>> t(String n) async {
      try {
        return _rows(await hub.from(n).select());
      } catch (_) {
        return const [];
      }
    }

    final r = await Future.wait([
      t('payments'),
      t('fx_rates'),
      t('billing'),
      t('contracts'),
    ]);
    final names = {for (final s in widget.shops) s.id: s.name};
    final audit = _rows(
      await hub
          .from('audit_log')
          .select()
          .gte(
            'at',
            now.subtract(const Duration(days: 7)).toUtc().toIso8601String(),
          ),
    );
    return weeklyReport(
      now: now,
      alerts: [
        ...billingAlerts(r[2], names, now),
        ...contractAlerts(r[3], names, now),
        for (final x in live) ...alertsFor(x.snap, now),
      ]..sort((a, b) => a.level.index.compareTo(b.level.index)),
      payments: r[0],
      usdPerUnit: {
        for (final f in r[1])
          '${f['currency']}': double.tryParse('${f['usd_per_unit']}') ?? 0,
      },
      audit: audit,
      scores: {for (final x in live) x.shop.name: x.score(now)},
    );
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('تقرير أسبوعي', [
    _info(
      'ملخص آخر 7 أيام. انسخه وابعته لحالك. الإرسال الأوتوماتيك بالإيميل كل أسبوع بدو قرار منك (مين بيبعت الإيميل).',
    ),
    _future(
      _f,
      (text) => [
        Panel(child: SelectableText(text, style: TextStyle(height: 1.7))),
        _gap(14),
        SizedBox(
          height: 54,
          child: FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) _snack(context, 'انتسخ التقرير');
            },
            child: Text('انسخ التقرير'),
          ),
        ),
      ],
    ),
  ]);
}

// ================================================================ new shop

class NewShopScreen extends StatefulWidget {
  NewShopScreen({super.key, this.hub, this.onDone});
  final SupabaseClient? hub;
  final VoidCallback? onDone;
  @override
  State<NewShopScreen> createState() => _NewShopState();
}

class _NewShopState extends State<NewShopScreen> {
  final _c = {
    for (final k in [
      'id',
      'name',
      'city',
      'url',
      'key',
      'amount',
      'currency',
      'due',
      'start',
      'end',
    ])
      k: TextEditingController(),
  };
  String _country = 'SA';
  bool _pilot = false, _busy = false, _permanent = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _c['currency']!.text = 'USD';
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String v(String k) => _c[k]!.text.trim();

  Future<void> _save() async {
    if (blockedByReadOnly(context)) return;
    final id = v('id').toLowerCase();
    if (!RegExp(r'^[a-z][a-z0-9_]{2,30}$').hasMatch(id)) {
      setState(
        () => _err = 'الرمز: حروف إنكليزية صغيرة وأرقام و _ (مثل gold_riyadh)',
      );
      return;
    }
    if (v('name').isEmpty) {
      setState(() => _err = 'اكتب اسم المحل');
      return;
    }
    var url = v('url');
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (!url.startsWith('https://') || url.length < 12) {
      setState(() => _err = 'حط رابط سيرفر المحل، بيبلّش بـ https://');
      return;
    }
    if (v('key').isEmpty) {
      setState(() => _err = 'حط المفتاح العام لسيرفر المحل');
      return;
    }
    if (v('key').startsWith('sb_secret') || v('key').contains('service_role')) {
      setState(
        () => _err = 'هاد مفتاح سري! حط المفتاح العام بس (publishable / anon)',
      );
      return;
    }
    if (v('start').isEmpty) {
      setState(() => _err = 'حط تاريخ بداية العقد');
      return;
    }
    if (!_permanent && v('end').isEmpty) {
      setState(() => _err = 'حط تاريخ نهاية العقد، أو اختار «دائم»');
      return;
    }
    final hub = widget.hub;
    if (hub == null) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    final check = await checkShopServer(url, v('key'));
    if (check != null) {
      if (mounted) {
        setState(() {
          _err = check;
          _busy = false;
        });
      }
      return;
    }
    try {
      await hub.from('shops').insert({
        'id': id,
        'name': v('name'),
        'country': _country,
        'city': v('city'),
        'server_url': url,
        'server_public_key': v('key'),
        'pilot': _pilot,
      });
      if (v('amount').isNotEmpty || v('due').isNotEmpty) {
        await hub.from('billing').upsert({
          'shop_id': id,
          'amount': double.tryParse(v('amount')),
          'currency': v('currency').toUpperCase(),
          'next_due': v('due').isEmpty ? null : v('due'),
        });
      }
      await hub.from('contracts').upsert({
        'shop_id': id,
        'starts_on': v('start'),
        'ends_on': _permanent ? null : v('end'),
        'permanent': _permanent,
      });
      await _audit(hub, 'add_shop', id, {
        'name': v('name'),
        'country': _country,
      });
      final push = await connectNewShopPush(
        hub,
        id: id,
        name: v('name'),
        country: _country,
        url: url,
        key: v('key'),
      );
      if (!mounted) return;
      _snack(context, 'انضاف «${v('name')}» ✓\n${push.message}');
      widget.onDone?.call();
      Navigator.of(context).pop();
    } catch (e) {
      setState(
        () => _err = e is PostgrestException && e.code == '23505'
            ? 'في محل بنفس الرمز'
            : 'ما زبط الحفظ: $e',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _f(String k, String hint) => Padding(
    padding: EdgeInsets.only(bottom: 10),
    child: TextField(controller: _c[k], decoration: pillInput(hint)),
  );

  @override
  Widget build(BuildContext context) => ToolFrame2('محل جديد بكبسة', [
    _info(
      'بيسجّل المحل بالقاعدة مع دفعته وعقده بخطوة وحدة. '
      'لازم يكون سيرفر المحل (Supabase على إيميل المحل) معمول قبل، '
      'وقبل الحفظ بتأكد إن الرابط والمفتاح شغالين ولبعض.',
    ),
    Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title('المحل'),
          _gap(),
          _f('name', 'اسم المحل'),
          _f('id', 'رمز بالإنكليزي (مثل gold_riyadh)'),
          PillTabs(
            labels: ['السعودية', 'سوريا'],
            index: _country == 'SA' ? 0 : 1,
            onTap: (i) => setState(() => _country = i == 0 ? 'SA' : 'SY'),
          ),
          _gap(10),
          _f('city', 'المدينة'),
          _f('url', 'رابط سيرفر المحل (https://….supabase.co)'),
          _f('key', 'المفتاح العام للسيرفر (publishable)'),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _pilot,
            onChanged: (x) => setState(() => _pilot = x == true),
            title: Text('محل تجربة (بتوصله التغييرات أول)'),
          ),
        ],
      ),
    ),
    _gap(14),
    Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title('الاشتراك والعقد'),
          _gap(),
          PillTabs(
            labels: ['مدة محددة', 'دائم'],
            index: _permanent ? 1 : 0,
            onTap: (i) => setState(() => _permanent = i == 1),
          ),
          _gap(10),
          Row(
            children: [
              Expanded(child: _f('amount', 'المبلغ')),
              SizedBox(width: 10),
              Expanded(child: _f('currency', 'العملة')),
            ],
          ),
          _f(
            'due',
            _permanent ? 'تاريخ الدفعة (2026-12-31)' : 'أول دفعة (2026-12-31)',
          ),
          if (_permanent)
            _f('start', 'بداية العقد (2026-12-15)')
          else
            Row(
              children: [
                Expanded(child: _f('start', 'بداية العقد')),
                SizedBox(width: 10),
                Expanded(child: _f('end', 'نهاية العقد')),
              ],
            ),
        ],
      ),
    ),
    _gap(14),
    if (_err != null)
      Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Text(_err!, style: TextStyle(color: HubColors.danger)),
      ),
    SizedBox(
      height: 56,
      child: FilledButton(
        onPressed: _busy ? null : _save,
        child: Text(_busy ? 'عم يحفظ…' : 'ضيف المحل'),
      ),
    ),
  ]);
}

// ================================================================ backups

/// The shop's settings as one JSON (license, staff, app config).
Future<Map<String, dynamic>?> shopSettingsBackup(ShopLink l) async {
  if (!await l.restore()) return null;
  final lic = await l.license();
  final uuid = lic?['shop_id'];
  if (uuid == null) return null;
  Map<String, dynamic>? cfg;
  try {
    cfg = ((await l.db.rpc('admin_app_config')) as Map).cast();
  } catch (_) {}
  return {
    'license': lic,
    'members': await l.members('$uuid'),
    'app_config': cfg,
  };
}

/// Daily automatic backup (called from the home screen, quietly).
Future<void> autoBackup(SupabaseClient hub, List<HubShop> shops) async {
  if (HubPrefs.readOnly) return;
  for (final s in shops) {
    try {
      final last = _rows(
        await hub
            .from('shop_backups')
            .select('taken_at')
            .eq('shop_id', s.id)
            .order('taken_at', ascending: false)
            .limit(1),
      );
      final at = last.isEmpty
          ? null
          : DateTime.tryParse('${last.first['taken_at']}');
      if (at != null && DateTime.now().difference(at).inHours < 24) continue;
      final data = await shopSettingsBackup(ShopLink(s, hub));
      if (data == null) continue;
      await hub.from('shop_backups').insert({'shop_id': s.id, 'data': data});
    } catch (_) {}
  }
}

class BackupScreen extends StatefulWidget {
  BackupScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<Map<String, dynamic>>? preview;
  @override
  State<BackupScreen> createState() => _BackupState();
}

class _BackupState extends State<BackupScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  String? _busy;

  Future<List<Map<String, dynamic>>> _load() async =>
      widget.preview ??
      _rows(
        await widget.hub!
            .from('shop_backups')
            .select('id, shop_id, taken_at')
            .order('taken_at', ascending: false)
            .limit(60),
      );

  Future<void> _take(HubShop s) async {
    if (blockedByReadOnly(context) || widget.hub == null) return;
    setState(() => _busy = s.id);
    try {
      final data = await shopSettingsBackup(ShopLink(s, widget.hub!));
      if (data == null) {
        if (mounted)
          _snack(context, 'المحل مو متصل: وصّله من لوحة مطوّر المحل');
      } else {
        await widget.hub!.from('shop_backups').insert({
          'shop_id': s.id,
          'data': data,
        });
        await _audit(widget.hub!, 'backup', s.id);
        if (mounted) _snack(context, 'انحفظت نسخة ✓');
      }
    } catch (e) {
      if (mounted) _snack(context, shopError(e));
    }
    if (mounted) {
      setState(() {
        _busy = null;
        _f = _load();
      });
    }
  }

  Future<void> _copy(Map<String, dynamic> b) async {
    if (widget.hub == null) return;
    final r = await widget.hub!
        .from('shop_backups')
        .select('data')
        .eq('id', b['id'])
        .single();
    await Clipboard.setData(
      ClipboardData(
        text: const JsonEncoder.withIndent('  ').convert(r['data']),
      ),
    );
    if (mounted) _snack(context, 'انتسخت النسخة (JSON)');
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('نسخ احتياطي', [
    _info(
      'نسخة من إعدادات كل محل (الترخيص، الموظفين، حد النسخة) بالقاعدة. بتنعمل لحالها مرة باليوم لما تفتح القاعدة، أو بكبسة. بيانات البيع بتضل بسيرفر المحل.',
    ),
    for (final s in widget.shops) ...[
      Panel(
        child: Row(
          children: [
            Expanded(child: _title(s.name)),
            SizedBox(
              height: 46,
              child: OutlinePill(
                _busy == s.id ? 'عم ياخد…' : 'خد نسخة هلق',
                onPressed: _busy == null ? () => _take(s) : null,
              ),
            ),
          ],
        ),
      ),
      _gap(10),
    ],
    _gap(6),
    _title('النسخ المحفوظة'),
    _gap(),
    _future(
      _f,
      (rows) => [
        if (rows.isEmpty) Panel(child: muted('لسا ما في نسخ')),
        for (final b in rows)
          Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Panel(
              padding: EdgeInsets.fromLTRB(18, 10, 10, 10),
              child: Row(
                children: [
                  Icon(Icons.backup_outlined, color: HubColors.line),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${widget.shops.where((s) => s.id == b['shop_id']).map((s) => s.name).firstOrNull ?? b['shop_id']} · ${fmtDate(b['taken_at'])}',
                    ),
                  ),
                  TextButton(onPressed: () => _copy(b), child: Text('انسخ')),
                ],
              ),
            ),
          ),
      ],
    ),
  ]);
}

// ================================================================ changelog

class ChangelogScreen extends StatefulWidget {
  ChangelogScreen({super.key, this.hub, this.preview});
  final SupabaseClient? hub;
  final List<Map<String, dynamic>>? preview;
  @override
  State<ChangelogScreen> createState() => _ChangelogState();
}

class _ChangelogState extends State<ChangelogScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() async =>
      widget.preview ??
      _rows(
        await widget.hub!
            .from('changelog')
            .select()
            .order('released_on', ascending: false)
            .order('id', ascending: false),
      );

  Future<void> _add() async {
    if (blockedByReadOnly(context) || widget.hub == null) return;
    final v = await askForm(context, 'نسخة جديدة', [
      'التطبيق (dar_dahab أو hub)',
      'رقم النسخة (1.3.13)',
      'التاريخ (فاضي = اليوم)',
      'نص التغييرات',
    ]);
    if (v == null || v[0].isEmpty || v[1].isEmpty) return;
    if (!RegExp(r'^\d+(\.\d+)+$').hasMatch(v[1])) {
      if (mounted) _snack(context, 'رقم النسخة لازم يكون منقّط متل 1.3.13');
      return;
    }
    await widget.hub!.from('changelog').insert({
      'app': v[0],
      'version': v[1],
      if (v[2].isNotEmpty) 'released_on': v[2],
      'notes': v[3],
    });
    setState(() => _f = _load());
  }

  String _app(Object? a) => switch ('$a') {
    'dar_dahab' => 'دار دهب',
    'hub' => 'قاعدة البيانات',
    _ => '$a',
  };

  @override
  Widget build(BuildContext context) => ToolFrame2(
    'سجل تغييرات النسخ',
    [
      _future(
        _f,
        (rows) => [
          if (rows.isEmpty)
            Panel(child: muted('لسا ما في نسخ مسجّلة. كبسة + لتضيف.')),
          for (final r in rows)
            Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        PillTag(
                          _app(r['app']),
                          filled: true,
                          color: HubColors.line,
                        ),
                        SizedBox(width: 8),
                        Text(
                          '${r['version']}',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Spacer(),
                        muted(dayOf(r['released_on'])),
                      ],
                    ),
                    if ('${r['notes'] ?? ''}'.isNotEmpty) ...[
                      _gap(8),
                      Text('${r['notes']}'),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    ],
    action: FloatingActionButton(
      backgroundColor: HubColors.line,
      foregroundColor: HubColors.onSand,
      onPressed: _add,
      child: Icon(Icons.add),
    ),
  );
}

// ================================================================ contracts

class ContractsScreen extends StatefulWidget {
  ContractsScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<Map<String, dynamic>>? preview;
  @override
  State<ContractsScreen> createState() => _ContractsState();
}

class _ContractsState extends State<ContractsScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() async =>
      widget.preview ?? _rows(await widget.hub!.from('contracts').select());

  Future<void> _edit(HubShop s, Map<String, dynamic>? c) async {
    if (blockedByReadOnly(context) || widget.hub == null) return;
    final v = await askForm(
      context,
      'عقد · ${s.name}',
      [
        'بداية العقد (2026-12-01)',
        'نهاية العقد (2027-12-01)',
        'ذكّرني قبل (أيام)',
        'نص الشروط',
      ],
      initial: [
        '${c?['starts_on'] ?? ''}',
        '${c?['ends_on'] ?? ''}',
        '${c?['remind_days'] ?? 30}',
        '${c?['terms'] ?? ''}',
      ],
    );
    if (v == null) return;
    try {
      final keepPermanent = c?['permanent'] == true && v[1].isEmpty;
      await widget.hub!.from('contracts').upsert({
        'shop_id': s.id,
        'starts_on': v[0].isEmpty ? null : v[0],
        'ends_on': v[1].isEmpty ? null : v[1],
        'permanent': keepPermanent,
        'remind_days': int.tryParse(v[2]) ?? 30,
        'terms': v[3],
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      await _audit(widget.hub!, 'set_contract', s.id, {'ends_on': v[1]});
    } catch (e) {
      if (mounted)
        _snack(context, 'ما زبط الحفظ (التاريخ لازم يكون 2027-12-01)');
    }
    setState(() => _f = _load());
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return ToolFrame2('عقود المحلات', [
      _info('عقد كل محل مع تذكير قبل نهايته (بيطلع كمان بالتنبيهات).'),
      _future(
        _f,
        (rows) => [
          for (final s in widget.shops)
            ...() {
              final c = rows.where((r) => r['shop_id'] == s.id).firstOrNull;
              final d = c == null ? null : contractDaysLeft(c, now);
              return [
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: _title(s.name)),
                          if (d != null)
                            PillTag(
                              d < 0 ? 'خلص من ${-d} يوم' : 'باقي $d يوم',
                              color: d < 0
                                  ? HubColors.danger
                                  : d <= ((c!['remind_days'] as num?) ?? 30)
                                  ? HubColors.line
                                  : HubColors.sage,
                            ),
                        ],
                      ),
                      _gap(6),
                      muted(
                        c == null
                            ? 'ما في عقد مسجّل'
                            : c['permanent'] == true
                            ? 'عقد دائم من ${dayOf(c['starts_on'])}'
                            : 'من ${dayOf(c['starts_on'])} لـ ${dayOf(c['ends_on'])} · تذكير قبل ${c['remind_days']} يوم',
                      ),
                      if ('${c?['terms'] ?? ''}'.isNotEmpty) ...[
                        _gap(6),
                        Text('${c!['terms']}'),
                      ],
                      _gap(),
                      SizedBox(
                        height: 48,
                        child: OutlinePill(
                          c == null ? 'سجّل العقد' : 'عدّل العقد',
                          onPressed: () => _edit(s, c),
                        ),
                      ),
                    ],
                  ),
                ),
                _gap(14),
              ];
            }(),
        ],
      ),
    ]);
  }
}

// ================================================================ shops map

class ShopsMapScreen extends StatefulWidget {
  ShopsMapScreen({super.key, this.hub, this.shops = const []});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  @override
  State<ShopsMapScreen> createState() => _MapState();
}

class _MapState extends State<ShopsMapScreen> {
  late List<HubShop> _shops = widget.shops;

  Future<void> _city(HubShop s) async {
    if (blockedByReadOnly(context) || widget.hub == null) return;
    final v = await askForm(
      context,
      'مدينة ${s.name}',
      ['المدينة'],
      initial: [s.city],
    );
    if (v == null) return;
    await widget.hub!.from('shops').update({'city': v[0]}).eq('id', s.id);
    final rows = await widget.hub!.from('shops').select().order('created_at');
    setState(() => _shops = [for (final r in rows) HubShop.fromRow(r)]);
  }

  @override
  Widget build(BuildContext context) {
    final byCountry = <String, Map<String, List<HubShop>>>{};
    for (final s in _shops) {
      byCountry
          .putIfAbsent(s.country, () => {})
          .putIfAbsent(s.city.isEmpty ? 'بلا مدينة' : s.city, () => [])
          .add(s);
    }
    String ar(String c) => c == 'SY'
        ? 'سوريا'
        : c == 'SA'
        ? 'السعودية'
        : c;
    return ToolFrame2('خريطة المحلات', [
      _info('المحلات حسب الدولة والمدينة. كبسة على محل لتعدّل مدينته.'),
      for (final MapEntry(key: country, value: cities)
          in byCountry.entries) ...[
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.public, color: HubColors.line),
                  SizedBox(width: 8),
                  Expanded(child: _title(ar(country))),
                  PillTag(
                    '${cities.values.fold(0, (a, l) => a + l.length)} محل',
                  ),
                ],
              ),
              _gap(),
              for (final MapEntry(key: city, value: list)
                  in cities.entries) ...[
                Row(
                  children: [
                    Icon(Icons.place_outlined, size: 18, color: HubColors.sage),
                    SizedBox(width: 6),
                    Text(city, style: TextStyle(fontWeight: FontWeight.w700)),
                    SizedBox(width: 6),
                    muted('(${list.length})'),
                  ],
                ),
                _gap(6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in list)
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _city(s),
                        child: PillTag(s.name),
                      ),
                  ],
                ),
                _gap(),
              ],
            ],
          ),
        ),
        _gap(14),
      ],
    ]);
  }
}

// ================================================================ currencies

class CurrenciesScreen extends StatefulWidget {
  CurrenciesScreen({super.key, this.hub, this.preview});
  final SupabaseClient? hub;
  final (List<Map<String, dynamic>>, List<Map<String, dynamic>>)? preview;
  @override
  State<CurrenciesScreen> createState() => _CurrenciesState();
}

class _CurrenciesState extends State<CurrenciesScreen> {
  late Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _f =
      widget.preview != null ? Future.value(widget.preview) : _load();

  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>
  _load() async => (
    _rows(await widget.hub!.from('fx_rates').select().order('currency')),
    _rows(await widget.hub!.from('payments').select()),
  );

  Future<void> _rate([Map<String, dynamic>? r]) async {
    if (blockedByReadOnly(context) || widget.hub == null) return;
    final v = await askForm(
      context,
      'سعر صرف',
      ['العملة (SAR، SYP، TRY…)', 'كم دولار بتسوى الوحدة (مثلاً 0.2667)'],
      initial: ['${r?['currency'] ?? ''}', '${r?['usd_per_unit'] ?? ''}'],
    );
    if (v == null) return;
    final rate = double.tryParse(v[1]);
    if (!RegExp(r'^[A-Za-z]{3}$').hasMatch(v[0]) || rate == null || rate <= 0) {
      if (mounted) _snack(context, 'اكتب رمز عملة من 3 حروف وسعر أكبر من صفر');
      return;
    }
    await widget.hub!.from('fx_rates').upsert({
      'currency': v[0].toUpperCase(),
      'usd_per_unit': rate,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    setState(() => _f = _load());
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('تعدد العملات', [
    _info(
      'الدفعات بأي عملة، والمجموع بالدولار حسب أسعار الصرف يلي بتحطها إنت.',
    ),
    _future(_f, (d) {
      final (rates, pays) = d;
      final m = {
        for (final r in rates)
          '${r['currency']}': double.tryParse('${r['usd_per_unit']}') ?? 0,
      };
      final now = DateTime.now();
      bool thisYear(Object? v) => DateTime.tryParse('$v')?.year == now.year;
      bool thisMonth(Object? v) {
        final t = DateTime.tryParse('$v');
        return t?.year == now.year && t?.month == now.month;
      }

      final (all, missing) = totalUsd(pays, m);
      final (year, _) = totalUsd([
        for (final p in pays)
          if (thisYear(p['paid_on'])) p,
      ], m);
      final (month, _) = totalUsd([
        for (final p in pays)
          if (thisMonth(p['paid_on'])) p,
      ], m);
      final byCur = <String, double>{};
      for (final p in pays) {
        final c = '${p['currency'] ?? 'USD'}';
        byCur[c] = (byCur[c] ?? 0) + (double.tryParse('${p['amount']}') ?? 0);
      }
      Widget stat(String k, double v) => Expanded(
        child: Panel(
          padding: EdgeInsets.symmetric(vertical: 16, horizontal: 10),
          child: Column(
            children: [
              Text(
                '\$${v.toStringAsFixed(0)}',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              muted(k),
            ],
          ),
        ),
      );
      return [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              stat('هالشهر', month),
              SizedBox(width: 10),
              stat('هالسنة', year),
              SizedBox(width: 10),
              stat('الكل', all),
            ],
          ),
        ),
        if (missing.isNotEmpty) ...[
          _gap(8),
          Text(
            'ما في سعر صرف لـ: ${missing.join('، ')} (ما انحسبت)',
            style: TextStyle(color: HubColors.danger),
          ),
        ],
        _gap(16),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _title('حسب العملة'),
              _gap(8),
              if (byCur.isEmpty) muted('لسا ما في دفعات'),
              for (final MapEntry(key: c, value: v) in byCur.entries)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text('${v.toStringAsFixed(2)} $c')),
                      muted(
                        m[c] == null && c != 'USD'
                            ? 'بلا سعر'
                            : '≈ \$${(v * (c == 'USD' ? 1 : m[c]!)).toStringAsFixed(2)}',
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        _gap(16),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _title('أسعار الصرف'),
              _gap(8),
              for (final r in rates)
                InkWell(
                  onTap: () => _rate(r),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(child: Text('1 ${r['currency']}')),
                        Text('= \$${r['usd_per_unit']}'),
                        SizedBox(width: 10),
                        muted(dayOf(r['updated_at'])),
                      ],
                    ),
                  ),
                ),
              _gap(8),
              SizedBox(
                height: 48,
                child: OutlinePill('ضيف أو عدّل سعر', onPressed: () => _rate()),
              ),
            ],
          ),
        ),
      ];
    }),
  ]);
}

// ================================================================ team (support staff)

class TeamScreen extends StatefulWidget {
  TeamScreen({super.key, this.hub, this.preview});
  final SupabaseClient? hub;
  final List<Map<String, dynamic>>? preview;
  @override
  State<TeamScreen> createState() => _TeamState();
}

class _TeamState extends State<TeamScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() async =>
      widget.preview ??
      _rows(await widget.hub!.from('developers').select().order('created_at'));

  Future<void> _add() async {
    if (widget.hub == null) return;
    if (!HubPrefs.admin) {
      _snack(context, 'بس المدير بيضيف موظفين');
      return;
    }
    final v = await askForm(context, 'موظف دعم جديد', ['الإيميل', 'الاسم']);
    if (v == null || !v[0].contains('@')) return;
    try {
      await widget.hub!.from('developers').insert({
        'email': v[0].toLowerCase(),
        'name': v[1],
        'role': 'support',
      });
      await _audit(widget.hub!, 'add_support', null, {
        'email': v[0].toLowerCase(),
      });
    } catch (e) {
      if (mounted) _snack(context, 'ما زبط: $e');
    }
    setState(() => _f = _load());
  }

  Future<void> _remove(Map<String, dynamic> d) async {
    if (widget.hub == null || !HubPrefs.admin) return;
    if (!await confirmDialog(
      context,
      'شيل ${d['email']}؟',
      'ما عاد فيه يفوت على القاعدة.',
    ))
      return;
    await widget.hub!.from('developers').delete().eq('email', d['email']);
    await _audit(widget.hub!, 'remove_support', null, {'email': d['email']});
    setState(() => _f = _load());
  }

  @override
  Widget build(BuildContext context) => ToolFrame2(
    'موظفي الدعم',
    [
      _info(
        'موظف الدعم بيفوت على القاعدة وبيشوف كلشي، بس ما بيقدر يعدّل ولا شي (السيرفر نفسه بيرفض). بعد ما تضيف إيميله، اعمله حساب دخول من لوحة Supabase (Add user).',
      ),
      _future(
        _f,
        (rows) => [
          for (final d in rows)
            Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Panel(
                padding: EdgeInsets.fromLTRB(18, 12, 10, 12),
                child: Row(
                  children: [
                    Icon(
                      d['role'] == 'support'
                          ? Icons.support_agent_outlined
                          : Icons.verified_user_outlined,
                      color: HubColors.line,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${(d['name'] ?? '').toString().isEmpty ? d['email'] : d['name']}',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          muted('${d['email']}'),
                        ],
                      ),
                    ),
                    PillTag(d['role'] == 'support' ? 'دعم · قراءة بس' : 'مدير'),
                    if (d['role'] == 'support')
                      IconButton(
                        tooltip: 'شيل',
                        icon: Icon(Icons.close, color: HubColors.danger),
                        onPressed: () => _remove(d),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ],
    action: FloatingActionButton(
      backgroundColor: HubColors.line,
      foregroundColor: HubColors.onSand,
      onPressed: _add,
      child: Icon(Icons.person_add_alt),
    ),
  );
}

// ================================================================ pilot shops

class PilotScreen extends StatefulWidget {
  PilotScreen({super.key, this.hub, this.shops = const []});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  @override
  State<PilotScreen> createState() => _PilotState();
}

class _PilotState extends State<PilotScreen> {
  late final Map<String, bool> _on = {
    for (final s in widget.shops) s.id: s.pilot,
  };

  Future<void> _set(HubShop s, bool v) async {
    if (blockedByReadOnly(context)) return;
    setState(() => _on[s.id] = v);
    if (widget.hub == null) return;
    try {
      await widget.hub!.from('shops').update({'pilot': v}).eq('id', s.id);
      await _audit(widget.hub!, 'set_pilot', s.id, {'pilot': v});
    } catch (e) {
      if (mounted) {
        setState(() => _on[s.id] = !v);
        _snack(context, 'ما زبط: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('تجربة ميزة على محل', [
    _info(
      'اختار محلات التجربة. بشاشة «رسائل وثيمات وإقفال» فيك تبعت أي تغيير لمحلات التجربة بس، وبعد ما تتأكد بتعمّمه عالكل. (تشغيل ميزة جديدة جوّا تطبيق المحل بدو دعم من التطبيق نفسه بنسخة جاية)',
    ),
    for (final s in widget.shops)
      Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Panel(
          padding: EdgeInsets.fromLTRB(18, 6, 10, 6),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeTrackColor: HubColors.sage,
            title: Text(s.name, style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: muted(_on[s.id] == true ? 'محل تجربة' : 'عادي'),
            value: _on[s.id] == true,
            onChanged: (v) => _set(s, v),
          ),
        ),
      ),
  ]);
}

// ================================================================ maintenance

class MaintenanceScreen extends StatefulWidget {
  MaintenanceScreen({super.key, this.hub, this.shops = const []});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  @override
  State<MaintenanceScreen> createState() => _MaintenanceState();
}

class _MaintenanceState extends State<MaintenanceScreen> {
  late final Map<String, bool> _on = {
    for (final s in widget.shops) s.id: s.maintenance,
  };
  final _msg = TextEditingController(
    text: 'التطبيق بالصيانة هلق، رح يرجع بعد شوي. شكراً لصبركم.',
  );
  String? _busy;

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  /// On: message to the owner + pause. Off: unpause + clear the message.
  Future<void> _set(HubShop s, bool v) async {
    if (blockedByReadOnly(context) || widget.hub == null) return;
    if (!await confirmDialog(
      context,
      v ? 'صيانة لـ ${s.name}؟' : 'إنهاء الصيانة لـ ${s.name}؟',
      v
          ? 'المحل بيتوقف مؤقتاً وبتطلعله رسالة الصيانة.'
          : 'المحل بيرجع يشتغل وبتنشال الرسالة.',
    )) {
      return;
    }
    setState(() => _busy = s.id);
    final l = ShopLink(s, widget.hub!);
    try {
      if (!await l.restore()) throw Exception();
      final id = (await l.license())?['shop_id'];
      if (id == null) throw Exception();
      await l.setOwnerMessage('$id', v ? _msg.text : '');
      await l.setPaused('$id', v);
      await widget.hub!.from('shops').update({'maintenance': v}).eq('id', s.id);
      await _audit(widget.hub!, 'set_maintenance', s.id, {'on': v});
      setState(() => _on[s.id] = v);
    } catch (e) {
      if (mounted)
        _snack(
          context,
          e is ReadOnlyError ? e.toString() : 'المحل مو متصل أو السيرفر رفض',
        );
    }
    if (mounted) setState(() => _busy = null);
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('وضع الصيانة', [
    _info(
      'بيوقّف المحل مؤقتاً مع رسالة صيانة لصاحبه، وبكبسة بيرجع متل ما كان.',
    ),
    Panel(
      child: TextField(
        controller: _msg,
        maxLines: 3,
        decoration: pillInput('رسالة الصيانة'),
      ),
    ),
    _gap(14),
    for (final s in widget.shops)
      Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Panel(
          padding: EdgeInsets.fromLTRB(18, 6, 10, 6),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeTrackColor: HubColors.danger,
            title: Text(s.name, style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: muted(
              _busy == s.id
                  ? 'عم ينفّذ…'
                  : _on[s.id] == true
                  ? 'بالصيانة'
                  : 'شغّال',
            ),
            value: _on[s.id] == true,
            onChanged: _busy == null ? (v) => _set(s, v) : null,
          ),
        ),
      ),
  ]);
}

// ================================================================ settings

/// «وضع ليلي»، «قفل تلقائي»، «وضع قراءة بس» in one place.
class HubSettingsScreen extends StatefulWidget {
  HubSettingsScreen({super.key, this.hub, required this.onTheme});
  final SupabaseClient? hub;
  final VoidCallback onTheme;
  @override
  State<HubSettingsScreen> createState() => _SettingsState();
}

class _SettingsState extends State<HubSettingsScreen> {
  bool _ro = HubPrefs.readOnly;
  bool _bioOk = false;

  @override
  void initState() {
    super.initState();
    HubSecurity.bioAvailable().then((v) {
      if (mounted) setState(() => _bioOk = v);
    });
  }

  Future<void> _pin() async {
    if (HubSecurity.hasPin &&
        !await HubSecurity.verify(context, 'الـ PIN الحالي')) {
      return;
    }
    if (!mounted) return;
    final a = await askPin(context, 'PIN جديد (4 لـ 6 أرقام)');
    if (a == null || !mounted) return;
    if (!HubSecurity.validPin(a)) {
      _snack(context, 'الـ PIN لازم يكون 4 لـ 6 أرقام');
      return;
    }
    final b = await askPin(context, 'عيد الـ PIN');
    if (b != a) {
      if (mounted) _snack(context, 'ما تطابقوا، جرّب كمان مرة');
      return;
    }
    await HubSecurity.setPin(a);
    if (mounted) {
      setState(() {});
      _snack(context, 'انحفظ الـ PIN ✓');
    }
  }

  Future<void> _removePin() async {
    if (!await HubSecurity.verify(context, 'شيل الـ PIN')) return;
    await HubSecurity.setPin(null);
    if (mounted) setState(() {});
  }

  Widget _sw(String t, String sub, bool v, ValueChanged<bool>? f, IconData i) =>
      Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Panel(
          padding: EdgeInsets.fromLTRB(18, 8, 10, 8),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(i, color: HubColors.line),
            activeTrackColor: HubColors.sage,
            title: Text(t, style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: muted(sub),
            value: v,
            onChanged: f,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ToolFrame2('الإعدادات', [
    _sw('وضع ليلي', 'ألوان غامقة من نفس الألوان المعتمدة', HubPrefs.dark, (
      v,
    ) async {
      await HubPrefs.setDark(v);
      widget.onTheme();
    }, Icons.dark_mode_outlined),
    // «ثيم المحل»: the hub in a shop's own colours (one chip per shop).
    Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.palette_outlined, color: HubColors.line),
                SizedBox(width: 12),
                Text(
                  'ثيم المحل',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            SizedBox(height: 4),
            muted('القاعدة بنفس ألوان واجهة المحل'),
            SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (id, name) in [
                  ('', 'القاعدة'),
                  for (final t in shopThemes) (t.id, t.nameAr),
                ])
                  ChoiceChip(
                    key: ValueKey('shopTheme_$id'),
                    label: Text(name),
                    selected: HubPrefs.themeShop == id,
                    shape: StadiumBorder(),
                    onSelected: (_) async {
                      await HubPrefs.setThemeShop(id);
                      widget.onTheme();
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
    _sw(
      'قفل تلقائي',
      'بعد ${HubPrefs.lockMinutes} دقايق بلا استعمال بتنقفل وبتطلب كلمة السر',
      HubPrefs.autoLock,
      (v) async {
        await HubPrefs.setAutoLock(v);
        setState(() {});
      },
      Icons.lock_clock_outlined,
    ),
    _sw(
      'وضع قراءة بس',
      HubPrefs.admin
          ? 'ما بيصير أي تعديل لا عالقاعدة ولا عالمحلات (للأمان) لحتى تطفيه'
          : 'حساب دعم: دايماً قراءة بس',
      _ro,
      HubPrefs.admin && widget.hub != null
          ? (v) async {
              try {
                await HubPrefs.setReadOnly(widget.hub!, v);
                setState(() => _ro = v);
              } catch (e) {
                if (context.mounted) _snack(context, 'ما زبط: $e');
              }
            }
          : null,
      Icons.visibility_outlined,
    ),
    SizedBox(height: 8),
    _title('بصمة و PIN'),
    _gap(10),
    Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.pin_outlined, color: HubColors.line),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PIN', style: TextStyle(fontWeight: FontWeight.w700)),
                    muted(
                      HubSecurity.hasPin
                          ? 'مفعّل: بيفتح القفل وبيأكّد الأشياء الخطيرة'
                          : 'مو مفعّل',
                    ),
                  ],
                ),
              ),
            ],
          ),
          _gap(),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinePill(
                    HubSecurity.hasPin ? 'غيّر الـ PIN' : 'حط PIN',
                    onPressed: _pin,
                  ),
                ),
              ),
              if (HubSecurity.hasPin) ...[
                SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinePill(
                      'شيله',
                      danger: true,
                      onPressed: _removePin,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    ),
    _gap(10),
    _sw(
      'البصمة',
      _bioOk ? 'بصمة أو وجه هالجهاز' : 'هالجهاز ما بيدعمها (أو ويب)',
      HubSecurity.bioOn,
      _bioOk
          ? (v) async {
              if (v) {
                HubSecurity.bioOn = true; // bio() only asks when on
                final ok = await HubSecurity.bio('فعّل البصمة');
                HubSecurity.bioOn = false;
                if (!ok) return;
              }
              await HubSecurity.setBio(v);
              setState(() {});
            }
          : null,
      Icons.fingerprint,
    ),
    _sw(
      'تأكيد بالبصمة',
      'الأشياء الخطيرة (إيقاف، صيانة، حظر، رسائل للكل…) بتطلب البصمة أو الـ PIN',
      HubSecurity.secureConfirm,
      (v) async {
        if (!v && !await HubSecurity.verify(context, 'طفّي التأكيد')) return;
        await HubSecurity.setSecureConfirm(v);
        setState(() {});
      },
      Icons.verified_user_outlined,
    ),
  ]);
}

// ================================================================ export whole hub

const hubTables = [
  'shops',
  'billing',
  'payments',
  'contracts',
  'shop_notes',
  'message_templates',
  'changelog',
  'fx_rates',
  'shop_backups',
  'shop_access',
  'developers',
  'hub_settings',
  'audit_log',
];

class ExportScreen extends StatefulWidget {
  ExportScreen({super.key, this.hub});
  final SupabaseClient? hub;
  @override
  State<ExportScreen> createState() => _ExportState();
}

class _ExportState extends State<ExportScreen> {
  bool _busy = false;
  String? _done;

  Future<void> _go() async {
    final hub = widget.hub;
    if (hub == null) return;
    setState(() {
      _busy = true;
      _done = null;
    });
    final out = <String, dynamic>{
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'tables': <String, dynamic>{},
    };
    var n = 0;
    for (final t in hubTables) {
      try {
        final r = _rows(await hub.from(t).select());
        (out['tables'] as Map)[t] = r;
        n += r.length;
      } catch (_) {}
    }
    final d = DateTime.now();
    final name =
        'qaedat-albayanat-${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}.json';
    try {
      final where = await saveTextFile(
        name,
        const JsonEncoder.withIndent('  ').convert(out),
      );
      await _audit(hub, 'export_hub', null, {'rows': n});
      setState(() => _done = 'انحفظ ($n سطر): $where');
    } catch (e) {
      setState(() => _done = 'ما زبط الحفظ: $e');
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('تصدير القاعدة', [
    _info(
      'نسخة كاملة من كل جداول القاعدة بملف JSON واحد (المحلات، الدفعات، العقود، الملاحظات، النسخ الاحتياطية، السجل…). احفظه بمكان آمن، لأنو فيه بيانات المحلات.',
    ),
    Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final t in hubTables) PillTag(t)],
          ),
          _gap(16),
          SizedBox(
            height: 56,
            child: FilledButton(
              onPressed: _busy || widget.hub == null ? null : _go,
              child: Text(_busy ? 'عم يصدّر…' : 'صدّر نسخة كاملة'),
            ),
          ),
          if (_done != null) ...[_gap(), Text(_done!)],
        ],
      ),
    ),
  ]);
}

// ================================================================ gold prices

/// «أسعار الدهب»: the hub's own 15-minute fetch (sp-today gold, Telegram
/// dollar), via hub_prices() (migration v005). Same sources as Dar Dahab.
class GoldPricesScreen extends StatefulWidget {
  GoldPricesScreen({super.key, this.hub, this.preview});
  final SupabaseClient? hub;
  final Map<String, dynamic>? preview;
  @override
  State<GoldPricesScreen> createState() => _GoldPricesState();
}

class _GoldPricesState extends State<GoldPricesScreen> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async =>
      widget.preview ??
      ((await widget.hub!.rpc('hub_prices', params: {'p_hours': 48})) as Map)
          .cast();

  String _num(Object? v) {
    final d = double.tryParse('${v ?? ''}');
    if (d == null) return '—';
    return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('أسعار الدهب', [
    _info(
      'من جلب السيرفر كل ربع ساعة (sp-today للدهب، وتلغرام للدولار)، نفس مصادر دار دهب.',
    ),
    _future(_f, (d) {
      final gold =
          ((d['gold'] as Map?)?['gold'] as Map?)?.cast<String, dynamic>() ?? {};
      final fx = (d['fx'] as Map?)?.cast<String, dynamic>();
      final hist = [
        for (final h in (d['history'] as List? ?? const []))
          double.tryParse('${(h as Map)['g21']}') ?? 0,
      ];
      final run = (d['last_run'] as Map?)?.cast<String, dynamic>();
      final ok = run != null && run['gold_status'] == 'ok';
      final karats = gold.keys.toList()
        ..sort((a, b) => int.parse(b).compareTo(int.parse(a)));
      return [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: _title('الدهب (دولار للغرام)')),
                  PillTag(
                    ok ? 'شغّال' : 'متوقف',
                    color: ok ? HubColors.sage : HubColors.danger,
                  ),
                ],
              ),
              _gap(6),
              muted('آخر سعر: ${fmtDate((d['gold'] as Map?)?['taken_at'])}'),
              _gap(),
              Row(
                children: [
                  Expanded(child: muted('العيار')),
                  SizedBox(width: 90, child: muted('شراء')),
                  SizedBox(width: 90, child: muted('مبيع')),
                ],
              ),
              for (final k in karats)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'عيار $k',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(
                        width: 90,
                        child: Text(_num((gold[k] as Map)['usd_buy'])),
                      ),
                      SizedBox(
                        width: 90,
                        child: Text(_num((gold[k] as Map)['usd_sell'])),
                      ),
                    ],
                  ),
                ),
              if (karats.isEmpty) muted('لسا ما في أسعار'),
            ],
          ),
        ),
        _gap(14),
        Panel(
          child: Row(
            children: [
              Icon(Icons.attach_money, color: HubColors.line),
              SizedBox(width: 10),
              Expanded(child: _title('الدولار')),
              Text(
                'شراء ${_num(fx?['usd_buy'])} · مبيع ${_num(fx?['usd_sell'])}',
              ),
            ],
          ),
        ),
        _gap(14),
        if (hist.length > 1)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _title('عيار 21 آخر 48 ساعة'),
                _gap(6),
                muted(
                  'من ${_num(hist.reduce(min))} لـ ${_num(hist.reduce(max))}',
                ),
                _gap(),
                SizedBox(
                  height: 120,
                  child: CustomPaint(
                    painter: _LinePainter(hist, HubColors.line),
                  ),
                ),
              ],
            ),
          ),
        _gap(14),
        SizedBox(
          height: 50,
          child: OutlinePill(
            'حدّث',
            onPressed: () => setState(() => _f = _load()),
          ),
        ),
      ];
    }),
  ]);
}

/// Flat line chart (no gradient fill).
class _LinePainter extends CustomPainter {
  _LinePainter(this.v, this.c);
  final List<double> v;
  final Color c;
  @override
  void paint(Canvas canvas, Size size) {
    final lo = v.reduce(min), hi = v.reduce(max);
    final span = hi - lo == 0 ? 1 : hi - lo;
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      // RTL screen, but time runs left → right like every price chart.
      final x = size.width * i / (v.length - 1);
      final y = size.height - (v[i] - lo) / span * (size.height - 8) - 4;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_LinePainter o) => o.v != v;
}

/// Checks that [url] is a live Supabase server and [key] is its public key
/// (auth settings answer only with the right key). Null = fine, else the
/// reason in Syrian.
Future<String?> checkShopServer(String url, String key) async {
  final Uri u;
  try {
    u = Uri.parse('$url/auth/v1/settings');
  } catch (_) {
    return 'الرابط مو مزبوط';
  }
  try {
    final r = await http
        .get(u, headers: {'apikey': key})
        .timeout(const Duration(seconds: 15));
    if (r.statusCode == 200) return null;
    if (r.statusCode == 401 || r.statusCode == 403) {
      return 'المفتاح مو لهالسيرفر، تأكد منو';
    }
    return 'السيرفر ردّ بخطأ (${r.statusCode})، تأكد من الرابط';
  } catch (_) {
    return 'ما قدرت وصّل للسيرفر، تأكد من الرابط والنت';
  }
}
