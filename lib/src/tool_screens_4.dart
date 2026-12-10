import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
        return ServerRows(s, const [], note: 'مو متصل بسيرفر هالمحل');
      }
      try {
        return ServerRows(s, await read(l));
      } on PostgrestException catch (e) {
        // PGRST202 = the function is missing: server not on v142 yet.
        return ServerRows(
          s,
          const [],
          note: e.code == 'PGRST202'
              ? 'سيرفر هالمحل لسّا ما عليه التحديث (v142)'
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
        _toast(context, 'انبعت الرد');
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
        'رسائل أصحاب المحلات من زر «راسل الدعم» بالإعدادات. ردّك بيوصلهم بنفس الصفحة.',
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
          if (byShop.isEmpty) out.add(_note(srv.shop.name, 'ما في رسائل'));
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

class DevicesScreen extends StatefulWidget {
  DevicesScreen({super.key, this.hub, this.shops = const [], this.preview});
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<ServerRows>? preview;
  @override
  State<DevicesScreen> createState() => _DevicesState();
}

class _DevicesState extends State<DevicesScreen> {
  late Future<List<ServerRows>> _f = _load();

  Future<List<ServerRows>> _load() => widget.preview != null
      ? Future.value(widget.preview)
      : _loadAll(widget.hub!, widget.shops, (l) => l.devices());

  String _label(Map<String, dynamic> d) {
    final l = '${d['label'] ?? ''}'.trim();
    if (l.isNotEmpty) return l;
    return switch ('${d['platform']}') {
      'android' => 'موبايل أندرويد',
      'ios' => 'آيفون',
      'windows' => 'كمبيوتر ويندوز',
      'macos' => 'ماك',
      'web' => 'متصفح (ويب)',
      _ => 'جهاز',
    };
  }

  Future<void> _toggle(HubShop s, Map<String, dynamic> d) async {
    if (blockedByReadOnly(context)) return;
    final block = d['blocked'] != true;
    final label = _label(d);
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
      block
          ? 'الجهاز «$label» رح ينقفل التطبيق عليه فوراً، حتى لو الحساب نفسه سليم. الحسابات على أجهزة تانية ما بتتأثر.'
          : 'الجهاز «$label» رح يرجع يشتغل عادي.',
    )) {
      return;
    }
    try {
      final l = ShopLink(s, widget.hub!);
      await l.restore();
      await l.setDeviceBlock('${d['device_id']}', label, block, reason);
      if (mounted) {
        _toast(context, block ? 'انحظر الجهاز' : 'انفك الحظر');
        setState(() => _f = _load());
      }
    } catch (e) {
      if (mounted) _toast(context, shopError(e));
    }
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('حظر الأجهزة', [
    Padding(
      padding: EdgeInsets.only(bottom: 14),
      child: muted(
        'كل جهاز فتح التطبيق (من نسخة 1.3.13 وفوق). الجهاز المحظور بيطلعلو شاشة القفل حتى لو غيّر الحساب. حسابك كمطوّر ما بينحظر.',
      ),
    ),
    FutureBuilder<List<ServerRows>>(
      future: _f,
      builder: (context, snap) {
        if (!snap.hasData) return _loading();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final srv in snap.data!) ...[
              Padding(
                padding: EdgeInsets.only(bottom: 8, top: 4),
                child: Text(
                  srv.shop.name,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              if (srv.note != null || srv.rows.isEmpty)
                Panel(child: muted(srv.note ?? 'ما في أجهزة مسجّلة لسّا')),
              for (final d in srv.rows) _device(srv.shop, d),
              SizedBox(height: 10),
            ],
          ],
        );
      },
    ),
  ]);

  Widget _device(HubShop s, Map<String, dynamic> d) {
    final blocked = d['blocked'] == true;
    return Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: Panel(
        child: Row(
          children: [
            Icon(switch ('${d['platform']}') {
              'android' || 'ios' => Icons.smartphone,
              'web' => Icons.public,
              _ => Icons.computer,
            }, color: blocked ? HubColors.danger : HubColors.label),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _label(d),
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  muted(
                    '${d['email'] ?? '—'} · ${d['platform'] ?? ''} · آخر ظهور ${fmtDate(d['last_seen'])}',
                  ),
                  if (blocked && '${d['blocked_reason'] ?? ''}'.isNotEmpty)
                    muted('السبب: ${d['blocked_reason']}'),
                ],
              ),
            ),
            SizedBox(width: 8),
            blocked
                ? OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: Size(110, 44)),
                    onPressed: () => _toggle(s, d),
                    child: Text('فك الحظر'),
                  )
                : FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: Size(110, 44),
                      backgroundColor: HubColors.danger,
                    ),
                    onPressed: () => _toggle(s, d),
                    child: Text('حظر'),
                  ),
          ],
        ),
      ),
    );
  }
}
