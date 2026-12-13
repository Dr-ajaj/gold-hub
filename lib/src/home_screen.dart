import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'preview_data.dart';
import 'push.dart';
import 'push_screen.dart';
import 'shop_link.dart';
import 'shop_screen.dart';
import 'theme.dart';
import 'tool_screens.dart';
import 'tool_screens_2.dart';
import 'tool_screens_3.dart';
import 'tool_screens_4.dart';
import 'tool_screens_5.dart';
import 'hub_prefs.dart';
import 'github_usage.dart';
import 'tools_section.dart';
import 'update/update_banner.dart';
import 'widgets.dart';

/// List of shops registered in the hub.
class HomeScreen extends StatefulWidget {
  HomeScreen({
    super.key,
    required this.hub,
    required this.onSignOut,
    this.onTheme,
    this.preview = const [],
  });
  final SupabaseClient? hub;
  final VoidCallback onSignOut;
  final VoidCallback? onTheme;
  final List<HubShop> preview;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<HubShop>> _shops = _load();
  List<Map<String, dynamic>> _audit = const [];

  Future<List<HubShop>> _load() async {
    final hub = widget.hub;
    if (hub == null) {
      _audit = previewAudit;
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
    return shops;
  }

  void _open(Widget w) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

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

  Widget _stat(String label, String value, IconData icon) => Expanded(
    child: Panel(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      child: Column(
        children: [
          Icon(icon, color: HubColors.line, size: 22),
          SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(color: HubColors.label, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );

  /// 0 = home, 1 = shops, 2.. = tool group (2 + index). Wide screens only.
  int _section = 0;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openTool(HubTool t, List<HubShop> shops) {
    final hub = widget.hub;
    final prev = hub == null;
    final screen = switch (t.label) {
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
      'محل جديد بكبسة' => NewShopScreen(
        hub: hub,
        onDone: () => setState(() => _shops = _load()),
      ),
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
      'دقايق البناء' => GithubMinutesScreen(
        preview: prev
            ? ActionsUsage({'linux': 1150, 'windows': 260, 'macos': 14}, 0)
            : null,
      ),
      'وضع ليلي' || 'قفل تلقائي' || 'وضع قراءة بس' => HubSettingsScreen(
        hub: hub,
        onTheme: () {
          Navigator.of(context).popUntil((r) => r.isFirst);
          widget.onTheme?.call();
        },
      ),
      _ => null,
    };
    if (screen != null) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    } else if (t.label == 'لوحة مطوّر المحل' && shops.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ShopScreen(shop: shops.first, hub: widget.hub),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: HubColors.line,
          content: Text(t.waiting ?? '${t.label}: جاهز'),
        ),
      );
    }
  }

  void _openShop(HubShop s) => _open(
    ShopScreen(
      shop: s,
      hub: widget.hub,
      onDeleted: () => setState(() => _shops = _load()),
    ),
  );

  void _openGroup(int i, List<HubShop> shops) => _open(
    Scaffold(
      appBar: AppBar(
        title: Text(
          hubToolGroups[i].$1,
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: EdgeInsets.all(16),
            children: [
              ToolList(hubToolGroups[i].$2, onOpen: (t) => _openTool(t, shops)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _title(String t, {Widget? trailing}) => Padding(
    padding: EdgeInsets.only(bottom: 10, top: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            t,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: HubColors.text,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  Widget _searchField() => Padding(
    padding: EdgeInsets.only(bottom: 14),
    child: TextField(
      key: ValueKey('homeSearch'),
      controller: _search,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'دوّر على أداة أو محل…',
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: HubColors.outline, width: 1.4),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: HubColors.line, width: 1.6),
        ),
        prefixIcon: Icon(Icons.search, color: HubColors.line),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                icon: Icon(Icons.close, color: HubColors.label),
                onPressed: () => setState(_search.clear),
              ),
      ),
    ),
  );

  Widget _results(List<HubShop> shops) {
    final q = _search.text.trim();
    final tools = searchTools(q);
    final found = [
      for (final s in shops)
        if (s.name.contains(q)) s,
    ];
    if (tools.isEmpty && found.isEmpty) {
      return Panel(
        child: Text(
          'ما لقيت شي باسم «$q»',
          textAlign: TextAlign.center,
          style: TextStyle(color: HubColors.label),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (found.isNotEmpty) ...[
          _title('المحلات'),
          _shopList(found, add: false),
          SizedBox(height: 12),
        ],
        if (tools.isNotEmpty) ...[
          _title('الأدوات'),
          ToolList(tools, onOpen: (t) => _openTool(t, shops)),
        ],
      ],
    );
  }

  Widget _stats(List<HubShop> shops) {
    final today = _audit.where((a) {
      final d = DateTime.tryParse('${a['at']}')?.toLocal();
      final n = DateTime.now();
      return d != null &&
          d.year == n.year &&
          d.month == n.month &&
          d.day == n.day;
    }).length;
    return Padding(
      padding: EdgeInsets.only(bottom: 14),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _stat('المحلات', '${shops.length}', Icons.storefront_outlined),
            SizedBox(width: 8),
            _stat(
              'سوريا',
              '${shops.where((s) => s.country == 'SY').length}',
              Icons.place_outlined,
            ),
            SizedBox(width: 8),
            _stat(
              'السعودية',
              '${shops.where((s) => s.country == 'SA').length}',
              Icons.place_outlined,
            ),
            SizedBox(width: 8),
            _stat('عمليات اليوم', '$today', Icons.history),
          ],
        ),
      ),
    );
  }

  /// Shops as rows; [add] appends «محل جديد».
  Widget _shopList(List<HubShop> shops, {bool add = true}) => Panel(
    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    child: Column(
      children: [
        for (final s in shops)
          InkWell(
            onTap: () => _openShop(s),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  IconCapsule(Icons.storefront_outlined),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      s.name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  PillTag(
                    s.country == 'SY'
                        ? 'سوريا'
                        : s.country == 'SA'
                        ? 'السعودية'
                        : s.country,
                  ),
                  SizedBox(width: 6),
                  Icon(Icons.chevron_right, color: HubColors.outline),
                ],
              ),
            ),
          ),
        if (add)
          InkWell(
            onTap: () => _open(
              NewShopScreen(
                hub: widget.hub,
                onDone: () => setState(() => _shops = _load()),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  IconCapsule(Icons.add, filled: false),
                  SizedBox(width: 12),
                  Text(
                    'محل جديد',
                    style: TextStyle(color: HubColors.label, fontSize: 15),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Widget _recent(List<HubShop> shops) => Panel(
    padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
    child: _audit.isEmpty
        ? Padding(
            padding: EdgeInsets.all(10),
            child: Text(
              'لسا ما في عمليات',
              style: TextStyle(color: HubColors.label),
            ),
          )
        : Column(
            children: [
              for (final a in _audit)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(Icons.circle, size: 8, color: HubColors.sage),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${_actionAr(a['action'])} · ${shops.where((s) => s.id == a['shop_id']).map((s) => s.name).firstOrNull ?? ''}',
                        ),
                      ),
                      Text(
                        fmtDate(a['at']),
                        style: TextStyle(color: HubColors.label, fontSize: 12),
                      ),
                    ],
                  ),
                ),
            ],
          ),
  );

  /// Home: search, numbers, (phone) the 5 category pills, shops, recent.
  Widget _home(List<HubShop> shops, {required bool wide}) {
    final searching = _search.text.trim().isNotEmpty;
    return ListView(
      padding: EdgeInsets.all(wide ? 24 : 16),
      children: [
        UpdateBanner(),
        _searchField(),
        if (searching)
          _results(shops)
        else ...[
          _stats(shops),
          if (!wide) ...[
            for (var i = 0; i < hubToolGroups.length; i++)
              CategoryPill(i, onTap: () => _openGroup(i, shops)),
            SizedBox(height: 6),
          ],
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [_title('المحلات'), _shopList(shops)],
                  ),
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [_title('آخر العمليات'), _recent(shops)],
                  ),
                ),
              ],
            )
          else ...[
            _title('المحلات'),
            _shopList(shops),
            SizedBox(height: 14),
            _title('آخر العمليات'),
            _recent(shops),
          ],
        ],
      ],
    );
  }

  Widget _sideItem(int i, String label, IconData icon, String count) {
    final on = _section == i;
    return Padding(
      padding: EdgeInsets.only(bottom: 4),
      child: Material(
        color: on ? HubColors.line : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: ValueKey('side_$i'),
          borderRadius: BorderRadius.circular(999),
          onTap: () => setState(() => _section = i),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: on ? HubColors.onSand : HubColors.line,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      color: on ? HubColors.onSand : HubColors.text,
                    ),
                  ),
                ),
                Text(
                  count,
                  style: TextStyle(
                    fontSize: 12,
                    color: on ? HubColors.onSand : HubColors.label,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _wide(List<HubShop> shops) {
    final body = switch (_section) {
      0 => _home(shops, wide: true),
      1 => ListView(
        padding: EdgeInsets.all(24),
        children: [_title('المحلات'), _shopList(shops)],
      ),
      final g => ListView(
        padding: EdgeInsets.all(24),
        children: [
          _title(hubToolGroups[g - 2].$1),
          ToolList(hubToolGroups[g - 2].$2, onOpen: (t) => _openTool(t, shops)),
        ],
      ),
    };
    return Row(
      children: [
        Container(
          width: 260,
          color: HubColors.card,
          child: ListView(
            padding: EdgeInsets.all(14),
            children: [
              _sideItem(0, 'الرئيسية', Icons.home_outlined, ''),
              _sideItem(
                1,
                'المحلات',
                Icons.storefront_outlined,
                '${shops.length}',
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(14, 12, 14, 6),
                child: Text(
                  'الأدوات',
                  style: TextStyle(fontSize: 12.5, color: HubColors.label),
                ),
              ),
              for (var i = 0; i < hubToolGroups.length; i++)
                _sideItem(
                  i + 2,
                  hubToolGroups[i].$1,
                  hubGroupIcons[i],
                  '${hubToolGroups[i].$2.length}',
                ),
            ],
          ),
        ),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 1000),
              child: body,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'قاعدة البيانات',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'الإعدادات',
            icon: Icon(Icons.settings_outlined),
            onPressed: () => _open(
              HubSettingsScreen(
                hub: widget.hub,
                onTheme: () {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  widget.onTheme?.call();
                },
              ),
            ),
          ),
          IconButton(
            tooltip: 'خروج',
            icon: Icon(Icons.logout),
            onPressed: widget.onSignOut,
          ),
        ],
      ),
      body: FutureBuilder<List<HubShop>>(
        future: _shops,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: OutlinePill(
                'ما زبط التحميل، جرّب كمان مرة',
                onPressed: () => setState(() => _shops = _load()),
              ),
            );
          }
          if (!snap.hasData) return Center(child: CircularProgressIndicator());
          final shops = snap.data!;
          return LayoutBuilder(
            builder: (context, c) => c.maxWidth >= 900
                ? _wide(shops)
                : Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 640),
                      child: _home(shops, wide: false),
                    ),
                  ),
          );
        },
      ),
    );
  }
}
