import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'preview_data.dart';
import 'shop_link.dart';
import 'shop_screen.dart';
import 'theme.dart';
import 'tool_screens.dart';
import 'tool_screens_2.dart';
import 'tool_screens_3.dart';
import 'tool_screens_4.dart';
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

  Widget _tile(HubShop s) => InkWell(
    borderRadius: BorderRadius.circular(28),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ShopScreen(shop: s, hub: widget.hub),
      ),
    ),
    child: Panel(
      padding: EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: HubColors.line,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.storefront_outlined,
              color: HubColors.onSand,
              size: 28,
            ),
          ),
          SizedBox(height: 12),
          Text(
            s.name,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 6),
          PillTag(
            s.country == 'SY'
                ? 'سوريا'
                : s.country == 'SA'
                ? 'السعودية'
                : s.country,
          ),
        ],
      ),
    ),
  );

  Widget _addTile() => InkWell(
    borderRadius: BorderRadius.circular(28),
    onTap: () => _open(
      NewShopScreen(
        hub: widget.hub,
        onDone: () => setState(() => _shops = _load()),
      ),
    ),
    child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: HubColors.outline, width: 1.4),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add, color: HubColors.line, size: 30),
          SizedBox(height: 8),
          Text('محل جديد', style: TextStyle(color: HubColors.label)),
        ],
      ),
    ),
  );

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
          final today = _audit.where((a) {
            final d = DateTime.tryParse('${a['at']}')?.toLocal();
            final n = DateTime.now();
            return d != null &&
                d.year == n.year &&
                d.month == n.month &&
                d.day == n.day;
          }).length;
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 900),
              child: ListView(
                padding: EdgeInsets.all(20),
                children: [
                  UpdateBanner(),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _stat(
                          'المحلات',
                          '${shops.length}',
                          Icons.storefront_outlined,
                        ),
                        SizedBox(width: 10),
                        _stat(
                          'سوريا',
                          '${shops.where((s) => s.country == 'SY').length}',
                          Icons.place_outlined,
                        ),
                        SizedBox(width: 10),
                        _stat(
                          'السعودية',
                          '${shops.where((s) => s.country == 'SA').length}',
                          Icons.place_outlined,
                        ),
                        SizedBox(width: 10),
                        _stat('عمليات اليوم', '$today', Icons.history),
                      ],
                    ),
                  ),
                  SizedBox(height: 24),
                  Text(
                    'المحلات',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: HubColors.text,
                    ),
                  ),
                  SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, c) {
                      final cols = c.maxWidth > 700 ? 4 : 2;
                      return GridView.count(
                        crossAxisCount: cols,
                        shrinkWrap: true,
                        physics: NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.95,
                        children: [for (final s in shops) _tile(s), _addTile()],
                      );
                    },
                  ),
                  SizedBox(height: 24),
                  Text(
                    'الأدوات',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: HubColors.text,
                    ),
                  ),
                  SizedBox(height: 12),
                  ToolsSection(
                    onOpen: (t) {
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
                        'رسائل وثيمات وإقفال' => BroadcastScreen(
                          hub: hub,
                          shops: shops,
                        ),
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
                          preview: prev
                              ? (previewLive(), previewBilling.$2)
                              : null,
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
                        'خريطة المحلات' => ShopsMapScreen(
                          hub: hub,
                          shops: shops,
                        ),
                        'تعدد العملات' => CurrenciesScreen(
                          hub: hub,
                          preview: prev
                              ? (previewRates, previewBilling.$2)
                              : null,
                        ),
                        'موظفي الدعم' => TeamScreen(
                          hub: hub,
                          preview: prev ? previewTeam : null,
                        ),
                        'تجربة ميزة على محل' => PilotScreen(
                          hub: hub,
                          shops: shops,
                        ),
                        'وضع الصيانة' => MaintenanceScreen(
                          hub: hub,
                          shops: shops,
                        ),
                        'تصدير القاعدة' => ExportScreen(hub: hub),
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
                        'دقايق البناء' => GithubMinutesScreen(
                          preview: prev
                              ? ActionsUsage({
                                  'linux': 1150,
                                  'windows': 260,
                                  'macos': 14,
                                }, 0)
                              : null,
                        ),
                        'وضع ليلي' ||
                        'قفل تلقائي' ||
                        'وضع قراءة بس' => HubSettingsScreen(
                          hub: hub,
                          onTheme: () {
                            Navigator.of(context).popUntil((r) => r.isFirst);
                            widget.onTheme?.call();
                          },
                        ),
                        _ => null,
                      };
                      if (screen != null) {
                        Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => screen));
                      } else if (t.label == 'لوحة مطوّر المحل' &&
                          shops.isNotEmpty) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ShopScreen(shop: shops.first, hub: widget.hub),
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
                    },
                  ),
                  SizedBox(height: 24),
                  Text(
                    'آخر العمليات',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: HubColors.text,
                    ),
                  ),
                  SizedBox(height: 12),
                  Panel(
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
                                      Icon(
                                        Icons.circle,
                                        size: 8,
                                        color: HubColors.sage,
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          '${_actionAr(a['action'])} · ${shops.where((s) => s.id == a['shop_id']).map((s) => s.name).firstOrNull ?? ''}',
                                        ),
                                      ),
                                      Text(
                                        fmtDate(a['at']),
                                        style: TextStyle(
                                          color: HubColors.label,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
