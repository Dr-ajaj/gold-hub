import 'package:file_selector/file_selector.dart';
import 'dart:typed_data';
import 'dart:async';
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

  // Voice, pictures and closing are the demo stage (no server yet), so they
  // show on sample data only; live servers keep text replies.
  bool get _demo => widget.preview != null;
  late final _sample = [
    for (final srv in widget.preview ?? const <ServerRows>[])
      ServerRows(srv.shop, [...srv.rows], note: srv.note),
  ];

  /// What stays of a closed conversation: one line.
  final _closed = <({String shop, DateTime at, String title})>[];

  /// The conversation being recorded in, and for how long.
  String? _recording;
  Timer? _tick;
  int _seconds = 0;

  @override
  void dispose() {
    _tick?.cancel();
    for (final c in _replies.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _add(List<Map<String, dynamic>> rows, String uuid, String name, Map<String, dynamic> m) =>
      setState(
        () => rows.add({
          'shop_id': uuid,
          'shop_name': name,
          'from_developer': true,
          'body': '',
          'created_at': DateTime.now().toIso8601String(),
          ...m,
        }),
      );

  void _record(String uuid) {
    _tick?.cancel();
    _tick = Timer.periodic(Duration(seconds: 1), (_) => setState(() => _seconds++));
    setState(() {
      _recording = uuid;
      _seconds = 0;
    });
  }

  void _stopRecording() {
    _tick?.cancel();
    setState(() => _recording = null);
  }

  Future<void> _photo(List<Map<String, dynamic>> rows, String uuid, String name) async {
    final f = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'صور', extensions: ['jpg', 'jpeg', 'png', 'webp']),
      ],
    );
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (mounted) _add(rows, uuid, name, {'media_kind': 'image', 'bytes': bytes});
  }

  Future<void> _close(List<Map<String, dynamic>> rows, String uuid, String name) async {
    final title = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('إغلاق المحادثة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('تُحذف الرسائل والصور والتسجيلات من الطرفين، ولا يمكن استرجاعها.'),
            SizedBox(height: 12),
            TextField(
              key: ValueKey('closeTitle'),
              controller: title,
              decoration: InputDecoration(labelText: 'عنوان المشكلة (اختياري)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('تراجع')),
          FilledButton(
            key: ValueKey('closeConfirm'),
            style: FilledButton.styleFrom(minimumSize: Size(120, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: Text('إغلاق وحذف'),
          ),
        ],
      ),
    );
    final text = title.text.trim();
    if (ok != true || !mounted) return;
    setState(() {
      rows.removeWhere((m) => '${m['shop_id']}' == uuid);
      _closed.insert(0, (shop: name, at: DateTime.now(), title: text));
    });
  }

  Future<List<ServerRows>> _load() => widget.preview != null
      ? Future.value(_sample)
      : _loadAll(widget.hub!, widget.shops, (l) => l.supportInbox());

  /// The reply field of each conversation.
  final _replies = <String, TextEditingController>{};

  TextEditingController _replyOf(String uuid) =>
      _replies.putIfAbsent(uuid, TextEditingController.new);

  Future<void> _reply(HubShop s, String shopUuid, String name, List<Map<String, dynamic>> rows) async {
    final text = _replyOf(shopUuid).text.trim();
    if (text.isEmpty) return;
    if (_demo) {
      _add(rows, shopUuid, name, {'body': text});
      _replyOf(shopUuid).clear();
      return;
    }
    if (blockedByReadOnly(context) || widget.hub == null) return;
    try {
      final l = ShopLink(s, widget.hub!);
      await l.restore();
      await l.supportReply(shopUuid, text);
      if (mounted) {
        _replyOf(shopUuid).clear();
        setState(() => _f = _load());
      }
    } catch (e) {
      if (mounted) _toast(context, shopError(e));
    }
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('رسائل الدعم', [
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
            out.add(_thread(srv.shop, e.key, e.value, srv.rows));
          }
        }
        for (final c in _closed) {
          out.add(
            _note(
              c.shop,
              ['أُغلقت ${fmtDate(c.at.toIso8601String())}', if (c.title.isNotEmpty) c.title].join(' · '),
            ),
          );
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

  Widget _thread(
    HubShop s,
    String uuid,
    List<Map<String, dynamic>> msgs,
    List<Map<String, dynamic>> rows,
  ) {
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
                CircleAvatar(
                  radius: 18,
                  backgroundColor: HubColors.bg,
                  child: Icon(Icons.storefront_outlined, size: 20, color: HubColors.label),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
                if (unread > 0)
                  PillTag('$unread جديدة', color: HubColors.danger),
                if (_demo)
                  IconButton(
                    key: ValueKey('closeThread'),
                    tooltip: 'إغلاق المحادثة',
                    onPressed: () => _close(rows, uuid, name),
                    icon: Icon(Icons.task_alt_rounded),
                  ),
              ],
            ),
            SizedBox(height: 10),
            for (final m in last) _bubble(m),
            SizedBox(height: 8),
            _composer(s, uuid, name, rows),
          ],
        ),
      ),
    );
  }

  Widget _composer(
    HubShop s,
    String uuid,
    String name,
    List<Map<String, dynamic>> rows,
  ) {
    Widget round(String key, IconData icon, VoidCallback onTap) =>
        IconButton.filled(
          key: ValueKey(key),
          style: IconButton.styleFrom(fixedSize: Size(48, 48)),
          onPressed: onTap,
          icon: Icon(icon),
        );
    final pill = BoxDecoration(
      color: HubColors.bg,
      borderRadius: BorderRadius.circular(26),
    );
    if (_demo && _recording == uuid) {
      return Row(
        children: [
          Expanded(
            child: Container(
              height: 48,
              decoration: pill,
              child: Row(
                children: [
                  IconButton(
                    key: ValueKey('recCancel'),
                    onPressed: _stopRecording,
                    icon: Icon(Icons.delete_outline_rounded, color: HubColors.danger),
                  ),
                  Icon(Icons.circle, size: 9, color: HubColors.danger),
                  SizedBox(width: 8),
                  Text(_clock(_seconds)),
                  SizedBox(width: 14),
                  Expanded(child: _wave(HubColors.line)),
                  SizedBox(width: 16),
                ],
              ),
            ),
          ),
          SizedBox(width: 8),
          round('recSend', Icons.send_rounded, () {
            _stopRecording();
            _add(rows, uuid, name, {'media_kind': 'voice', 'seconds': _seconds < 1 ? 1 : _seconds});
          }),
        ],
      );
    }
    final text = _replyOf(uuid);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Container(
            constraints: BoxConstraints(minHeight: 48),
            decoration: pill,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SizedBox(width: 18),
                Expanded(
                  child: TextField(
                    controller: text,
                    minLines: 1,
                    maxLines: 5,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'رسالة…',
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                if (_demo)
                  IconButton(
                    onPressed: () => _photo(rows, uuid, name),
                    icon: Icon(Icons.photo_outlined),
                  )
                else
                  SizedBox(width: 18),
                SizedBox(width: 4),
              ],
            ),
          ),
        ),
        SizedBox(width: 8),
        if (_demo && text.text.trim().isEmpty)
          round('mic', Icons.mic_rounded, () => _record(uuid))
        else
          round('send', Icons.send_rounded, () => _reply(s, uuid, name, rows)),
      ],
    );
  }

  Widget _wave(Color color) => SizedBox(
    height: 22,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final h in const [6.0, 12.0, 9.0, 18.0, 14.0, 8.0, 20.0, 11.0, 16.0, 7.0, 13.0, 19.0, 10.0, 15.0, 8.0, 12.0])
          Container(
            width: 2.5,
            height: h,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
          ),
      ],
    ),
  );

  Widget _bubble(Map<String, dynamic> m) {
    final dev = m['from_developer'] == true;
    final ink = dev ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).colorScheme.onSurface;
    final faint = ink.withValues(alpha: .65);
    const big = Radius.circular(20), tail = Radius.circular(5);
    return Align(
      alignment: dev
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Container(
        constraints: BoxConstraints(maxWidth: 290),
        margin: EdgeInsets.only(bottom: 6),
        padding: EdgeInsets.fromLTRB(14, 10, 14, 7),
        decoration: BoxDecoration(
          color: dev ? Theme.of(context).colorScheme.primary : HubColors.bg,
          borderRadius: BorderRadiusDirectional.only(
            topStart: big,
            topEnd: big,
            bottomStart: dev ? big : tail,
            bottomEnd: dev ? tail : big,
          ),
        ),
        child: IntrinsicWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (m['media_kind'] == 'image')
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(m['bytes'] as Uint8List, height: 180, fit: BoxFit.cover),
                ),
              if (m['media_kind'] == 'voice')
                Row(
                  children: [
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: ink.withValues(alpha: .16),
                      child: Icon(Icons.play_arrow_rounded, color: ink),
                    ),
                    SizedBox(width: 10),
                    SizedBox(width: 120, child: _wave(faint)),
                    SizedBox(width: 10),
                    Text(_clock(m['seconds'] as int), style: TextStyle(color: ink, fontSize: 12)),
                  ],
                ),
              if ('${m['body']}'.isNotEmpty)
                Text('${m['body']}', style: TextStyle(color: ink, height: 1.5)),
              SizedBox(height: 2),
              Text(
                fmtDate(m['created_at']),
                textAlign: TextAlign.end,
                style: TextStyle(color: faint, fontSize: 10.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _clock(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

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
        note: rules == null && plain.isEmpty ? 'لا توجد أجهزة مسجّلة بعد' : null,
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
