import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shop_devices.dart';
import 'shop_link.dart';
import 'tool_screens_2.dart';
import 'widgets.dart';

export 'support_inbox.dart' show SupportInboxScreen;

// «رسائل الدعم» + «حظر الأجهزة» (2026-12-10). Both need the shop server's
// migration v142 (admin_support_* / admin_devices); older servers show a note.

/// One shop server's rows (or why there are none).
class ServerRows {
  ServerRows(this.shop, this.rows, {this.note});
  final HubShop shop;
  final List<Map<String, dynamic>> rows;
  final String? note;
}

Future<List<ServerRows>> loadAllServers(
  SupabaseClient hub,
  List<HubShop> shops,
  Future<List<Map<String, dynamic>>> Function(ShopLink) read,
) => Future.wait([
  for (final s in shops)
    () async {
      final l = ShopLink(s, hub);
      if (!await l.restore()) {
        return ServerRows(s, const [], note: 'غير متصل بخادم هذا المحل');
      }
      try {
        return ServerRows(s, await read(l));
      } on PostgrestException catch (e) {
        // PGRST202 = the function is missing: server not on v142 yet.
        return ServerRows(
          s,
          const [],
          note: e.code == 'PGRST202'
              ? 'خادم هذا المحل لم يُطبَّق عليه التحديث بعد (v142)'
              : shopError(e),
        );
      } catch (e) {
        return ServerRows(s, const [], note: shopError(e));
      }
    }(),
]);

Widget _loading() => Padding(
  padding: EdgeInsets.all(30),
  child: Center(child: CircularProgressIndicator()),
);

void _toast(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

// ================================================================ support inbox

/// Unread = sent by the shop and not yet read by the developer.
int supportUnread(List<Map<String, dynamic>> rows) => rows
    .where((m) => m['from_developer'] != true && m['read_at'] == null)
    .length;

// ================================================================ devices

/// One shop's devices as loaded from its server.
class ShopDevicesData {
  ShopDevicesData(
    this.shop, {
    this.shopId,
    this.rules,
    this.plain = const [],
    this.note,
  });
  final HubShop shop;
  final String? shopId;
  final DeviceRules? rules;
  final List<Map<String, dynamic>> plain;
  final String? note;
}

class DevicesScreen extends StatefulWidget {
  DevicesScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<ShopDevicesData>? preview;
  @override
  State<DevicesScreen> createState() => _DevicesState();
}

class _DevicesState extends State<DevicesScreen> {
  late Future<List<ShopDevicesData>> _f = _load();
  bool _busy = false;

  Future<List<ShopDevicesData>> _load() async => widget.preview != null
      ? widget.preview!
      : Future.wait([for (final s in widget.shops) _one(s)]);

  Future<ShopDevicesData> _one(HubShop s) async {
    final l = ShopLink(s, widget.hub!);
    try {
      if (!await l.restore()) {
        return ShopDevicesData(s, note: 'غير متصل بخادم هذا المحل');
      }
      final id = (await l.license())?['shop_id'] as String?;
      final j = id == null ? null : await l.shopDevices(id);
      final rawRules = j == null ? null : DeviceRules.fromJson(j);
      // Hide the developer's own devices from this shop's list.
      final me = l.db.auth.currentUser?.email;
      final rules = rawRules == null
          ? null
          : DeviceRules(
              enabled: rawRules.enabled,
              shop: rawRules.shop,
              owner: rawRules.owner,
              staff: rawRules.staff,
              withoutDevice: rawRules.withoutDevice,
              devices: withoutDeviceEmail(rawRules.devices, me),
            );
      final plain = rules?.enabled == true
          ? const <Map<String, dynamic>>[]
          : withoutDeviceEmail(await l.devices(), me);
      return ShopDevicesData(
        s,
        shopId: id,
        rules: rules,
        plain: plain,
        note: rules == null && plain.isEmpty
            ? 'لا توجد أجهزة مسجّلة بعد'
            : null,
      );
    } catch (e) {
      return ShopDevicesData(
        s,
        note: isMissingRpc(e) ? 'خادم هذا المحل يحتاج إلى تحديث' : shopError(e),
      );
    }
  }

  Future<void> _act(
    ShopDevicesData s,
    Future<void> Function(ShopLink l) op,
    String done,
  ) async {
    if (widget.hub == null || _busy) return;
    setState(() => _busy = true);
    try {
      final l = ShopLink(s.shop, widget.hub!);
      if (!await l.restore()) throw StateError('offline');
      await op(l);
      if (mounted) _toast(context, done);
    } catch (e) {
      if (mounted) _toast(context, shopError(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _f = _load();
        });
      }
    }
  }

  Future<void> _rules(ShopDevicesData s, DeviceRules r) async {
    if (blockedByReadOnly(context)) return;
    final was = s.rules!;
    if (r.enabled != was.enabled) {
      final old = was.withoutDevice;
      if (!await confirmDialog(
        context,
        r.enabled ? 'تشغيل الحماية' : 'إيقاف الحماية',
        r.enabled
            ? 'تُقبل الأجهزة المستعملة في آخر 30 يوماً، وينتظر الجديد الموافقة.'
                  '${old > 0 ? '\n\n$old على إصدار قديم سيُقفل لديهم حتى يُحدَّثوا.' : ''}'
            : 'يستطيع أي جهاز فتح ${s.shop.name}.',
      )) {
        return;
      }
    }
    await _act(
      s,
      (l) => l.setDeviceRules(
        s.shopId!,
        enabled: r.enabled,
        shop: r.shop,
        owner: r.owner,
        staff: r.staff,
      ),
      'حُفظ',
    );
  }

  Future<void> _decide(
    ShopDevicesData s,
    Map<String, dynamic> d,
    bool approve,
  ) async {
    if (blockedByReadOnly(context)) return;
    final label = deviceLabel(d);
    if (!approve &&
        !await confirmDialog(context, 'حظر $label', '${d['email'] ?? ''}')) {
      return;
    }
    await _act(
      s,
      (l) => l.decideDevice('${d['id']}', label, approve),
      approve ? 'قُبل الجهاز' : 'حُظر الجهاز',
    );
  }

  Future<void> _toggle(ShopDevicesData s, Map<String, dynamic> d) async {
    if (blockedByReadOnly(context)) return;
    final block = d['blocked'] != true;
    final label = deviceLabel(d);
    var reason = '';
    if (block) {
      final v = await askForm(context, 'حظر $label', ['السبب (اختياري)']);
      if (v == null) return;
      reason = v[0];
    }
    if (!mounted) return;
    if (!await confirmDialog(
      context,
      block ? 'حظر الجهاز' : 'فك الحظر',
      '$label · ${d['email'] ?? ''}',
    )) {
      return;
    }
    await _act(
      s,
      (l) => l.setDeviceBlock('${d['device_id']}', label, block, reason),
      block ? 'حُظر الجهاز' : 'انفك الحظر',
    );
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('الأجهزة', [
    FutureBuilder<List<ShopDevicesData>>(
      future: _f,
      builder: (context, snap) {
        if (!snap.hasData) return _loading();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final s in snap.data!)
              ShopDevicesCard(
                name: s.shop.name,
                note: s.note,
                rules: s.rules,
                plain: s.plain,
                busy: _busy,
                onRules: (r) => _rules(s, r),
                onDecide: (d, ok) => _decide(s, d, ok),
                onBlock: (d) => _toggle(s, d),
              ),
          ],
        );
      },
    ),
  ]);
}
