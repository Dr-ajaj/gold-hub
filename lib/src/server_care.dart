/// «صحة السيرفرات» (2026-12-26): the hub's server and every shop's, by
/// country; clearing chosen records and taking a full copy. Shop records go
/// through the shop's own `storage_clean` / `shop_export` (v177); sales,
/// customers, stock and the change log are never deleted.
library;

import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'finger_pager.dart';
import 'export/save_file.dart';
import 'hub_prefs.dart';
import 'shell/ui.dart' show MiniSwitch, SegBar;
import 'shop_link.dart';
import 'shop_lists.dart' show ChoicePill;
import 'theme.dart';
import 'tool_screens_2.dart';
import 'tool_screens_3.dart' show LiveShop, loadLive;
import 'widgets.dart';

/// First shop SQL version with `storage_clean` and `shop_export`.
const careVersion = 177;

/// Hub tables that make up the hub's own copy (no push tokens or secrets).
const hubCopyTables = [
  'shops', 'shop_access', 'shop_profiles', 'shop_plans', 'plans', 'billing', //
  'payments', 'contracts', 'shop_notes', 'message_templates', 'shop_handoff',
  'shop_backups', 'changelog', 'fx_rates', 'hub_settings',
];

/// The hub's tables as one JSON file, read 1000 rows at a time.
Future<String> hubCopy(SupabaseClient hub) async {
  final out = <String, Object?>{};
  for (final t in hubCopyTables) {
    final rows = <dynamic>[];
    while (true) {
      final page = await hub
          .from(t)
          .select()
          .range(rows.length, rows.length + 999);
      rows.addAll(page);
      if (page.length < 1000) break;
    }
    out[t] = rows;
  }
  return jsonEncode({
    'format': 'gold-hub-export',
    'at': DateTime.now().toUtc().toIso8601String(),
    'tables': out,
  });
}

/// A new developer key pair for opening shop backups. Same file format as the
/// shop app's `backup_crypto.dart`; the private half never leaves this device
/// except in the saved file.
Future<({String publicKey, String privateFile})> newDeveloperKey() async {
  final pair = await X25519().newKeyPair();
  final pub = base64Encode((await pair.extractPublicKey()).bytes);
  final priv = base64Encode(await pair.extractPrivateKeyBytes());
  return (
    publicKey: pub,
    privateFile: jsonEncode({
      'format': 'gold-shop-developer-key',
      'public': pub,
      'private': priv,
    }),
  );
}

String _mb(Object? b) =>
    b is num ? '${(b / 1048576).toStringAsFixed(1)} ميغا' : '—';

String _day() => DateTime.now().toIso8601String().split('T').first;

Widget _line(String k, Widget v) => Padding(
  padding: EdgeInsets.symmetric(vertical: 5),
  child: Row(
    children: [
      Expanded(child: Text(k)),
      v,
    ],
  ),
);

Widget _head(String name, bool ok) => Row(
  children: [
    Expanded(
      child: Text(
        name,
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    PillTag(
      ok ? 'متصل' : 'غير متصل',
      color: ok ? HubColors.sage : HubColors.danger,
    ),
  ],
);

Widget _size(Map<String, dynamic> s) {
  final used = (s['used_bytes'] ?? s['db_bytes']) as num;
  final limit = s['limit_bytes'] as num;
  final pct = (s['pct'] as num?) ?? (used * 1000 / limit).round() / 10;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _line('المساحة $pct%', muted('${_mb(used)} من ${_mb(limit)}')),
      SizedBox(height: 4),
      ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(
          value: (pct / 100).clamp(0, 1).toDouble(),
          minHeight: 8,
          color: pct >= 90
              ? HubColors.danger
              : pct >= 80
              ? HubColors.warn
              : HubColors.sage,
          backgroundColor: HubColors.edge,
        ),
      ),
    ],
  );
}

/// Records with a switch each; [picked] holds the keys that are on.
Widget _picks(
  List<(String, String)> items,
  Set<String> picked,
  VoidCallback changed,
) => Panel(
  child: Column(
    children: [
      for (final i in items)
        _line(
          i.$2,
          MiniSwitch(
            key: ValueKey('clean_${i.$1}'),
            label: i.$2,
            value: picked.contains(i.$1),
            onChanged: (v) {
              v ? picked.add(i.$1) : picked.remove(i.$1);
              changed();
            },
          ),
        ),
    ],
  ),
);

