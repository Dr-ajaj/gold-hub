import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shop_devices.dart';
import 'shop_link.dart';
import 'theme.dart';
import 'tool_screens_2.dart';
import 'widgets.dart';

// «رسائل الدعم» + «حظر الأجهزة» (2026-12-10). Both need the shop server's
// migration v142 (admin_support_* / admin_devices); older servers show a note.

/// One shop server's rows (or why there are none).
class ServerRows {
  ServerRows(this.shop, this.rows, {this.note});
  final HubShop shop;
  final List<Map<String, dynamic>> rows;
  final String? note;
}

Future<List<ServerRows>> _loadAll(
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

class SupportInboxScreen extends StatefulWidget {
  SupportInboxScreen({
    super.key,
    this.hub,
    this.shops = const [],
    this.preview,
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<ServerRows>? preview;
  @override
  State<SupportInboxScreen> createState() => _SupportInboxState();
}

/// Unread = sent by the shop and not yet read by the developer.
int supportUnread(List<Map<String, dynamic>> rows) => rows
    .where((m) => m['from_developer'] != true && m['read_at'] == null)
    .length;

class _SupportInboxState extends State<SupportInboxScreen> {
  late Future<List<ServerRows>> _f = _load();

  Future<List<ServerRows>> _load() => widget.preview != null
      ? Future.value(widget.preview)
      : _loadAll(widget.hub!, widget.shops, (l) => l.supportInbox());

  Future<void> _reply(HubShop s, String shopUuid, String name) async {
    if (blockedByReadOnly(context)) return;
    final v = await askForm(context, 'رد على $name', ['نص الرد']);
    if (v == null || v[0].isEmpty || widget.hub == null) return;
    try {
      final l = ShopLink(s, widget.hub!);
      await l.restore();
      await l.supportReply(shopUuid, v[0]);
      if (mounted) {
        _toast(context, 'أُرسل الرد');
        setState(() => _f = _load());
      }
    } catch (e) {
      if (mounted) _toast(context, shopError(e));
    }
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('رسائل الدعم', [
    Padding(
      padding: EdgeInsets.only(bottom: 14),
      child: muted(
        'رسائل أصحاب المحلات من زر «راسل الدعم» في الإعدادات. يصلهم ردّك في الصفحة نفسها.',
      ),
    ),
    FutureBuilder<List<ServerRows>>(
      future: _f,
      builder: (context, snap) {
        if (!snap.hasData) return _loading();
        final out = <Widget>[];
        for (final srv in snap.data!) {
          if (srv.note != null) {
            out.add(_note(srv.shop.name, srv.note!));
            continue;
          }
          // One conversation per shop on that server.
          final byShop = <String, List<Map<String, dynamic>>>{};
          for (final m in srv.rows) {
            byShop.putIfAbsent('${m['shop_id']}', () => []).add(m);
          }
          if (byShop.isEmpty) out.add(_note(srv.shop.name, 'لا توجد رسائل'));
          for (final e in byShop.entries) {
            out.add(_thread(srv.shop, e.key, e.value));
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: out,
        );
      },
    ),
  ]);

  Widget _note(String name, String t) => Padding(
    padding: EdgeInsets.only(bottom: 10),
    child: Panel(
      child: Row(
        children: [
          Expanded(
            child: Text(name, style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          muted(t),
        ],
      ),
    ),
  );

  Widget _thread(HubShop s, String uuid, List<Map<String, dynamic>> msgs) {
    final name = '${msgs.first['shop_name'] ?? s.name}';
    final unread = supportUnread(msgs);
    final last = msgs.length > 8 ? msgs.sublist(msgs.length - 8) : msgs;
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
                if (unread > 0)
                  PillTag('$unread جديدة', color: HubColors.danger),
              ],
            ),
            SizedBox(height: 10),
            for (final m in last) _bubble(m),
            SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: Size(130, 46)),
                onPressed: () => _reply(s, uuid, name),
                icon: Icon(Icons.reply),
                label: Text('رد'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(Map<String, dynamic> m) {
    final dev = m['from_developer'] == true;
    return Align(
      alignment: dev
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Container(
        constraints: BoxConstraints(maxWidth: 520),
        margin: EdgeInsets.only(bottom: 8),
        padding: EdgeInsets.fromLTRB(14, 9, 14, 7),
        decoration: BoxDecoration(
          color: dev ? HubColors.bg : HubColors.card,
          border: Border.all(
            color: dev ? HubColors.outline : HubColors.line,
            width: 1.2,
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              dev ? 'أنا' : '${m['email'] ?? 'صاحب المحل'}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: HubColors.label,
              ),
            ),
            Text('${m['body']}'),
            SizedBox(height: 3),
            muted(fmtDate(m['created_at'])),
          ],
        ),
      ),
    );
  }
}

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
      final rules = j == null ? null : DeviceRules.fromJson(j);
      final plain = rules?.enabled == true
          ? const <Map<String, dynamic>>[]
          : await l.devices();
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
