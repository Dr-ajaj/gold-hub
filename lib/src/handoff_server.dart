import 'package:supabase_flutter/supabase_flutter.dart';

import 'handoff.dart';

/// «ملف تسليم محل» saved on the hub server (table `shop_handoff`, v007).
/// Developer only (RLS). Nothing touches the shops' own servers.
class SupabaseHandoffStore implements HandoffStore {
  SupabaseHandoffStore(this.hub);
  final SupabaseClient hub;

  @override
  Future<HandoffFile> load(String shopId) async => handoffFromRows(
    shopId,
    List<Map<String, dynamic>>.from(
      await hub.from('shop_handoff').select().eq('shop_id', shopId),
    ),
  );

  @override
  Future<void> save(HandoffFile file) async {
    final rows = handoffToRows(file);
    if (rows.isEmpty) return;
    await hub.from('shop_handoff').upsert(rows, onConflict: 'shop_id,wire');
  }
}
