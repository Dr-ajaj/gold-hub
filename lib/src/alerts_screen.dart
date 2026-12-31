import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alert_store.dart';
import 'alerts.dart';
import 'insights.dart';
import 'shell/ui.dart';
import 'shop_link.dart';
import 'swipe_row.dart';
import 'theme.dart';
import 'widgets.dart';

Color alertColor(AlertLevel l) => switch (l) {
  AlertLevel.danger => HubColors.danger,
  AlertLevel.warning => HubColors.line,
  AlertLevel.info => HubColors.sage,
};

String _levelAr(AlertLevel l) => switch (l) {
  AlertLevel.danger => 'خطير',
  AlertLevel.warning => 'انتباه',
  AlertLevel.info => 'للعلم',
};

String _hoursAr(int h) => switch (h) {
  1 => 'ساعة',
  2 => 'ساعتين',
  <= 10 => '$h ساعات',
  _ => '$h ساعة',
};

/// «التنبيهات»: what stands now. A row is pulled aside (or held) for «تذكير»,
/// «مقروء» and «حذف»; the clock opens everything that came up before.
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({
    super.key,
    this.hub,
    this.shops = const [],
    this.preview,
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<ShopSnapshot>? preview;
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  late final _store = AlertStore(widget.hub);
  late Future<List<HubAlert>> _f = _load();
  final _open = ValueNotifier<Key?>(null);

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  Future<List<HubAlert>> _load() async {
    final saved = _store.load();
    final snaps =
        widget.preview ??
        await Future.wait([
          for (final s in widget.shops) snapshotOf(ShopLink(s, widget.hub!)),
        ]);
    final now = DateTime.now();
    var bills = <Map<String, dynamic>>[];
    var contracts = <Map<String, dynamic>>[];
    // Not read = says nothing, so nothing of the kind counts as over.
    var hubRead = true;
    if (widget.hub != null) {
      try {
        bills = List<Map<String, dynamic>>.from(
          await widget.hub!.from('billing').select(),
        );
        contracts = List<Map<String, dynamic>>.from(
          await widget.hub!.from('contracts').select(),
        );
      } catch (_) {
        hubRead = false;
      }
    }
    final names = {for (final s in widget.shops) s.id: s.name};
    final all = [
      ...billingAlerts(bills, names, now),
      ...contractAlerts(contracts, names, now),
      for (final s in snaps) ...alertsFor(s, now),
    ]..sort((a, b) => a.level.index.compareTo(b.level.index));
    final was = await saved;
    final up = {
      for (final s in snaps)
        if (s.connected) s.shopName,
    };
    final next = seenAlerts(
      was,
      all,
      now,
      connected: (shop) => hubRead && up.contains(shop),
    );
    // Written only when something changed; never holds the page.
    if ('${AlertStore.encode(next)}' != '${AlertStore.encode(was)}') {
      _store.save(next).then((_) {
        if (mounted) setState(() {});
      });
    }
    return all;
  }

  Future<void> _mark(
    String id,
    AlertMark state, {
    DateTime? until,
    String? done,
  }) async {
    final was = AlertStore.items[id];
    if (was == null) return;
    final saving = _store.save({
      ...AlertStore.items,
      id: was.marked(state, DateTime.now(), until: until),
    });
    setState(() {});
    await saving;
    if (!mounted) return;
    setState(() {});
    if (done != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _store.synced ? done : '$done (على هذا الجهاز فقط الآن)',
            ),
            action: SnackBarAction(
              label: 'تراجع',
              onPressed: () => _mark(id, was.state, until: was.until),
            ),
          ),
        );
    }
  }

  Future<void> _later(HubAlert a) async {
    final pick = await pickSheet(
      context,
      title: 'ذكّرني لاحقاً',
      sub: '${a.title} · ${a.shopName}',
      options: [
        for (final h in const [1, 3, 8])
          (
            '$h',
            'بعد ${_hoursAr(h)}',
            hm(DateTime.now().add(Duration(hours: h))),
          ),
      ],
    );
    if (pick == null || !mounted) return;
    final h = int.parse(pick);
    await _mark(
      a.id,
      AlertMark.later,
      until: DateTime.now().add(Duration(hours: h)),
      done: 'يعود التنبيه بعد ${_hoursAr(h)}',
    );
  }

  void _read(HubAlert a, bool read) => _mark(
    a.id,
    read ? AlertMark.read : AlertMark.open,
    done: read ? 'عُلّم كمقروء' : 'عُلّم كغير مقروء',
  );

  void _delete(HubAlert a) =>
      _mark(a.id, AlertMark.deleted, done: 'حُذف التنبيه، ويبقى في السجل');

  Future<void> _menu(HubAlert a, bool read) async {
    final pick = await pickSheet(
      context,
      title: a.title,
      sub: '${a.shopName} · ${a.detail}',
      options: [
        ('later', 'ذكّرني لاحقاً', 'ساعة أو 3 أو 8'),
        ('read', read ? 'علّمه كغير مقروء' : 'علّمه كمقروء', ''),
        ('delete', 'حذف', 'يبقى في السجل'),
      ],
    );
    if (!mounted) return;
    switch (pick) {
      case 'later':
        await _later(a);
      case 'read':
        _read(a, !read);
      case 'delete':
        _delete(a);
    }
  }

  void _history() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AlertHistoryScreen(
        onRestore: (id) => _mark(id, AlertMark.open),
        onForget: () async {
          final kept = {
            for (final x in AlertStore.items.values)
              if (!x.over) x.id: x,
          };
          await _store.replace(kept);
          if (mounted) setState(() {});
        },
      ),
    ),
  );

  Widget _row(HubAlert a) {
    final item = AlertStore.items[a.id];
    final read = item?.state == AlertMark.read;
    final back = item?.state == AlertMark.later;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SwipeRow(
        key: ValueKey('alert_${a.id}'),
        group: _open,
        onLongPress: () => _menu(a, read),
        actions: [
          SwipeAction(
            'later',
            'تذكير',
            Icons.schedule,
            HubColors.sand,
            () => _later(a),
          ),
          SwipeAction(
            'read',
            read ? 'غير مقروء' : 'مقروء',
            read ? Icons.mark_email_unread_outlined : Icons.done_all,
            HubColors.sage,
            () => _read(a, !read),
          ),
          SwipeAction(
            'delete',
            'حذف',
            Icons.delete_outline,
            HubColors.danger,
            () => _delete(a),
          ),
        ],
        child: Panel(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 44,
                decoration: BoxDecoration(
                  color: alertColor(a.level).withValues(alpha: read ? .35 : 1),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.title,
                      style: TextStyle(
                        fontWeight: read ? FontWeight.w400 : FontWeight.w700,
                        color: read ? HubColors.label : null,
                      ),
                    ),
                    Text(
                      '${a.shopName} · ${a.detail}',
                      style: TextStyle(color: HubColors.label, fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (back) ...[
                PillTag('تذكير', color: HubColors.sand),
                const SizedBox(width: 6),
              ],
              PillTag(
                read ? 'مقروء' : _levelAr(a.level),
                color: read ? null : alertColor(a.level),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clock = Material(
      color: Colors.transparent,
      shape: CircleBorder(side: BorderSide(color: HubColors.edge)),
      child: InkWell(
        key: const ValueKey('alertHistory'),
        customBorder: const CircleBorder(),
        onTap: _history,
        child: Tooltip(
          message: 'سجل التنبيهات',
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(Icons.history, size: 19, color: HubColors.text),
          ),
        ),
      ),
    );
    return Scaffold(
      appBar: EmbeddedTool.of(context)
          ? null
          : AppBar(
              title: const Text(
                'التنبيهات',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 14),
                  child: Center(child: clock),
                ),
              ],
            ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: RefreshIndicator(
            onRefresh: () async {
              final f = _load();
              setState(() => _f = f);
              await f.then((_) {}, onError: (_) {});
            },
            child: FutureBuilder<List<HubAlert>>(
              future: _f,
              builder: (context, snap) {
                final now = DateTime.now();
                final shown = [
                  for (final a in snap.data ?? const <HubAlert>[])
                    if (alertShown(AlertStore.items[a.id], now)) a,
                ];
                final hidden = (snap.data?.length ?? 0) - shown.length;
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (EmbeddedTool.of(context))
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: clock,
                        ),
                      ),
                    if (snap.hasError)
                      Panel(
                        child: Text(
                          'تعذّر التحميل، اسحب إلى الأسفل لإعادة المحاولة',
                          style: TextStyle(color: HubColors.label),
                        ),
                      )
                    else if (!snap.hasData)
                      const Center(child: CircularProgressIndicator())
                    else ...[
                      if (shown.isEmpty)
                        Panel(
                          child: Text(
                            hidden == 0
                                ? 'كل شيء سليم، لا توجد تنبيهات ✓'
                                : 'لا توجد تنبيهات أخرى الآن',
                            style: TextStyle(color: HubColors.label),
                          ),
                        )
                      else
                        for (final a in shown) _row(a),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (shown.isNotEmpty) 'اسحب التنبيه جانباً، أو اضغط عليه مطولاً، للتذكير أو القراءة أو الحذف.',
                          if (hidden > 0)
                            'المحذوف والمؤجّل ($hidden) في السجل.',
                          if (!_store.synced) 'تعذّرت المزامنة: التغييرات محفوظة على هذا الجهاز فقط الآن.',
                        ].join(' '),
                        textAlign: TextAlign.center,
                        style: mutedStyle.copyWith(height: 1.5),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// «سجل التنبيهات»: every alert that came up, newest first.
class AlertHistoryScreen extends StatefulWidget {
  const AlertHistoryScreen({
    super.key,
    required this.onRestore,
    required this.onForget,
  });
  final Future<void> Function(String id) onRestore;

  /// Clears what is already over.
  final Future<void> Function() onForget;
  @override
  State<AlertHistoryScreen> createState() => _AlertHistoryScreenState();
}

class _AlertHistoryScreenState extends State<AlertHistoryScreen> {
  bool _all = false;

  (String, Color?) _state(AlertItem x, DateTime now) => switch (x.state) {
    AlertMark.deleted => ('محذوف', HubColors.danger),
    _ when x.over => ('انتهى', HubColors.sage),
    AlertMark.read => ('مقروء', null),
    AlertMark.later when x.until?.isAfter(now) ?? false => (
      'مؤجّل حتى ${hm(x.until!)}',
      HubColors.sand,
    ),
    _ => ('قائم', HubColors.warn),
  };

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final list = AlertStore.items.values.toList()
      ..sort((a, b) => b.first.compareTo(a.first));
    final shown = _all ? list : list.take(40).toList();
    final days = <String, List<AlertItem>>{};
    for (final x in shown) {
      days.putIfAbsent(dmy(x.first.toIso8601String()), () => []).add(x);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'سجل التنبيهات',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            key: const ValueKey('alertHistoryList'),
            padding: const EdgeInsets.all(20),
            children: [
              if (list.isEmpty)
                const Sec(children: [DRow(title: 'لا يوجد شيء في السجل بعد')]),
              for (final MapEntry(key: day, value: items) in days.entries)
                Sec(
                  title: day,
                  note: '${items.length}',
                  children: [
                    for (final x in items)
                      () {
                        final (label, color) = _state(x, now);
                        final hidden =
                            !x.over &&
                            (x.state == AlertMark.deleted ||
                                x.state == AlertMark.later &&
                                    (x.until?.isAfter(now) ?? false));
                        return DRow(
                          key: ValueKey('past_${x.id}'),
                          dot: alertColor(x.level),
                          title: '${x.title} · ${x.shop}',
                          sub: '${x.detail} · ظهر ${hm(x.first)}',
                          end: [
                            if (hidden)
                              ActText(
                                'إرجاع',
                                key: ValueKey('restore_${x.id}'),
                                onTap: () async {
                                  await widget.onRestore(x.id);
                                  if (mounted) setState(() {});
                                },
                              ),
                            PillTag(label, color: color),
                          ],
                        );
                      }(),
                  ],
                ),
              if (list.length > shown.length)
                OutlinePill(
                  'عرض الكل (${list.length})',
                  onPressed: () => setState(() => _all = true),
                ),
              if (list.any((x) => x.over)) ...[
                const SizedBox(height: 10),
                OutlinePill(
                  'مسح المنتهي من السجل',
                  key: const ValueKey('forgetAlerts'),
                  onPressed: () async {
                    if (!await confirmDialog(
                      context,
                      'مسح المنتهي من السجل؟',
                      'تُمسح التنبيهات التي انتهت أسبابها. القائمة والمحذوفة والمؤجّلة تبقى.',
                    )) {
                      return;
                    }
                    await widget.onForget();
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