Widget _wide(String text, VoidCallback? onTap, {bool filled = false}) =>
    Padding(
      padding: EdgeInsets.only(top: 10),
      child: filled
          ? FilledButton(
              key: ValueKey(text),
              onPressed: onTap,
              child: Text(text),
            )
          : OutlinedButton(
              key: ValueKey(text),
              onPressed: onTap,
              child: Text(text),
            ),
    );

Future<bool> _confirm(
  BuildContext context,
  String title,
  String body,
  String ok,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: HubColors.card,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(ok),
          ),
        ],
      ),
    ) ??
    false;

/// Runs [job] and says how it ended.
Future<void> _run(BuildContext context, Future<String> Function() job) async {
  String done;
  try {
    if (HubPrefs.readOnly) throw ReadOnlyError();
    done = await job();
  } catch (e) {
    done = e is ReadOnlyError ? '$e' : 'تعذّر التنفيذ';
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
}

// ======================================================================= list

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
  late final Future<List<LiveShop>> _f = widget.preview != null
      ? Future.value(widget.preview)
      : loadLive(widget.hub!, widget.shops);
  String _country = '';

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ToolFrame2('صحة السيرفرات', [
    InkWell(
      key: ValueKey('hubServer'),
      onTap: () => _open(HubServerScreen(hub: widget.hub)),
      child: Panel(child: _head('سيرفر القاعدة', true)),
    ),
    SizedBox(height: 12),
    FutureBuilder<List<LiveShop>>(
      future: _f,
      builder: (context, snap) {
        if (snap.hasError) return Panel(child: muted('تعذّر التحميل'));
        final all = snap.data;
        if (all == null) {
          return Padding(
            padding: EdgeInsets.all(30),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        int n(String c) => all.where((x) => x.shop.country == c).length;
        const codes = ['', 'SY', 'SA'];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: SizedBox(
                width: 290,
                child: SegBar(
                  keyPrefix: 'care',
                  height: 26,
                  selected: _country,
                  options: [
                    ('', 'الكل ${all.length}'),
                    ('SY', 'سوريا ${n('SY')}'),
                    ('SA', 'السعودية ${n('SA')}'),
                  ],
                  onTap: (c) => setState(() => _country = c),
                ),
              ),
            ),
            FingerPager(
              key: const ValueKey('carePager'),
              tall: true,
              gap: 32,
              index: codes.indexOf(_country),
              count: codes.length,
              onChanged: (i) => setState(() => _country = codes[i]),
              builder: (_, i) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final x in all)
                    if (codes[i].isEmpty || x.shop.country == codes[i])
                      Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: InkWell(
                          key: ValueKey('server_${x.shop.id}'),
                          onTap: x.snap.connected
                              ? () => _open(
                                  ShopServerScreen(hub: widget.hub, shop: x),
                                )
                              : null,
                          child: Panel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _head(x.shop.name, x.snap.connected),
                                SizedBox(height: 8),
                                if (x.storage != null)
                                  _size(x.storage!)
                                else
                                  muted(
                                    x.snap.connected
                                        ? 'يلزم تحديث خادم المحل'
                                        : HubPrefs.admin
                                        ? 'صِل المحل من لوحة مطوّر المحل'
                                        : 'غير متصل',
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  ]);
}

// =================================================================== one shop

class ShopServerScreen extends StatefulWidget {
  ShopServerScreen({super.key, this.hub, required this.shop, this.version});
  final SupabaseClient? hub;
  final LiveShop shop;

  /// Server version for previews and tests.
  final int? version;
  @override
  State<ShopServerScreen> createState() => _ShopServerState();
}

class _ShopServerState extends State<ShopServerScreen> {
  late final ShopLink? _link = widget.hub == null
      ? null
      : ShopLink(widget.shop.shop, widget.hub!);
  late final Future<int?> _version = () async {
    if (_link == null) return widget.version;
    await _link.restore();
    return _link.serverVersion();
  }();
  late Map<String, dynamic>? _storage = widget.shop.storage;

  /// «تنظيف تلقائي يومي» (admin_auto_clean, shop v204).
  Map<String, dynamic>? _auto;
  bool _autoOld = false, _autoFailed = false;

  /// What the last «تنظيف» found, said on the page too.
  String? _cleanNote;

  @override
  void initState() {
    super.initState();
    _loadAuto();
  }

  Future<void> _loadAuto() async {
    if (!HubPrefs.admin) return;
    if (_link == null) {
      _auto = {
        'on': true,
        'keep_days': 30,
        'what': ['prices', 'logins', 'jobs'],
        'last_run': DateTime.now()
            .subtract(const Duration(hours: 9))
            .toIso8601String(),
        'last_rows': 412,
      };
      return;
    }
    try {
      await _link.restore();
      final a = await _link.autoClean(_uuid);
      if (mounted) {
        setState(() {
          _auto = a;
          _autoOld = a == null;
          _autoFailed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _autoFailed = true);
    }
  }

  Future<void> _setAuto({bool? on, int? keep, List<String>? what}) async {
    if (_busy || blockedByReadOnly(context)) return;
    final next = {
      ..._auto!,
      'on': on ?? _auto!['on'] == true,
      'keep_days': keep ?? (_auto!['keep_days'] as num?)?.toInt() ?? 30,
      'what': what ?? [for (final w in _auto!['what'] as List? ?? const []) '$w'],
    };
    if ((next['what'] as List).isEmpty) return;
    if (_link == null) {
      setState(() => _auto = next);
      return;
    }
    setState(() => _busy = true);
    await _run(context, () async {
      final r = await _link.setAutoClean(
        _uuid,
        on: next['on'] as bool,
        keepDays: next['keep_days'] as int,
        what: (next['what'] as List).cast<String>(),
      );
      if (mounted) setState(() => _auto = r);
      return next['on'] == true
          ? 'يعمل التنظيف كل يوم'
          : 'أُوقف التنظيف التلقائي';
    });
    if (mounted) setState(() => _busy = false);
  }

  Widget _autoCard() {
    final a = _auto;
    if (_autoOld || _autoFailed || a == null) {
      return Panel(
        child: _line(
          'تنظيف تلقائي يومي',
          _autoFailed
              ? OutlinePill(
                  'إعادة المحاولة',
                  small: true,
                  onPressed: _loadAuto,
                )
              : Flexible(
                  child: muted(_autoOld ? 'يلزم تحديث خادم المحل (v204)' : '…'),
                ),
        ),
      );
    }
    final on = a['on'] == true;
    final what = {for (final w in a['what'] as List? ?? const []) '$w'};
    final keep = '${a['keep_days'] ?? 30}';
    final ran = DateTime.tryParse('${a['last_run'] ?? ''}');
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _line(
            'تنظيف تلقائي يومي',
            MiniSwitch(
              key: const ValueKey('autoClean'),
              label: 'تنظيف تلقائي يومي',
              value: on,
              onChanged: _busy ? null : (v) => _setAuto(on: v),
            ),
          ),
          muted(
            on
                ? 'يمسح سيرفر المحل كل يوم السجلات الأقدم من $keep يوماً، حتى والتطبيق مغلق.'
                : 'متوقف: لا تُمسح السجلات إلا إذا ضغطت «تنظيف».',
          ),
          if (on) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: SegBar(
                  keyPrefix: 'autoKeep',
                  height: 30,
                  enabled: !_busy,
                  selected: keep,
                  options: [
                    for (final d in {'30', '60', '90', keep}) (d, '$d يوماً'),
                  ],
                  onTap: (v) => _setAuto(keep: int.parse(v)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (k, title) in _records)
                  ChoicePill(
                    title,
                    key: ValueKey('auto_$k'),
                    selected: what.contains(k),
                    onTap: _busy
                        ? null
                        : () => _setAuto(
                            what: [
                              for (final (x, _) in _records)
                                if (x == k ? !what.contains(k) : what.contains(x))
                                  x,
                            ],
                          ),
                  ),
              ],
            ),
          ],
          if (ran != null) ...[
            const SizedBox(height: 10),
            muted(
              'آخر تنظيف تلقائي: ${fmtDate(ran.toIso8601String())}'
              '${a['last_rows'] == null ? '' : '، مُسح ${a['last_rows']} سطراً'}',
            ),
          ],
        ],
      ),
    );
  }

  /// The server's own estimate factor (2 unless it says otherwise).
  static String _times(Map<String, dynamic> s) {
    final db = s['db_bytes'], used = s['used_bytes'];
    final x = db is num && used is num && db > 0 ? used / db : 2.0;
    return (x * 10).round() % 10 == 0
        ? '${x.round()}'
        : x.toStringAsFixed(1);
  }

  static const _records = [
    ('prices', 'تاريخ أسعار الذهب والدولار'),
    ('logins', 'سجل الدخول والجلسات'),
    ('jobs', 'سجل المهام التلقائية'),
  ];

  /// Why «تنظيف» found nothing.
  String _nothing(Map<String, dynamic>? s) {
    final old = DateTime.tryParse('${s?['oldest_log_at'] ?? ''}');
    return [
      _keep == '0'
          ? 'لا توجد سجلات لتُمسح.'
          : 'لا توجد سجلات أقدم من $_keep يوماً، لذلك لم يُمسح شيء.',
      if (old != null)
        'أقدم سجل أسعار محفوظ بتاريخ ${fmtDate(old.toIso8601String()).split(' ').first}.',
    ].join(' ');
  }
  final _picked = {'prices', 'logins', 'jobs'};
  String _keep = '30';
  bool _busy = false;

  String get _uuid => '${widget.shop.snap.license?['shop_id']}';

  Future<void> _clean() async {
    final ok = await _confirm(
      context,
      'تنظيف السجلات',
      _keep == '0'
          ? 'تُمسح السجلات المختارة كلها.'
          : 'تُمسح السجلات المختارة الأقدم من $_keep يوماً.',
      'نظّف',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    await _run(context, () async {
      final r = await _link!.cleanRecords(
        _uuid,
        int.parse(_keep),
        _picked.toList(),
      );
      final s = await _link.storage(_uuid);
      final note = r == 0 ? _nothing(s ?? _storage) : null;
      if (mounted) {
        setState(() {
          _storage = s ?? _storage;
          _cleanNote = note;
        });
      }
      return note ?? 'مُسح $r سطراً';
    });
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _copy() async {
    setState(() => _busy = true);
    await _run(context, () async {
      final data = await _link!.export(_uuid);
      final path = await saveTextFile(
        'gold-shop-${widget.shop.shop.id}-${_day()}.json',
        data,
      );
      return 'حُفظت النسخة: $path';
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.shop.snap;
    final s = _storage;
    return ToolFrame2(widget.shop.shop.name, [
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (s != null) ...[
              _size(s),
              SizedBox(height: 6),
              _line('السجلات', muted(_mb(s['logs_bytes']))),
              _line(
                'بيانات البيع والزبائن',
                muted('${_mb(s['data_bytes'])} · لا تُمسّ'),
              ),
            ],
            _line('المخزون والقطع والورشة وسجل التغييرات', muted('لا تُمسّ')),
            if (s != null)
              Padding(
                key: const ValueKey('sizeNote'),
                padding: EdgeInsets.symmetric(vertical: 6),
                child: muted(
                  'المساحة تقدير للسيرفر كله: حجم القاعدة مضروب بـ ${_times(s)} (ملفات النظام والفهارس وملفات العمل). '
                  'ما يمكن تنظيفه هو سطر «السجلات» وحده، وسجل التغييرات الذي بداخله لا يُمسح أبداً.',
                ),
              ),
            _line(
              'جلب الأسعار',
              muted(
                snap.priceHealth.isEmpty
                    ? 'غير معروف'
                    : snap.priceHealth.any((h) => h['alert'] == true)
                    ? 'متوقف'
                    : 'يعمل',
              ),
            ),
            _line(
              'أجهزة متصلة الآن',
              muted(
                '${snap.presence.where((p) => p['online'] == true).length} من ${snap.presence.length}',
              ),
            ),
          ],
        ),
      ),
      // Cleaning and copying a shop is the admin's.
      if (HubPrefs.admin) ...[
      SizedBox(height: 16),
      muted('تنظيف السجلات'),
      SizedBox(height: 8),
      _picks(
        _records,
        _picked,
        () => setState(() {}),
      ),
      SizedBox(height: 14),
      muted('الإبقاء على آخر'),
      SizedBox(height: 8),
      Center(
        child: SizedBox(
          width: 260,
          child: SegBar(
            keyPrefix: 'keep',
            height: 26,
            selected: _keep,
            options: const [
              ('0', 'لا شيء'),
              ('30', '30 يوماً'),
              ('90', '90 يوماً'),
            ],
            onTap: (v) => setState(() => _keep = v),
          ),
        ),
      ),
      FutureBuilder<int?>(
        future: _version,
        builder: (context, v) {
          final ready = (v.data ?? 0) >= careVersion && !_busy;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (v.connectionState == ConnectionState.done &&
                  (v.data ?? 0) < careVersion)
                Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: muted('يلزم تحديث خادم المحل'),
                ),
              if (_cleanNote != null)
                Padding(
                  key: const ValueKey('cleanNote'),
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    _cleanNote!,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, height: 1.5),
                  ),
                ),
              _wide('تنزيل نسخة كاملة', ready ? _copy : null),
              _wide(
                'تنظيف',
                ready && _picked.isNotEmpty ? _clean : null,
                filled: true,
              ),
              SizedBox(height: 16),
              _autoCard(),
            ],
          );
        },
      ),
      ],
    ]);
  }
}

