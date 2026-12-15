import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alerts.dart';
import 'github_usage.dart';
import 'hub_prefs.dart';
import 'preview_data.dart';
import 'push.dart';
import 'push_screen.dart';
import 'shell/overview.dart';
import 'shell/sections.dart';
import 'shop_link.dart';
import 'shop_screen.dart';
import 'theme.dart';
import 'tool_screens.dart';
import 'tool_screens_2.dart';
import 'tool_screens_3.dart';
import 'tool_screens_4.dart';
import 'tool_screens_5.dart';
import 'tools_section.dart';
import 'update/update_banner.dart';
import 'widgets.dart';

/// The hub: side bar (or chips on a phone) with the 10 sections of the
/// approved preview (2026-12-15). Home and shops are built here; the other
/// sections show the existing tool screens in place, one pill tab each.
class HomeScreen extends StatefulWidget {
  HomeScreen({
    super.key,
    required this.hub,
    required this.onSignOut,
    this.onTheme,
    this.preview = const [],
    this.initialSection,
  });
  final SupabaseClient? hub;
  final VoidCallback onSignOut;
  final VoidCallback? onTheme;
  final List<HubShop> preview;

  /// Opens on this section (preview builds); otherwise the last one.
  final int? initialSection;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Kept across the rebuild that a theme switch causes.
  static int _lastSection = secHome;
  static final _lastTabs = <int, int>{};

  late Future<List<HubShop>> _shops = _load();
  List<Map<String, dynamic>> _audit = const [];
  HubOverview? _overview;

  late int _section = widget.initialSection ?? _lastSection;
  final _search = TextEditingController();
  final _shopSearch = TextEditingController();
  String _filter = 'الكل';

  @override
  void dispose() {
    _search.dispose();
    _shopSearch.dispose();
    super.dispose();
  }

  Future<List<HubShop>> _load() async {
    final hub = widget.hub;
    if (hub == null) {
      _audit = previewAudit;
      _readOverview(widget.preview);
      return widget.preview;
    }
    await HubPrefs.refresh(hub);
    HubPush.refresh(hub); // keeps this device's token fresh, never blocks
    final rows = await hub.from('shops').select().order('created_at');
    try {
      _audit = List<Map<String, dynamic>>.from(
        await hub
            .from('audit_log')
            .select()
            .order('at', ascending: false)
            .limit(8),
      );
    } catch (_) {}
    final shops = [for (final r in rows) HubShop.fromRow(r)];
    autoBackup(hub, shops); // daily, quiet, never blocks the screen
    _readOverview(shops);
    return shops;
  }

  /// Live numbers for the home and the side bar; never blocks the screen.
  void _readOverview(List<HubShop> shops) {
    loadOverview(widget.hub, shops).then(
      (o) {
        if (mounted) setState(() => _overview = o);
      },
      onError: (_) {
        if (mounted) setState(() => _overview = HubOverview(loaded: true));
      },
    );
  }

  void _reload() => setState(() {
    _overview = null;
    _shops = _load();
  });

  void _open(Widget w) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  void _go(int section, [int? tab]) => setState(() {
    _section = section;
    _lastSection = section;
    if (tab != null) _lastTabs[section] = tab;
  });

  Future<void> _setDark(bool v) async {
    if (v == HubPrefs.dark) return;
    await HubPrefs.setDark(v);
    widget.onTheme?.call();
  }

  String _actionAr(Object? a) => switch (a) {
    'connect' => 'اتصال بالسيرفر',
    'set_license' => 'تعديل الترخيص',
    'set_pause' => 'إيقاف/تشغيل',
    'set_owner_message' => 'رسالة للمالك',
    'set_lock_grace' => 'مهلة',
    'set_theme' => 'ثيم',
    'set_block' => 'حظر موظف',
    'add_shop' => 'محل جديد',
    'backup' => 'نسخة احتياطية',
    'set_contract' => 'عقد',
    'set_pilot' => 'محل تجربة',
    'set_maintenance' => 'صيانة',
    'set_read_only' => 'وضع قراءة بس',
    'add_support' => 'موظف دعم',
    'remove_support' => 'شيل موظف دعم',
    'export_hub' => 'تصدير القاعدة',
    _ => '$a',
  };

  // ------------------------------------------------------------ tool screens

