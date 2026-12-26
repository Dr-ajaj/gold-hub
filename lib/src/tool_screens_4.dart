import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'dart:typed_data';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shop_devices.dart';
import 'shop_link.dart';
import 'theme.dart';
import 'voice.dart';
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
    this.mic,
    this.pick,
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<ServerRows>? preview;
  final Mic? mic;

  /// Picks a picture instead of the device's file window (tests).
  final Future<Uint8List?> Function()? pick;
  @override
  State<SupportInboxScreen> createState() => _SupportInboxState();
}

/// Unread = sent by the shop and not yet read by the developer.
int supportUnread(List<Map<String, dynamic>> rows) => rows
    .where((m) => m['from_developer'] != true && m['read_at'] == null)
    .length;

class _SupportInboxState extends State<SupportInboxScreen> {
  late Future<List<ServerRows>> _f = _load();

  /// Sample data: everything stays on the screen.
  bool get _demo => widget.preview != null;
  late final _mic = widget.mic ?? Mic();

  /// Downloaded pictures and recordings, by message.
  final _files = <String, Uint8List>{};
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

  Future<void> _record(String uuid) async {
    if (!await _mic.start()) {
      if (mounted) _toast(context, 'اسمح للتطبيق باستخدام الميكروفون');
      return;
    }
    if (!mounted) return _mic.cancel();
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

  Future<void> _sendVoice(HubShop s, String uuid, String name, List<Map<String, dynamic>> rows) async {
    final seconds = _seconds < 1 ? 1 : _seconds;
    _stopRecording();
    final bytes = await _mic.stop();
    if (bytes == null || !mounted) return;
    // A picture or words waiting in the field go out first (2026-12-26).
    if (_photos.containsKey(uuid) || _replyOf(uuid).text.trim().isNotEmpty) {
      if (!await _reply(s, uuid, name, rows) || !mounted) return;
    }
    await _sendMedia(s, uuid, name, rows, 'voice', bytes, seconds);
  }

  Future<bool> _sendMedia(HubShop s, String uuid, String name, List<Map<String, dynamic>> rows, String kind, Uint8List bytes, int seconds, [String body = '']) async {
    if (_demo) {
      _add(rows, uuid, name, {'media_kind': kind, 'bytes': bytes, 'seconds': seconds, 'body': body});
      return true;
    }
    return _onShop(s, (l) => l.supportSendMedia(uuid, kind, bytes, seconds, body));
  }

  /// Puts a picture in the reply field; it goes out with the words beside it.
  Future<void> _photo(String uuid) async {
    final Uint8List? bytes;
    if (widget.pick != null) {
      bytes = await widget.pick!();
    } else {
      final f = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'صور', extensions: ['jpg', 'jpeg', 'png', 'webp']),
        ],
      );
      bytes = await f?.readAsBytes();
    }
    if (bytes == null) return;
    // The picker gives the file as it is: keep a message a sensible size.
    if (bytes.length > 8 * 1024 * 1024) {
      if (mounted) _toast(context, 'الصورة كبيرة جداً (الحد 8 ميغا)');
      return;
    }
    if (mounted) setState(() => _photos[uuid] = bytes!);
  }

  Future<void> _close(HubShop s, List<Map<String, dynamic>> rows, String uuid, String name) async {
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
    if (_demo) {
      setState(() {
        rows.removeWhere((m) => '${m['shop_id']}' == uuid);
        _closed.insert(0, (shop: name, at: DateTime.now(), title: text));
      });
      return;
    }
    await _onShop(s, (l) async {
      await l.supportClose(uuid);
      await widget.hub!.from('support_closed').insert({'shop_name': name, 'title': text});
    });
  }

  Future<List<ServerRows>> _load() => widget.preview != null
      ? Future.value(_sample)
      : _live();

  Future<List<ServerRows>> _live() async {
    final hub = widget.hub!;
    try {
      final r = await hub.from('support_closed').select().order('closed_at', ascending: false).limit(50);
      _closed
        ..clear()
        ..addAll([
          for (final c in r)
            (shop: '${c['shop_name']}', at: DateTime.parse('${c['closed_at']}').toLocal(), title: '${c['title']}'),
        ]);
    } catch (_) {
      // A hub without v019 yet simply keeps no lines.
    }
    return _loadAll(hub, widget.shops, (l) async {
      final rows = await l.supportInbox();
      for (final m in rows) {
        if (m['media_kind'] == null) continue;
        final id = '${m['id']}';
        m['bytes'] = _files[id] ??= base64Decode(await l.supportMedia(id));
        m['seconds'] = m['media_seconds'];
        if (m['body'] == 'رسالة صوتية' || m['body'] == 'صورة') m['body'] = '';
      }
      return rows;
    });
  }

  /// Runs [op] on the shop's server, then reads the conversations again.
  Future<bool> _onShop(HubShop s, Future<void> Function(ShopLink l) op) async {
    if (blockedByReadOnly(context) || widget.hub == null) return false;
    try {
      final l = ShopLink(s, widget.hub!);
      await l.restore();
      await op(l);
      if (mounted) setState(() => _f = _load());
      return true;
    } catch (e) {
      if (mounted) _toast(context, shopError(e));
      return false;
    }
  }

  /// The reply field of each conversation.
  final _replies = <String, TextEditingController>{};

  TextEditingController _replyOf(String uuid) =>
      _replies.putIfAbsent(uuid, TextEditingController.new);

  /// Pictures waiting in a reply field, by conversation.
  final _photos = <String, Uint8List>{};

  /// Sends the waiting picture and the words together; true once they are gone.
  Future<bool> _reply(HubShop s, String shopUuid, String name, List<Map<String, dynamic>> rows) async {
    final text = _replyOf(shopUuid).text.trim(), photo = _photos[shopUuid];
    if (photo == null && text.isEmpty) return false;
    final bool sent;
    if (photo != null) {
      sent = await _sendMedia(s, shopUuid, name, rows, 'image', photo, 0, text);
    } else if (_demo) {
      _add(rows, shopUuid, name, {'body': text});
      sent = true;
    } else {
      sent = await _onShop(s, (l) => l.supportReply(shopUuid, text));
    }
    if (sent && mounted) {
      setState(() {
        _photos.remove(shopUuid);
        _replyOf(shopUuid).clear();
      });
    }
    return sent;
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
                IconButton(
                  key: ValueKey('closeThread'),
                  tooltip: 'إغلاق المحادثة',
                  onPressed: () => _close(s, rows, uuid, name),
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
    if (_recording == uuid) {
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
                    onPressed: () {
                      _stopRecording();
                      _mic.cancel();
                    },
                    icon: Icon(Icons.delete_outline_rounded, color: HubColors.danger),
                  ),
                  Icon(Icons.circle, size: 9, color: HubColors.danger),
                  SizedBox(width: 8),
                  Text(clockOf(_seconds)),
                  SizedBox(width: 14),
                  Expanded(child: Wave(HubColors.line)),
                  SizedBox(width: 16),
                ],
              ),
            ),
          ),
          SizedBox(width: 8),
          round('recSend', Icons.send_rounded, () => _sendVoice(s, uuid, name, rows)),
        ],
      );
    }
    final text = _replyOf(uuid), photo = _photos[uuid];
    final ready = photo != null || text.text.trim().isNotEmpty;
    final row = Row(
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
                      hintText: photo == null ? 'رسالة…' : 'أضف تعليقاً…',
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _photo(uuid),
                  icon: Icon(Icons.photo_outlined),
                ),
                // With words or a picture waiting, the round button sends; the
                // microphone stays within reach here (2026-12-26).
                if (ready)
                  IconButton(
                    key: ValueKey('mic'),
                    onPressed: () => _record(uuid),
                    icon: Icon(Icons.mic_none_rounded),
                  ),
                SizedBox(width: 4),
              ],
            ),
          ),
        ),
        SizedBox(width: 8),
        if (ready)
          round('send', Icons.send_rounded, () => _reply(s, uuid, name, rows))
        else
          round('mic', Icons.mic_rounded, () => _record(uuid)),
      ],
    );
    if (photo == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          key: ValueKey('pendingPhoto'),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.memory(photo, width: 84, height: 84, fit: BoxFit.cover),
            ),
            PositionedDirectional(
              top: 0,
              end: 0,
              child: IconButton(
                key: ValueKey('dropPhoto'),
                tooltip: 'إزالة الصورة',
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  backgroundColor: HubColors.bg.withValues(alpha: .85),
                ),
                onPressed: () => setState(() => _photos.remove(uuid)),
                icon: Icon(Icons.close_rounded, size: 16),
              ),
            ),
          ],
        ),
        SizedBox(height: 8),
        row,
      ],
    );
  }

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
                VoiceNote(
                  bytes: m['bytes'] as Uint8List? ?? Uint8List(0),
                  seconds: (m['seconds'] as num? ?? 0).toInt(),
                  ink: ink,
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
