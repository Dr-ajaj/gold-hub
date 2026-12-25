import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alerts.dart';
import 'push.dart';
import 'insights.dart';
import 'tool_screens_2.dart';
import 'shop_link.dart';
import 'theme.dart';
import 'widgets.dart';

/// Links to every shop registered in the hub (saved developer sessions).
Future<List<ShopLink>> _links(SupabaseClient hub, List<HubShop> shops) async =>
    [for (final s in shops) ShopLink(s, hub)];

/// Common frame of a tool screen: title, pull-to-refresh, centered column.
class _ToolFrame extends StatelessWidget {
  _ToolFrame({required this.title, required this.children, this.onRefresh});
  final String title;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  @override
  Widget build(BuildContext context) {
    final list = ListView(padding: EdgeInsets.all(20), children: children);
    return Scaffold(
      appBar: EmbeddedTool.of(context)
          ? null
          : AppBar(
              title: Text(title, style: TextStyle(fontWeight: FontWeight.w700)),
            ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 900),
          child: onRefresh == null
              ? list
              : RefreshIndicator(onRefresh: onRefresh!, child: list),
        ),
      ),
    );
  }
}

Widget _empty(String t) => Panel(
  child: Text(t, style: TextStyle(color: HubColors.label)),
);

// ---------------------------------------------------------------- alerts

class AlertsScreen extends StatefulWidget {
  AlertsScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<ShopSnapshot>? preview;
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  late Future<List<HubAlert>> _f = _load();

  Future<List<HubAlert>> _load() async {
    final snaps =
        widget.preview ??
        await Future.wait([
          for (final l in await _links(widget.hub!, widget.shops))
            snapshotOf(l),
        ]);
    final now = DateTime.now();
    var bills = <Map<String, dynamic>>[];
    var contracts = <Map<String, dynamic>>[];
    if (widget.hub != null) {
      try {
        bills = List<Map<String, dynamic>>.from(
          await widget.hub!.from('billing').select(),
        );
      } catch (_) {}
      try {
        contracts = List<Map<String, dynamic>>.from(
          await widget.hub!.from('contracts').select(),
        );
      } catch (_) {}
    }
    return [
      ...billingAlerts(bills, {
        for (final s in widget.shops) s.id: s.name,
      }, now),
      ...contractAlerts(contracts, {
        for (final s in widget.shops) s.id: s.name,
      }, now),
      for (final s in snaps) ...alertsFor(s, now),
    ]..sort((a, b) => a.level.index.compareTo(b.level.index));
  }

  Color _color(AlertLevel l) => switch (l) {
    AlertLevel.danger => HubColors.danger,
    AlertLevel.warning => HubColors.line,
    AlertLevel.info => HubColors.sage,
  };

  String _levelAr(AlertLevel l) => switch (l) {
    AlertLevel.danger => 'خطير',
    AlertLevel.warning => 'انتباه',
    AlertLevel.info => 'للعلم',
  };

  @override
  Widget build(BuildContext context) => FutureBuilder<List<HubAlert>>(
    future: _f,
    builder: (context, snap) => _ToolFrame(
      title: 'التنبيهات',
      onRefresh: () async => setState(() => _f = _load()),
      children: [
        if (snap.hasError)
          _empty('تعذّر التحميل، اسحب إلى الأسفل لإعادة المحاولة')
        else if (!snap.hasData)
          Center(child: CircularProgressIndicator())
        else if (snap.data!.isEmpty)
          _empty('كل شيء سليم، لا توجد تنبيهات ✓')
        else
          for (final a in snap.data!)
            Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Panel(
                padding: EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _color(a.level),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.title,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${a.shopName} · ${a.detail}',
                            style: TextStyle(
                              color: HubColors.label,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PillTag(_levelAr(a.level), color: _color(a.level)),
                  ],
                ),
              ),
            ),
      ],
    ),
  );
}

// ---------------------------------------------------------------- versions

class VersionsScreen extends StatefulWidget {
  VersionsScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<ShopSnapshot>? preview;
  @override
  State<VersionsScreen> createState() => _VersionsScreenState();
}

class _VersionsScreenState extends State<VersionsScreen> {
  late Future<List<ShopSnapshot>> _f = _load();
  Future<List<ShopSnapshot>> _load() async =>
      widget.preview ??
      await Future.wait([
        for (final l in await _links(widget.hub!, widget.shops)) snapshotOf(l),
      ]);