// ================================================================= hub server

class HubServerScreen extends StatefulWidget {
  HubServerScreen({super.key, this.hub});
  final SupabaseClient? hub;
  @override
  State<HubServerScreen> createState() => _HubServerState();
}

class _HubServerState extends State<HubServerScreen> {
  late Future<Map<String, dynamic>?> _status = _load();
  final _picked = {'crashes', 'push', 'jobs'};
  bool _busy = false;

  Future<Map<String, dynamic>?> _load() async {
    if (widget.hub == null) return null;
    try {
      return ((await widget.hub!.rpc('hub_server_status')) as Map).cast();
    } catch (_) {
      return null;
    }
  }

  Future<void> _job(Future<String> Function() job) async {
    setState(() => _busy = true);
    await _run(context, job);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _clean() async {
    if (!await _confirm(
      context,
      'تنظيف سجلات القاعدة',
      'تُمسح السجلات المختارة.',
      'نظّف',
    ))
      return;
    await _job(() async {
      final r = await widget.hub!.rpc(
        'hub_server_clean',
        params: {'p_what': _picked.toList()},
      );
      _status = _load();
      return 'مُسح ${(r as Map)['total']} سطراً';
    });
  }

  Future<void> _copy() => _job(() async {
    final path = await saveTextFile(
      'gold-hub-${_day()}.json',
      await hubCopy(widget.hub!),
    );
    return 'حُفظت النسخة: $path';
  });

  Future<void> _key() async {
    final ok = await _confirm(
      context,
      'مفتاح فتح النسخ',
      'سيُنشأ مفتاح جديد على هذا الجهاز. احفظ الملف في مكان آمن ولا ترسله لأحد: من يملك الملف يستطيع فتح نسخ جميع المحلات.',
      'اعمل المفتاح',
    );
    if (!ok || !mounted) return;
    final key = await newDeveloperKey();
    await saveTextFile('gold-developer-key.json', key.privateFile);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        backgroundColor: HubColors.card,
        title: Text('القسم العام'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('انسخ هذا السطر وأرسله ليُركَّب في تطبيقات المحلات.'),
            SizedBox(height: 10),
            SelectableText(key.publicKey, textDirection: TextDirection.ltr),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: key.publicKey)),
            child: Text('انسخ'),
          ),
          FilledButton(onPressed: () => Navigator.pop(c), child: Text('تمام')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = widget.hub != null && !_busy;
    return ToolFrame2('سيرفر القاعدة', [
      FutureBuilder<Map<String, dynamic>?>(
        future: _status,
        builder: (context, s) => Panel(
          child: s.data != null
              ? _size(s.data!)
              : muted(
                  s.connectionState == ConnectionState.done
                      ? 'يلزم تحديث خادم القاعدة'
                      : '…',
                ),
        ),
      ),
      if (HubPrefs.admin) ...[
      SizedBox(height: 16),
      muted('تنظيف السجلات'),
      SizedBox(height: 8),
      _picks(
        const [
          ('crashes', 'تقارير الأعطال المحلولة'),
          ('push', 'عدّادات الإشعارات'),
          ('jobs', 'سجل المهام التلقائية'),
        ],
        _picked,
        () => setState(() {}),
      ),
      SizedBox(height: 12),
      Panel(
        child: Column(
          children: [
            _line('المحلات والعقود والتراخيص', muted('لا تُمسّ')),
            _line('التنظيف التلقائي', muted('يومياً')),
          ],
        ),
      ),
      _wide('تنزيل نسخة من القاعدة', ready ? _copy : null),
      _wide('مفتاح فتح النسخ', _busy ? null : _key),
      _wide('تنظيف', ready && _picked.isNotEmpty ? _clean : null, filled: true),
      ],
    ]);
  }
}
