import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shop_devices.dart';
import 'hub_prefs.dart';
import 'shop_link.dart';
import 'shop_lists.dart';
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

/// [links] keeps one link per shop between calls (a screen that reads again
/// and again, so no new client each time); without it each call makes its own.
Future<List<ServerRows>> loadAllServers(
  SupabaseClient hub,
  List<HubShop> shops,
  Future<List<Map<String, dynamic>>> Function(ShopLink) read, {
  Map<String, ShopLink>? links,
}) => Future.wait([
  for (final s in shops)
    () async {
      final l = links == null ? ShopLink(s, hub) : links.putIfAbsent(s.id, () => ShopLink(s, hub));
      if (!await (links == null ? l.restore() : l.ensure())) {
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

/// The «حذف» question of «الأجهزة».
String deviceDeleteQuestion({required String email, bool blocked = false}) => [
  if (email.isNotEmpty) email,
  'احذف هذا الجهاز من القائمة؟ إذا دخل مرة ثانية بيرجع يظهر كجهاز جديد.',
  if (blocked) 'هذا الجهاز محظور، وحذفه يرفع الحظر عنه.',
].join('\n\n');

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
    this.requests = const [],
    this.note,
  });
  final HubShop shop;
  final String? shopId;
  final DeviceRules? rules;
  final List<Map<String, dynamic>> plain;

  /// «اطلب الموافقة من الدعم» still waiting (shop v202).
  final List<Map<String, dynamic>> requests;
  final String? note;
}

class DevicesScreen extends StatefulWidget {
  DevicesScreen({super.key, this.hub, this.shops = const [], this.preview, this.previewRequests});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<ShopDevicesData>? preview;

  /// Sample «طلبات الأجهزة» shown above [preview] (decisions stay on screen).
  final List<({HubShop shop, Map<String, dynamic> x})>? previewRequests;
  @override
  State<DevicesScreen> createState() => _DevicesState();
}

class _DevicesState extends State<DevicesScreen> {
  late Future<List<ShopDevicesData>> _f = _load();
  bool _busy = false;

  late final _sampleRequests = [...?widget.previewRequests];

  Future<List<ShopDevicesData>> _load() async => widget.preview != null
      ? [
          for (final d in widget.preview!)
            ShopDevicesData(d.shop, shopId: d.shopId, rules: d.rules, plain: d.plain, note: d.note, requests: [
              for (final r in _sampleRequests)
                if (r.shop.id == d.shop.id) r.x,
            ]),
          // A sample shop with requests but no devices card of its own.
          for (final s in {for (final r in _sampleRequests) r.shop}.where((s) => !widget.preview!.any((d) => d.shop.id == s.id)))
            ShopDevicesData(s, requests: [for (final r in _sampleRequests) if (r.shop.id == s.id) r.x]),
        ]
      : Future.wait([for (final s in widget.shops) _one(s)]);

  Future<ShopDevicesData> _one(HubShop s) async {
    final l = ShopLink(s, widget.hub!);
    try {
      if (!await l.restore()) {
        return ShopDevicesData(s, note: 'غير متصل بخادم هذا المحل');
      }
      final id = (await l.license())?['shop_id'] as String?;
      final j = id == null ? null : await l.shopDevices(id);
      final rules = j == null ? null : DeviceRules.fromJson(j);
      final plain = rules?.enabled == true ||
              !HubPrefs.canAny(const ['shop.status', 'devices.decide'])
          ? const <Map<String, dynamic>>[]
          : await l.devices();
      List<Map<String, dynamic>>? asks;
      try {
        asks = HubPrefs.can('devices.decide') ? await l.deviceRequests() : null;
      } catch (_) {}
      return ShopDevicesData(
        s,
        shopId: id,
        rules: rules,
        plain: plain,
        requests: asks ?? const [],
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
    if (blockedByReadOnly(context, 'devices.rules')) return;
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
    if (blockedByReadOnly(context, 'devices.decide')) return;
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
    if (blockedByReadOnly(context, 'devices.decide')) return;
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

  /// «حذف» (shop server v202): the entry goes; signing in again brings the
  /// device back as a new one. A blocked device loses its block with it.
  Future<void> _delete(ShopDevicesData s, Map<String, dynamic> d) async {
    if (blockedByReadOnly(context)) return;
    final label = deviceLabel(d);
    final blocked = d['blocked'] == true || '${d['status']}' == 'blocked';
    if (!await confirmDialog(
      context,
      'حذف $label',
      deviceDeleteQuestion(email: '${d['email'] ?? ''}', blocked: blocked),
    )) {
      return;
    }
    // Protection on: the row is an approval (id); off: a device (device_id).
    final approval = s.rules?.enabled == true ? '${d['id']}' : null;
    await _act(
      s,
      (l) => l.deleteDevice(
        label,
        deviceId: approval == null ? '${d['device_id']}' : null,
        approvalId: approval,
      ),
      'حُذف الجهاز من القائمة',
    );
  }

  /// «موافقة» / «رفض» on a request: the protection's own decision.
  Future<void> _decideRequest(ShopDevicesData s, Map<String, dynamic> r, bool approve) async {
    if (blockedByReadOnly(context, 'devices.decide')) return;
    final label = deviceLabel(r);
    if (!approve && !await confirmDialog(context, 'رفض $label', '${r['email'] ?? ''}\n\nيبقى الجهاز محظوراً على هذا المحل.')) return;
    if (!mounted) return;
    if (widget.hub == null) {
      setState(() {
        _sampleRequests.removeWhere((x) => x.x['id'] == r['id']);
        _f = _load();
      });
      return _toast(context, approve ? 'قُبل الجهاز' : 'رُفض الجهاز');
    }
    await _act(s, (l) => l.decideDevice('${r['approval_id']}', label, approve), approve ? 'قُبل الجهاز، ويدخل بعد «تحديث»' : 'رُفض الجهاز');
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
            // What waits on the developer first, one card per shop.
            for (final s in snap.data!)
              if (s.requests.isNotEmpty)
                DeviceRequestsCard(name: s.shop.name, requests: s.requests, busy: _busy, onDecide: (r, ok) => _decideRequest(s, r, ok)),
            () {
              final cards = {
                for (final s in snap.data!)
                  if (!(s.rules == null &&
                      s.plain.isEmpty &&
                      s.note == null &&
                      s.requests.isNotEmpty))
                    s.shop.id: s,
              };
              return ShopGroups(
                cards: true,
                shops: [for (final s in cards.values) s.shop],
                builder: (shop) {
                  final s = cards[shop.id]!;
                  return ShopDevicesCard(
                    name: s.shop.name,
                    note: s.note,
                    rules: s.rules,
                    plain: s.plain,
                    busy: _busy,
                    onRules: (r) => _rules(s, r),
                    onDecide: (d, ok) => _decide(s, d, ok),
                    onBlock: (d) => _toggle(s, d),
                    onDelete: (d) => _delete(s, d),
                  );
                },
              );
            }(),
          ],
        );
      },
    ),
  ]);
}