  String _platformAr(Object? p) => switch ('$p') {
    'android' => 'أندرويد',
    'ios' => 'آيفون',
    'windows' => 'ويندوز',
    'web' => 'ويب',
    'macos' => 'ماك',
    _ => '—',
  };

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ShopSnapshot>>(
    future: _f,
    builder: (context, snap) => _ToolFrame(
      title: 'نسخ التطبيق',
      onRefresh: () async => setState(() => _f = _load()),
      children: [
        if (snap.hasError)
          _empty('تعذّر التحميل، اسحب إلى الأسفل لإعادة المحاولة')
        else if (!snap.hasData)
          Center(child: CircularProgressIndicator())
        else
          for (final s in snap.data!) ...[
            Padding(
              padding: EdgeInsets.only(bottom: 10, top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      s.shopName,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  SizedBox(width: 10),
                  if (s.serverVersion case final v?) ...[
                    PillTag(v > 0 ? 'الخادم: $v' : 'الخادم: قبل 168'),
                    SizedBox(width: 8),
                  ],
                  if (s.latestBuild > 0) PillTag('آخر نسخة: ${s.latestBuild}'),
                ],
              ),
            ),
            if (!s.connected)
              _empty('غير متصل بخادم المحل')
            else
              Panel(
                padding: EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                child: Column(
                  children: [
                    for (final p in s.presence.where((p) => p['build'] != null))
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Icon(
                              Icons.circle,
                              size: 9,
                              color: p['online'] == true
                                  ? HubColors.sage
                                  : HubColors.outline,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${p['email']}',
                                textDirection: TextDirection.ltr,
                                textAlign: TextAlign.right,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            SizedBox(width: 10),
                            Text(
                              _platformAr(p['platform']),
                              style: TextStyle(color: HubColors.label),
                            ),
                            SizedBox(width: 10),
                            PillTag(
                              'نسخة ${p['build']}',
                              color:
                                  s.latestBuild > 0 &&
                                      (p['build'] as num) < s.latestBuild
                                  ? HubColors.danger
                                  : HubColors.outline,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            SizedBox(height: 16),
          ],
      ],
    ),
  );
}

// ---------------------------------------------------------------- search

class SearchScreen extends StatefulWidget {
  SearchScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;

  /// Preview rows: (shop name, member row).
  final List<(String, Map<String, dynamic>)>? preview;
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final Future<List<(String, Map<String, dynamic>)>> _all = _load();
  String _q = '';

  Future<List<(String, Map<String, dynamic>)>> _load() async {
    if (widget.preview != null) return widget.preview!;
    final out = <(String, Map<String, dynamic>)>[];
    for (final l in await _links(widget.hub!, widget.shops)) {
      if (!await l.restore()) continue;
      final lic = await l.license();
      final id = lic?['shop_id'];
      if (id == null) continue;
      for (final m in await l.members('$id')) {
        out.add((l.shop.name, m));
      }
    }
    return out;
  }

  String _roleAr(Object? r) => switch ('$r') {
    'owner' => 'مالك',
    'manager' => 'مدير',
    'sales' => 'مبيعات',
    'viewer' => 'مشاهد',
    _ => '$r',
  };

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<(String, Map<String, dynamic>)>>(
        future: _all,
        builder: (context, snap) {
          final q = _q.trim().toLowerCase();
          final hits = [
            for (final r in snap.data ?? <(String, Map<String, dynamic>)>[])
              if (q.isNotEmpty &&
                  ('${r.$2['email']} ${r.$2['name'] ?? ''}')
                      .toLowerCase()
                      .contains(q))
                r,
          ];
          return _ToolFrame(
            title: 'بحث عام',
            children: [
              TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  hintText: 'إيميل أو اسم موظف…',
                  prefixIcon: Icon(Icons.search),
                  filled: true,
                  fillColor: HubColors.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(color: HubColors.outline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(
                      color: HubColors.outline,
                      width: 1.4,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 16),
              if (snap.hasError)
                _empty('تعذّر التحميل')
              else if (!snap.hasData)
                Center(child: CircularProgressIndicator())
              else if (q.isEmpty)
                _empty('اكتب للبحث في جميع المحلات (${snap.data!.length} حساب)')
              else if (hits.isEmpty)
                _empty('لا توجد نتائج')
              else
                Panel(
                  padding: EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                  child: Column(
                    children: [
                      for (final (shop, m) in hits)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${m['email']}',
                                      textDirection: TextDirection.ltr,
                                    ),
                                    Text(
                                      '$shop · ${_roleAr(m['role'])}',
                                      style: TextStyle(
                                        color: HubColors.label,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (m['blocked_by_developer'] == true)
                                PillTag('محظور', color: HubColors.danger)
                              else if (m['active'] == false)
                                PillTag('موقّف'),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}

// ---------------------------------------------------------------- broadcast

/// One tap for every connected shop: owner message, winter theme, pause.
class BroadcastScreen extends StatefulWidget {
  BroadcastScreen({super.key, this.hub, this.shops = const []});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> {
  final _msg = TextEditingController();
  bool _busy = false;
  String? _result;

  /// 0 = all shops, 1 = pilot shops, 2+ = one shop (widget.shops[i - 2]).
  int _scope = 0;

  /// «إشعار للموبايل»: off = the change shows inside the apps only.
  bool _notify = false;
  List<Map<String, dynamic>> _templates = const [];
  List<HubShop> get _targets => [
    for (final s in widget.shops)
      if (_scope == 0 ||
          (_scope == 1 && s.pilot) ||
          (_scope >= 2 && widget.shops[_scope - 2].id == s.id))
        s,
  ];

  /// Who the buttons act on, for labels and confirmations.
  String get _who => _scope >= 2
      ? widget.shops[_scope - 2].name
      : _scope == 1
      ? 'محلات التجربة'
      : 'كل المحلات';
  String get _forAll => _scope >= 2 ? '' : ' للكل';

  @override
  void initState() {
    super.initState();
    final hub = widget.hub;
    if (hub != null) {
      loadTemplates(hub).then((t) {
        if (mounted) setState(() => _templates = t);
      }, onError: (_) {});
    }
  }

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  Future<void> _all(
    String title,
    String body,
    Future<void> Function(ShopLink l, String shopId) act, {
    (String, String)? push,
  }) async {
    if (blockedByReadOnly(context)) return;
    if (widget.hub == null) return;
    if (!await confirmDialog(context, title, body)) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    var ok = 0, skipped = 0, phones = 0;
    final noDevices = <String>[];
    for (final l in await _links(widget.hub!, _targets)) {
      try {
        if (!await l.restore()) {
          skipped++;
          continue;
        }
        final id = (await l.license())?['shop_id'];
        if (id == null) {
          skipped++;
          continue;
        }
        await act(l, '$id');
        ok++;
        if (_notify && push != null) {
          final tokens = await l.pushTokens('$id');
          if (tokens.isEmpty) noDevices.add(l.shop.name);
          if (tokens.isNotEmpty) {
            try {
              final (sent, _) = await HubPush.send(
                widget.hub!,
                tokens: tokens,
                title: push.$1,
                text: push.$2,
                shop: l.shop.id,
              );
              phones += sent;
            } catch (_) {}
          }
        }
      } catch (_) {
        skipped++;
      }
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _result =
            'نُفّذ على $ok محل${skipped > 0 ? '، ولم يُنفَّذ على $skipped (غير متصل)' : ''}'
            '${_notify && push != null ? ' · وصل إشعار لـ $phones جهاز' : ''}'
            '${noDevices.isEmpty ? '' : '\n${noDevices.join('، ')}: لا يوجد أي جهاز مفعّل للإشعارات'}';
      });
    }
  }

  Widget _section(String title, String note, List<Widget> actions) => Padding(
    padding: EdgeInsets.only(bottom: 14),
    child: Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          Text(note, style: TextStyle(color: HubColors.label, fontSize: 13)),
          SizedBox(height: 12),
          ...actions,
        ],
      ),
    ),
  );

  /// Two buttons of one row share the same height (rule: aligned rows).
  Widget _pair(Widget a, Widget b) => Row(
    children: [
      Expanded(child: SizedBox(height: 50, child: a)),
      SizedBox(width: 10),
      Expanded(child: SizedBox(height: 50, child: b)),
    ],
  );

  @override
  Widget build(BuildContext context) => _ToolFrame(
    title: 'رسائل وثيمات وإقفال',
    children: [
      Padding(
        padding: EdgeInsets.only(bottom: 14),
        child: Text(
          'كل ضغطة هنا تُطبَّق على المحلات المختارة والمتصلة (${_targets.length}).',
          style: TextStyle(color: HubColors.label),
        ),
      ),
      Padding(
        padding: EdgeInsets.only(bottom: 14),
        child: PillTabs(
          labels: [
            'كل المحلات',
            'محلات التجربة فقط',
            for (final s in widget.shops) s.name,
          ],
          index: _scope,
          onTap: (i) => setState(() => _scope = i),
        ),
      ),
      Padding(
        padding: EdgeInsets.only(bottom: 14),
        child: PillTabs(
          labels: ['في التطبيق فقط', 'بالتطبيق + إشعار للموبايل'],
          index: _notify ? 1 : 0,
          onTap: (i) => setState(() => _notify = i == 1),
        ),
      ),
      _section('رسالة لأصحاب المحلات', 'تظهر لصاحب كل محل داخل تطبيقه.', [
        if (_templates.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in _templates)
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => setState(() => _msg.text = '${t['body']}'),
                  child: PillTag('${t['title']}'),
                ),
            ],
          ),
          SizedBox(height: 10),
        ],
        TextField(
          controller: _msg,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: 'نص الرسالة…',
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
          ),
        ),
        SizedBox(height: 10),
        _pair(
          FilledButton(
            onPressed: _busy
                ? null
                : () => _all(
                    'ابعت ل$_who؟',
                    'ستصل الرسالة إلى $_who.',
                    (l, id) => l.setOwnerMessage(id, _msg.text),
                    push: ('رسالة جديدة', _msg.text),
                  ),
            child: Text('ابعت$_forAll'),
          ),
          OutlinePill(
            'امسح الرسالة',
            onPressed: _busy
                ? null
                : () => _all(
                    'امسح الرسالة؟',
                    'ستُمسح الرسالة من $_who.',
                    (l, id) => l.setOwnerMessage(id, ''),
                  ),
          ),
        ),
      ]),
      _section('الثيم الشتوي', 'يتغير شكل تطبيق جميع المحلات.', [
        _pair(
          FilledButton(
            onPressed: _busy
                ? null
                : () => _all(
                    'تشغيل الثيم لدى $_who؟',
                    'سيعمل الثيم الشتوي لدى $_who.',
                    (l, id) => l.setTheme(id, 'winter'),
                    push: ('شكل جديد للتطبيق', 'اشتغل الثيم الشتوي ❄️'),
                  ),
            child: Text('شغّل$_forAll'),
          ),
          OutlinePill(
            'إيقاف$_forAll',
            onPressed: _busy
                ? null
                : () => _all(
                    'إيقاف الثيم لدى $_who؟',
                    'سيعود الشكل العادي لدى $_who.',
                    (l, id) => l.setTheme(id, null),
                  ),
          ),
        ),
      ]),
      _section('إقفال طوارئ', 'يوقف جميع المحلات مؤقتاً حتى تعيد تشغيلها.', [
        _pair(
          OutlinePill(
            _scope >= 2 ? 'وقّف المحل' : 'وقّف الكل',
            danger: true,
            onPressed: _busy
                ? null
                : () => _all(
                    'وقّف $_who؟',
                    'لن يستطيع أي محل العمل حتى تعيد تشغيلها.',
                    (l, id) => l.setPaused(id, true),
                    push: ('إيقاف مؤقت', 'التطبيق متوقف مؤقتاً'),
                  ),
          ),
          FilledButton(
            onPressed: _busy
                ? null
                : () => _all(
                    'شغّل $_who؟',
                    'سيعود كل محل للعمل بشكل طبيعي.',
                    (l, id) => l.setPaused(id, false),
                    push: ('رجع التطبيق يشتغل', 'يمكنك متابعة عملك بشكل عادي'),
                  ),
            child: Text(_scope >= 2 ? 'شغّل المحل' : 'شغّل الكل'),
          ),
        ),
      ]),
      if (_busy) Center(child: CircularProgressIndicator()),
      if (_result != null)
        Panel(
          child: Text(_result!, style: TextStyle(fontWeight: FontWeight.w500)),
        ),
    ],
  );
}
