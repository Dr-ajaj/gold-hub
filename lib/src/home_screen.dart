import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'preview_data.dart';
import 'shop_link.dart';
import 'shop_screen.dart';
import 'theme.dart';
import 'tool_screens.dart';
import 'tool_screens_2.dart';
import 'tools_section.dart';
import 'update/update_banner.dart';
import 'widgets.dart';

/// List of shops registered in the hub.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.hub,
    required this.onSignOut,
    this.preview = const [],
  });
  final SupabaseClient? hub;
  final VoidCallback onSignOut;
  final List<HubShop> preview;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<HubShop>> _shops = _load();
  List<Map<String, dynamic>> _audit = [];

  Future<List<HubShop>> _load() async {
    final hub = widget.hub;
    if (hub == null) {
      _audit = previewAudit;
      return widget.preview;
    }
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
    return [for (final r in rows) HubShop.fromRow(r)];
  }

  String _actionAr(Object? a) => switch (a) {
    'connect' => 'اتصال بالسيرفر',
    'set_license' => 'تعديل الترخيص',
    'set_pause' => 'إيقاف/تشغيل',
    'set_owner_message' => 'رسالة للمالك',
    'set_lock_grace' => 'مهلة',
    'set_theme' => 'ثيم',
    'set_block' => 'حظر موظف',
    _ => '$a',
  };

  Widget _stat(String label, String value, IconData icon) => Expanded(
    child: Panel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      child: Column(
        children: [
          Icon(icon, color: HubColors.line, size: 22),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: HubColors.label, fontSize: 13),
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
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: HubColors.line,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.storefront_outlined,
              color: HubColors.onSand,
              size: 28,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            s.name,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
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

  Widget _addTile() => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: HubColors.outline, width: 1.4),
    ),
    child: const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.add, color: HubColors.line, size: 30),
        SizedBox(height: 8),
        Text('محل جديد', style: TextStyle(color: HubColors.label)),
        Text(
          '(قريباً)',
          style: TextStyle(color: HubColors.label, fontSize: 12),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'قاعدة البيانات',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'خروج',
            icon: const Icon(Icons.logout),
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
          if (!snap.hasData)
            return const Center(child: CircularProgressIndicator());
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
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const UpdateBanner(),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _stat(
                          'المحلات',
                          '${shops.length}',
                          Icons.storefront_outlined,
                        ),
                        const SizedBox(width: 10),
                        _stat(
                          'سوريا',
                          '${shops.where((s) => s.country == 'SY').length}',
                          Icons.place_outlined,
                        ),
                        const SizedBox(width: 10),
                        _stat(
                          'السعودية',
                          '${shops.where((s) => s.country == 'SA').length}',
                          Icons.place_outlined,
                        ),
                        const SizedBox(width: 10),
                        _stat('عمليات اليوم', '$today', Icons.history),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'المحلات',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: HubColors.text,
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, c) {
                      final cols = c.maxWidth > 700 ? 4 : 2;
                      return GridView.count(
                        crossAxisCount: cols,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.95,
                        children: [for (final s in shops) _tile(s), _addTile()],
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'الأدوات',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: HubColors.text,
                    ),
                  ),
                  const SizedBox(height: 12),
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
                            content: Text(
                              t.ready
                                  ? '${t.label}: جاهز'
                                  : '${t.label}: قريباً',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'آخر العمليات',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: HubColors.text,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Panel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    child: _audit.isEmpty
                        ? const Padding(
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
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.circle,
                                        size: 8,
                                        color: HubColors.sage,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          '${_actionAr(a['action'])} · ${shops.where((s) => s.id == a['shop_id']).map((s) => s.name).firstOrNull ?? ''}',
                                        ),
                                      ),
                                      Text(
                                        fmtDate(a['at']),
                                        style: const TextStyle(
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
