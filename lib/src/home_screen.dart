import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shop_link.dart';
import 'shop_screen.dart';
import 'theme.dart';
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

  Future<List<HubShop>> _load() async {
    final hub = widget.hub;
    if (hub == null) return widget.preview;
    final rows = await hub.from('shops').select().order('created_at');
    return [for (final r in rows) HubShop.fromRow(r)];
  }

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
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'المحلات (${shops.length})',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: HubColors.text,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (shops.isEmpty)
                    const Panel(
                      child: Text(
                        'لسا ما في محلات مربوطة',
                        style: TextStyle(color: HubColors.label),
                      ),
                    ),
                  for (final s in shops)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(28),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ShopScreen(shop: s, hub: widget.hub),
                          ),
                        ),
                        child: Panel(
                          child: Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: const BoxDecoration(
                                  color: HubColors.line,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.storefront_outlined,
                                  color: HubColors.onSand,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.name,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      s.country == 'SY'
                                          ? 'سوريا'
                                          : s.country == 'SA'
                                          ? 'السعودية'
                                          : s.country,
                                      style: const TextStyle(
                                        color: HubColors.label,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_left,
                                color: HubColors.label,
                              ),
                            ],
                          ),
                        ),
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