  /// The existing screen of a hub tool (preview data when there's no hub).
  Widget? _toolScreen(
    String label,
    List<HubShop> shops, {
    bool inPlace = false,
  }) {
    final hub = widget.hub;
    final prev = hub == null;
    return switch (label) {
      'التنبيهات' => AlertsScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewSnapshots : null,
      ),
      'نسخ التطبيق' => VersionsScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewSnapshots : null,
      ),
      'بحث عام' => SearchScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewSearch : null,
      ),
      'رسائل وثيمات وإقفال' => BroadcastScreen(hub: hub, shops: shops),
      'الدفعات والتذكير' => PaymentsScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewBilling : null,
      ),
      'ملاحظات وتواصل' => NotesScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewNotes : null,
      ),
      'قوالب الرسائل' => TemplatesScreen(
        hub: hub,
        preview: prev ? previewTemplates : null,
      ),
      'السجل والتصدير' => AuditScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewAudit : null,
      ),
      'صحة السيرفرات' => ServerHealthScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewLive() : null,
      ),
      'تقييم صحة المحل' => HealthScoreScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewLive() : null,
      ),
      'مقارنة المحلات' => CompareScreen(
        hub: hub,
        shops: shops,
        preview: prev ? (previewLive(), previewBilling.$2) : null,
      ),
      'إحصائيات الاستعمال' => UsageScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewLive() : null,
      ),
      'تقرير أسبوعي' => WeeklyReportScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewReport() : null,
      ),
      'محل جديد بكبسة' => NewShopScreen(hub: hub, onDone: _reload),
      'نسخ احتياطي' => BackupScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewBackups : null,
      ),
      'سجل تغييرات النسخ' => ChangelogScreen(
        hub: hub,
        preview: prev ? previewChangelog : null,
      ),
      'عقود المحلات' => ContractsScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewContracts() : null,
      ),
      'خريطة المحلات' => ShopsMapScreen(hub: hub, shops: shops),
      'تعدد العملات' => CurrenciesScreen(
        hub: hub,
        preview: prev ? (previewRates, previewBilling.$2) : null,
      ),
      'موظفي الدعم' => TeamScreen(hub: hub, preview: prev ? previewTeam : null),
      'تجربة ميزة على محل' => PilotScreen(hub: hub, shops: shops),
      'وضع الصيانة' => MaintenanceScreen(hub: hub, shops: shops),
      'تصدير القاعدة' => ExportScreen(hub: hub),
      'تقارير الأعطال' => CrashReportsScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewCrashes() : null,
      ),
      'رسائل الدعم' => SupportInboxScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewSupport() : null,
      ),
      'حظر الأجهزة' => DevicesScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewDevices() : null,
      ),
      'إشعارات الموبايل' => PushScreen(hub: hub),
      'أسعار الدهب' => GoldPricesScreen(
        hub: hub,
        preview: prev ? previewPrices() : null,
      ),
      'دقايق البناء' => GithubMinutesScreen(
        preview: prev
            ? ActionsUsage({'linux': 1150, 'windows': 260, 'macos': 14}, 0)
            : null,
      ),
      'وضع ليلي' ||
      'قفل تلقائي' ||
      'وضع قراءة بس' ||
      'تأكيد بالبصمة' ||
      'بصمة و PIN' => HubSettingsScreen(
        hub: hub,
        onTheme: () {
          if (!inPlace) Navigator.of(context).popUntil((r) => r.isFirst);
          widget.onTheme?.call();
        },
      ),
      _ => null,
    };
  }

  /// A tool picked from the search: its tab, else its own page.
  void _openTool(HubTool t, List<HubShop> shops) {
    if (t.label == 'لوحة مطوّر المحل') {
      _search.clear();
      _go(secShops);
      return;
    }
    if (t.label == 'محل جديد بكبسة') {
      _open(NewShopScreen(hub: widget.hub, onDone: _reload));
      return;
    }
    final loc = toolLocation(t.label);
    if (loc != null) {
      _search.clear();
      _go(loc.$1, loc.$2);
      return;
    }
    final screen = _toolScreen(t.label, shops);
    if (screen != null) {
      _open(screen);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.waiting ?? '${t.label}: جاهز')));
    }
  }

  void _openShop(HubShop s) => _open(
    ShopScreen(
      shop: s,
      hub: widget.hub,
      onDeleted: () => setState(() => _shops = _load()),
    ),
  );

  // ------------------------------------------------------------ small parts

  TextStyle get _muted => TextStyle(color: HubColors.label, fontSize: 14);

  Widget _h2(String t, {Widget? trailing, String? count}) => Padding(
    padding: EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            t,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: HubColors.text,
            ),
          ),
        ),
        if (count != null) Text(count, style: _muted),
        ?trailing,
      ],
    ),
  );

  /// Page title (+ things on its end, + sub line), the preview's `.top`.
  Widget _top(
    String title, {
    String sub = '',
    List<Widget> end = const [],
    required bool wide,
  }) => Padding(
    padding: EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: wide ? 32 : 26,
                height: 1.15,
                fontWeight: FontWeight.w700,
                color: HubColors.text,
              ),
            ),
            if (end.isNotEmpty)
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: end,
              ),
          ],
        ),
        if (sub.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(sub, style: _muted),
          ),
      ],
    ),
  );

  /// Pill search field (the preview's `.search`).
  Widget _pillSearch(
    TextEditingController c,
    String hint, {
    Key? key,
    double? width,
  }) => SizedBox(
    width: width,
    height: 44,
    child: TextField(
      key: key,
      controller: c,
      onChanged: (_) => setState(() {}),
      style: TextStyle(fontSize: 15.5, color: HubColors.text),
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: HubColors.card,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: HubColors.edge),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: HubColors.edge),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: HubColors.sand, width: 1.4),
        ),
        prefixIcon: Icon(Icons.search, color: HubColors.label, size: 20),
        suffixIcon: c.text.isEmpty
            ? null
            : IconButton(
                icon: Icon(Icons.close, color: HubColors.label, size: 18),
                onPressed: () => setState(c.clear),
              ),
      ),
    ),
  );

  /// Grid of equal columns; rows take the height of their tallest item.
  Widget _grid(List<Widget> items, int cols, {double gap = 14}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var r = 0; r < items.length; r += cols)
        Padding(
          padding: EdgeInsets.only(top: r == 0 ? 0 : gap),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = r; i < r + cols; i++) ...[
                  if (i > r) SizedBox(width: gap),
                  Expanded(
                    child: i < items.length ? items[i] : SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ),
    ],
  );

  /// Filter chip (the preview's `.chip`: selected one is ink).
  Widget _chip(String label, bool on, VoidCallback onTap) => Material(
    color: on ? HubColors.text : Colors.transparent,
    shape: StadiumBorder(
      side: BorderSide(color: on ? HubColors.text : HubColors.outline),
    ),
    child: InkWell(
      customBorder: StadiumBorder(),
      onTap: onTap,
      child: Container(
        height: 38,
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Center(
          widthFactor: 1,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: on ? HubColors.bg : HubColors.label,
              fontWeight: on ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ),
    ),
  );

  Color _stateColor(ShopState s) => switch (s) {
    ShopState.active => HubColors.sage,
    ShopState.ending => HubColors.warn,
    ShopState.stopped => HubColors.danger,
    ShopState.loading || ShopState.offline => HubColors.outline,
  };

  Widget _stateTag(HubShop s, DateTime now) {
    final snap = _overview?.snap(s);
    final st = _overview == null ? ShopState.loading : shopState(snap, now);
    return PillTag(
      _overview == null ? 'عم يتحمّل' : shopStateLabel(snap, now),
      color: _stateColor(st),
      dot: true,
    );
  }

  String _country(HubShop s) => switch (s.country) {
    'SY' => 'سوريا',
    'SA' => 'السعودية',
    final c => c,
  };

  String _place(HubShop s) =>
      [_country(s), if (s.city.isNotEmpty) s.city].join(' · ');

  // ------------------------------------------------------------ home

  String get _greeting => DateTime.now().hour < 12 ? 'صباح الخير' : 'مسا الخير';

  Widget _kpi(String label, String value, String sub, {Color? color}) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _muted),
        SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 34,
            height: 1.15,
            fontWeight: FontWeight.w700,
            color: color ?? HubColors.text,
          ),
        ),
        if (sub.isNotEmpty)
          Text(sub, style: TextStyle(fontSize: 13, color: HubColors.label)),
      ],
    ),
  );

  List<Widget> _kpis(List<HubShop> shops) {
    final o = _overview;
    final now = DateTime.now();
    if (o == null) {
      return [
        _kpi('محلات فعّالة', '…', 'عم نقرا المحلات'),
        _kpi('متصلين هلق', '…', ''),
        _kpi('تراخيص بتخلص خلال 30 يوم', '…', ''),
        _kpi('أعطال آخر 24 ساعة', '…', ''),
      ];
    }
    final states = [for (final s in shops) shopState(o.snap(s), now)];
    final any = o.connected.isNotEmpty;
    final working = states
        .where((s) => s == ShopState.active || s == ShopState.ending)
        .length;
    final stopped = states.where((s) => s == ShopState.stopped).length;
    final offline = states
        .where((s) => s == ShopState.offline || s == ShopState.loading)
        .length;
    final online = o.connected.fold<int>(0, (a, s) => a + onlineCount(s));
    final devices = o.connected.fold<int>(0, (a, s) => a + s.presence.length);
    final ending = [
      for (final s in shops)
        if (shopState(o.snap(s), now) == ShopState.ending) s.name,
    ];
    final notes = [
      if (stopped > 0) '$stopped موقوف',
      if (offline > 0) '$offline مو متصل',
    ].join(' · ');
    return [
      _kpi(
        'محلات فعّالة',
        any ? '$working من ${shops.length}' : '—',
        !any
            ? 'ما في محل متصل'
            : notes.isEmpty
            ? 'كلهن شغّالين'
            : notes,
        color: any ? HubColors.sage : null,
      ),
      _kpi(
        'متصلين هلق',
        any ? '$online' : '—',
        any ? 'من $devices جهاز' : 'ما في محل متصل',
      ),
      _kpi(
        'تراخيص بتخلص خلال 30 يوم',
        any ? '${ending.length}' : '—',
        !any
            ? 'ما في محل متصل'
            : ending.isEmpty
            ? 'ما في شي قريب'
            : ending.take(2).join('، '),
        color: ending.isNotEmpty ? HubColors.danger : null,
      ),
      _kpi(
        'أعطال آخر 24 ساعة',
        o.crashes24h == null ? '—' : '${o.crashes24h}',
        o.crashes24h == null
            ? 'جدول الأعطال لسا مو جاهز'
            : 'أخطاء مفتوحة بتطبيقات المحلات',
        color: (o.crashes24h ?? 0) > 0 ? HubColors.danger : null,
      ),
    ];
  }

  Color _alertColor(AlertLevel l) => switch (l) {
    AlertLevel.danger => HubColors.danger,
    AlertLevel.warning => HubColors.warn,
    AlertLevel.info => HubColors.sand,
  };

  void _openAlert(HubAlert a, List<HubShop> shops) {
    if (a.title.startsWith('دفعة')) return _go(secPayments, 0);
    if (a.title.startsWith('العقد')) return _go(secPayments, 1);
    final s = shops.where((x) => x.name == a.shopName).firstOrNull;
    if (s != null) return _openShop(s);
    _go(secMessages, 3);
  }

  Widget _li(List<Widget> children, {bool first = false}) => Container(
    padding: EdgeInsets.symmetric(vertical: 12),
    decoration: BoxDecoration(
      border: first ? null : Border(top: BorderSide(color: HubColors.edge)),
    ),
    child: Row(children: children),
  );

  Widget _attention(List<HubShop> shops) {
    final o = _overview;
    final list = o?.alerts ?? const <HubAlert>[];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _h2('بدها انتباهك', count: o == null ? null : '${list.length}'),
          if (o == null)
            Text('عم نقرا المحلات…', style: _muted)
          else if (list.isEmpty)
            Text('كلشي تمام، ما في شي بدو انتباهك', style: _muted)
          else ...[
            for (var i = 0; i < list.length && i < 6; i++)
              _li(first: i == 0, [
                PillTag('', color: _alertColor(list[i].level), dot: true),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${list[i].shopName}: ${list[i].title}',
                        style: TextStyle(fontWeight: FontWeight.w500),
                      ),
                      Text(list[i].detail, style: _muted),
                    ],
                  ),
                ),
                SizedBox(width: 10),
                OutlinePill(
                  'افتح',
                  small: true,
                  onPressed: () => _openAlert(list[i], shops),
                ),
              ]),
            if (list.length > 6)
              Padding(
                padding: EdgeInsets.only(top: 6),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinePill(
                    'كل التنبيهات (${list.length})',
                    small: true,
                    onPressed: () => _go(secMessages, 3),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _recent(List<HubShop> shops) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _h2(
          'آخر العمليات',
          trailing: OutlinePill(
            'السجل كامل',
            small: true,
            onPressed: () => _go(secLog, 0),
          ),
        ),
        if (_audit.isEmpty)
          Text('لسا ما في عمليات', style: _muted)
        else
          for (var i = 0; i < _audit.length; i++)
            _li(first: i == 0, [
              Icon(Icons.circle, size: 8, color: HubColors.sage),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  [
                    _actionAr(_audit[i]['action']),
                    ?shops
                        .where((s) => s.id == _audit[i]['shop_id'])
                        .map((s) => s.name)
                        .firstOrNull,
                  ].join(' · '),
                ),
              ),
              Text(
                fmtDate(_audit[i]['at']),
                style: TextStyle(color: HubColors.label, fontSize: 12.5),
              ),
            ]),
      ],
    ),
  );

  String _seen(ShopSnapshot? s, DateTime now) =>
      onlineCount(s) > 0 ? 'هلق' : agoAr(lastSeen(s), now);

  /// Shops as a table (the preview's home table).
  Widget _shopsTable(List<HubShop> shops, double width) {
    final now = DateTime.now();
    final full = width >= 640;
    final th = TextStyle(color: HubColors.label, fontSize: 13);
    final flex = full ? [3, 2, 1, 1, 2] : [3, 2, 2];
    Widget row(List<Widget> cells, {VoidCallback? onTap, bool head = false}) =>
        InkWell(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: 6,
              vertical: head ? 8 : 12,
            ),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: HubColors.edge)),
            ),
            child: Row(
              children: [
                for (var i = 0; i < cells.length; i++)
                  Expanded(
                    flex: flex[i],
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: cells[i],
                    ),
                  ),
              ],
            ),
          ),
        );

    Widget shopRow(HubShop s) {
      final snap = _overview?.snap(s);
      final on = snap?.connected == true;
      final b = newestBuild(snap);
      return row(onTap: () => _openShop(s), [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.name, style: TextStyle(fontWeight: FontWeight.w700)),
            Text(_place(s), style: _muted),
          ],
        ),
        _stateTag(s, now),
        if (full) Text(on ? '${onlineCount(snap)}' : '—'),
        if (full) Text(b > 0 ? '$b' : '—'),
        Text(
          on ? _seen(snap, now) : '—',
          style: TextStyle(color: HubColors.label),
        ),
      ]);
    }

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _h2(
            'المحلات',
            trailing: OutlinePill(
              'كلهن',
              small: true,
              onPressed: () => _go(secShops),
            ),
          ),
          if (shops.isEmpty)
            Text('لسا ما في محلات', style: _muted)
          else ...[
            row(head: true, [
              Text('المحل', style: th),
              Text('الحالة', style: th),
              if (full) Text('متصلين', style: th),
              if (full) Text('النسخة', style: th),
              Text('آخر ظهور', style: th),
            ]),
            for (final s in shops) shopRow(s),
          ],
        ],
      ),
    );
  }

  Widget _results(List<HubShop> shops) {
    final q = _search.text.trim();
    final tools = searchTools(q);
    final found = [
      for (final s in shops)
        if (s.name.contains(q) || s.city.contains(q) || s.id.contains(q)) s,
    ];
    if (tools.isEmpty && found.isEmpty) {
      return Panel(
        child: Text(
          'ما لقيت شي باسم «$q»',
          textAlign: TextAlign.center,
          style: _muted,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (found.isNotEmpty) ...[
          _h2('المحلات'),
          _shopGrid(found, 1),
          SizedBox(height: 18),
        ],
        if (tools.isNotEmpty) ...[
          _h2('الأدوات'),
          ToolList(tools, onOpen: (t) => _openTool(t, shops)),
        ],
      ],
    );
  }

  Widget _home(List<HubShop> shops, double width, bool wide) {
    final searching = _search.text.trim().isNotEmpty;
    final now = DateTime.now();
    final search = _pillSearch(
      _search,
      'دوّر على محل أو أداة',
      key: ValueKey('homeSearch'),
      width: width >= 700 ? 320 : null,
    );
    return ListView(
      padding: _pagePad(wide),
      children: [
        UpdateBanner(),
        _top(
          _greeting,
          sub: '${dayAr(now)} · ${shopsCountAr(shops.length)}',
          end: [if (width >= 700) search],
          wide: wide,
        ),
        if (width < 700) ...[search, SizedBox(height: 18)],
        if (searching)
          _results(shops)
        else ...[
          _grid(_kpis(shops), width >= 900 ? 4 : 2),
          SizedBox(height: 22),
          if (width >= 760)
            _grid([_attention(shops), _recent(shops)], 2)
          else ...[
            _attention(shops),
            SizedBox(height: 14),
            _recent(shops),
          ],
          SizedBox(height: 22),
          _shopsTable(shops, width),
        ],
      ],
    );
  }

  // ------------------------------------------------------------ shops

  static const _filters = ['الكل', 'فعّال', 'قرّب يخلص', 'موقوف'];

  bool _passes(HubShop s, DateTime now) {
    final st = _overview == null
        ? ShopState.loading
        : shopState(_overview!.snap(s), now);
    final ok = switch (_filter) {
      'فعّال' => st == ShopState.active,
      'قرّب يخلص' => st == ShopState.ending,
      'موقوف' => st == ShopState.stopped,
      'مو متصل' => st == ShopState.offline,
      'محلات التجربة' => s.pilot,
      _ => true,
    };
    final q = _shopSearch.text.trim();
    return ok &&
        (q.isEmpty ||
            s.name.contains(q) ||
            s.city.contains(q) ||
            s.id.contains(q) ||
            _country(s).contains(q));
  }

  Widget _shopCard(HubShop s, DateTime now) {
    final snap = _overview?.snap(s);
    final on = snap?.connected == true;
    final b = newestBuild(snap);
    final n = onlineCount(snap);
    final until = snap?.license?['type'] == 'until'
        ? '${snap!.license!['until']}'.split('T').first
        : null;
    return Material(
      color: HubColors.card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: ValueKey('shop_${s.id}'),
        borderRadius: BorderRadius.circular(20),
        onTap: () => _openShop(s),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.name,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  _stateTag(s, now),
                ],
              ),
              SizedBox(height: 2),
              Text(
                [
                  _place(s),
                  if (s.pilot) 'محل تجربة',
                  if (s.maintenance) 'صيانة',
                ].join(' · '),
                style: _muted,
              ),
              SizedBox(height: 12),
              Row(
                children: [
                  if (n > 0) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: HubColors.sage,
                        shape: BoxShape.circle,
                      ),
                    ),
                    SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      !on
                          ? 'مو متصل بسيرفر المحل'
                          : n > 0
                          ? '$n متصلين'
                          : 'ما حدا متصل',
                      style: _muted.copyWith(
                        color: n > 0 ? HubColors.sage : HubColors.label,
                      ),
                    ),
                  ),
                  if (b > 0) Text('نسخة $b', style: _muted),
                ],
              ),
              if (on) ...[
                SizedBox(height: 6),
                Text(
                  [
                    'آخر ظهور ${_seen(snap, now)}',
                    if (until != null) 'الترخيص لحد $until',
                  ].join(' · '),
                  style: _muted,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _shopGrid(List<HubShop> list, int cols) {
    final now = DateTime.now();
    return _grid([for (final s in list) _shopCard(s, now)], cols);
  }

  Widget _shopsPage(List<HubShop> shops, double width, bool wide) {
    final now = DateTime.now();
    final o = _overview;
    final filters = [
      ..._filters,
      if (o != null &&
          shops.any((s) => shopState(o.snap(s), now) == ShopState.offline))
        'مو متصل',
      if (shops.any((s) => s.pilot)) 'محلات التجربة',
    ];
    if (!filters.contains(_filter)) _filter = 'الكل';
    final list = [
      for (final s in shops)
        if (_passes(s, now)) s,
    ];
    final cols = width >= 820
        ? 3
        : width >= 540
        ? 2
        : 1;
    return ListView(
      padding: _pagePad(wide),
      children: [
        _top(
          'المحلات',
          sub: shopsCountAr(shops.length),
          wide: wide,
          end: [
            _pillSearch(
              _shopSearch,
              'اسم، مدينة، أو رمز المحل',
              width: width >= 700 ? 300 : width,
            ),
            FillPill(
              '+ محل جديد',
              onPressed: () =>
                  _open(NewShopScreen(hub: widget.hub, onDone: _reload)),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in filters)
              _chip(f, _filter == f, () => setState(() => _filter = f)),
          ],
        ),
        SizedBox(height: 22),
        if (list.isEmpty)
          Panel(child: Text('ما في محلات بهالفلتر', style: _muted))
        else
          _shopGrid(list, cols),
      ],
    );
  }

  // ------------------------------------------------------------ sections

  /// «الحدود والأدوات»: there is no hub-wide plans screen; limits and
  /// tools are set per shop from its page.
  Widget _plansInfo(List<HubShop> shops) => ListView(
    padding: EdgeInsets.all(20),
    children: [
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _h2('خطتين الاشتراك'),
            _li(first: true, [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('عادية', style: TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      'أندرويد وويب. الأدوات الجديدة (الكسر، الورشة، التفصيل، التصليح…) '
                      'مقفولة لحد ما تفتحها إنت لهالمحل.',
                      style: _muted.copyWith(height: 1.5),
                    ),
                  ],
                ),
              ),
            ]),
            _li([
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('كاملة', style: TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      'كل الأدوات بتنفتح لحالها، مع نسخة ويندوز ودعم أسرع.',
                      style: _muted.copyWith(height: 1.5),
                    ),
                  ],
                ),
              ),
            ]),
            SizedBox(height: 10),
            Text(
              'الآيفون ويب للخطتين. خطة كل محل بتنختار من صفحتو، تبويب «الأدوات»، '
              'وفيك تجرّب أي ميزة على محل واحد قبل الكل.',
              style: _muted.copyWith(height: 1.6),
            ),
            SizedBox(height: 14),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FillPill(
                'تجربة ميزة على محل',
                small: true,
                onPressed: () => _go(secPlans, 1),
              ),
            ),
          ],
        ),
      ),
      SizedBox(height: 14),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _h2('صفحات المحلات'),
            if (shops.isEmpty) Text('لسا ما في محلات', style: _muted),
            for (var i = 0; i < shops.length; i++)
              _li(first: i == 0, [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shops[i].name,
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(_place(shops[i]), style: _muted),
                    ],
                  ),
                ),
                OutlinePill(
                  'افتح صفحة المحل',
                  small: true,
                  onPressed: () => _openShop(shops[i]),
                ),
              ]),
          ],
        ),
      ),
    ],
  );

  Widget _sectionPage(List<HubShop> shops, bool wide) {
    final sec = hubSections[_section];
    final tabs = sec.tabs;
    final t = (_lastTabs[_section] ?? 0).clamp(0, tabs.length - 1);
    final tool = tabs[t].tool;
    final body = tool == null
        ? _plansInfo(shops)
        : _toolScreen(tool, shops, inPlace: true) ?? SizedBox.shrink();
    final hp = wide ? 32.0 : 16.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hp, 22, hp, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _top(sec.title, sub: sec.sub, wide: wide),
              if (tabs.length > 1)
                PillTabs(
                  labels: [for (final x in tabs) x.label],
                  index: t,
                  onTap: (i) => _go(_section, i),
                ),
            ],
          ),
        ),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: Padding(
              padding: EdgeInsetsDirectional.only(start: wide ? hp - 20 : 0),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 900),
                child: EmbeddedTool(
                  child: KeyedSubtree(
                    key: ValueKey('tab_${_section}_$t'),
                    child: body,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  EdgeInsets _pagePad(bool wide) => wide
      ? EdgeInsets.fromLTRB(32, 22, 32, 60)
      : EdgeInsets.fromLTRB(16, 18, 16, 48);

  // ------------------------------------------------------------ navigation

  int? _badge(int section, List<HubShop> shops) {
    final o = _overview;
    if (o == null) return null;
    final n = switch (section) {
      secShops => o.shopsNeedingAttention(shops, DateTime.now()),
      secReleases => o.crashes24h,
      secPayments => o.billingDue,
      secSupport => o.supportUnread,
      _ => null,
    };
    return (n ?? 0) > 0 ? n : null;
  }

  /// Red count badge (inverted on the selected item).
  Widget _count(int n, bool on) => Container(
    height: 20,
    constraints: BoxConstraints(minWidth: 22),
    padding: EdgeInsets.symmetric(horizontal: 7),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: on ? HubColors.bg : HubColors.danger,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      '$n',
      style: TextStyle(
        fontSize: 12,
        height: 1.1,
        fontWeight: FontWeight.w700,
        color: on ? HubColors.sand : HubColors.bg,
      ),
    ),
  );

  Widget _navItem(int i, List<HubShop> shops) {
    final on = _section == i;
    final n = _badge(i, shops);
    final fg = on ? HubColors.onSand : HubColors.label;
    return Padding(
      padding: EdgeInsets.only(bottom: 4),
      child: Material(
        color: on ? HubColors.sand : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: ValueKey('side_$i'),
          borderRadius: BorderRadius.circular(999),
          hoverColor: HubColors.card2,
          onTap: () => _go(i),
          child: Container(
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(hubSections[i].icon, size: 20, color: fg),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    hubSections[i].title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      color: fg,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
                if (n != null) _count(n, on),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// «ليلي / فاتح» segmented switch (the preview's `.seg`).
  Widget _themeSeg() => Container(
    padding: EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: HubColors.card,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      children: [
        for (final (label, dark) in [('ليلي', true), ('فاتح', false)])
          Expanded(
            child: Material(
              color: HubPrefs.dark == dark
                  ? HubColors.sand
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                key: ValueKey('theme_${dark ? 'dark' : 'light'}'),
                borderRadius: BorderRadius.circular(999),
                onTap: () => _setDark(dark),
                child: Container(
                  height: 38,
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      color: HubPrefs.dark == dark
                          ? HubColors.onSand
                          : HubColors.label,
                      fontWeight: HubPrefs.dark == dark
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  String get _roleLine => [
    HubPrefs.admin ? 'كل الصلاحيات' : 'دعم، قراءة بس',
    if (HubPrefs.admin && HubPrefs.readOnly) 'وضع قراءة بس شغّال',
    if (HubPrefs.autoLock) 'قفل تلقائي بعد ${HubPrefs.lockMinutes} دقايق',
  ].join(' · ');

  void _settings() => _go(secSecurity, 4);

  Widget _sidebar(List<HubShop> shops) => Container(
    width: 250,
    decoration: BoxDecoration(
      color: HubColors.card,
      border: BorderDirectional(end: BorderSide(color: HubColors.edge)),
    ),
    child: ListView(
      padding: EdgeInsets.fromLTRB(14, 20, 14, 20),
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(10, 4, 10, 18),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: HubColors.sand,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'ق',
                  style: TextStyle(
                    color: HubColors.bg,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
              ),
              SizedBox(width: 10),
              Text(
                'قاعدة البيانات',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        for (var i = 0; i < hubSections.length; i++) _navItem(i, shops),
        SizedBox(height: 22),
        Container(
          padding: EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: HubColors.bg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                HubPrefs.admin ? 'المطوّر' : 'الدعم',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(_roleLine, style: _muted),
              SizedBox(height: 14),
              _themeSeg(),
              SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinePill(
                      'الإعدادات',
                      small: true,
                      onPressed: _settings,
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: OutlinePill(
                      'خروج',
                      small: true,
                      onPressed: widget.onSignOut,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _mChip(
    String label,
    bool on,
    VoidCallback onTap, {
    int? n,
    Key? key,
  }) => Padding(
    padding: EdgeInsetsDirectional.only(end: 6),
    child: Material(
      color: on ? HubColors.sand : HubColors.card,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  color: on ? HubColors.onSand : HubColors.label,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
              if (n != null) ...[SizedBox(width: 8), _count(n, on)],
            ],
          ),
        ),
      ),
    ),
  );

  /// Phone: the sections as a scrolling row of chips (the preview's mnav).
  Widget _chipsBar(List<HubShop> shops) => Container(
    decoration: BoxDecoration(
      color: HubColors.bg,
      border: Border(bottom: BorderSide(color: HubColors.edge)),
    ),
    padding: EdgeInsets.symmetric(vertical: 10),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (var i = 0; i < hubSections.length; i++)
            _mChip(
              hubSections[i].title,
              _section == i,
              () => _go(i),
              n: _badge(i, shops),
              key: ValueKey('side_$i'),
            ),
          _mChip(
            HubPrefs.dark ? 'فاتح' : 'ليلي',
            false,
            () => _setDark(!HubPrefs.dark),
          ),
          _mChip('الإعدادات', false, _settings),
          _mChip('خروج', false, widget.onSignOut),
        ],
      ),
    ),
  );

  Widget _content(List<HubShop> shops, bool wide) => LayoutBuilder(
    builder: (context, c) {
      final w = c.maxWidth.clamp(0.0, 1240.0);
      final inner = w - (wide ? 64 : 32);
      final page = switch (_section) {
        secHome => _home(shops, inner, wide),
        secShops => _shopsPage(shops, inner, wide),
        _ => _sectionPage(shops, wide),
      };
      return Align(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(width: w, child: page),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<List<HubShop>>(
          future: _shops,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinePill(
                      'ما زبط التحميل، جرّب كمان مرة',
                      onPressed: _reload,
                    ),
                    SizedBox(height: 10),
                    OutlinePill(
                      'خروج',
                      small: true,
                      onPressed: widget.onSignOut,
                    ),
                  ],
                ),
              );
            }
            if (!snap.hasData) {
              return Center(child: CircularProgressIndicator());
            }
            final shops = snap.data!;
            return LayoutBuilder(
              builder: (context, c) => c.maxWidth >= 860
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _sidebar(shops),
                        Expanded(child: _content(shops, true)),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _chipsBar(shops),
                        Expanded(child: _content(shops, false)),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }
}
