/// «رسائل الدعم» as in WhatsApp (2026-12-26): the people of every shop in a
/// list, each conversation on a page of its own. Shops whose server has no v182
/// keep one conversation, with their owner.
///
/// Shop v201 (2026-12-29): a conversation is a session. A request waits at the
/// top («طلبات المحادثة») until «قبول»; the chat then opens on the shop's side
/// by itself. «إنهاء المحادثة» deletes it on both sides and keeps one line
/// (shop, day, how long). A request nobody accepts ends after 30 minutes.
library;

import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_kit.dart';
import 'home_screen.dart' show hubWide;
import 'hub_prefs.dart';
import 'shop_link.dart';
import 'support_pulse.dart';
import 'theme.dart';
import 'tool_screens_2.dart';
import 'tool_screens_4.dart';
import 'voice.dart';
import 'widgets.dart';

/// Someone support may write to.
class SupportPerson {
  const SupportPerson({required this.shop, required this.shopUuid, required this.shopName, this.member, this.name = '', this.role = 'owner', this.full = false});
  final HubShop shop;
  final String shopUuid, shopName;

  /// Null = the owner.
  final String? member;
  final String name, role;

  /// The server has v182.
  final bool full;

  String get key => '$shopUuid|${member ?? ''}';
  String get title => member == null ? 'المالك' : name;
  String get roleAr => switch (role) {
    'owner' => 'مالك المحل',
    'manager' => 'مدير',
    'sales' => 'مبيعات',
    'viewer' => 'مشاهدة فقط',
    _ => role,
  };

  bool owns(Map<String, dynamic> m) => '${m['shop_id']}' == shopUuid && m['member_id'] == member;
}

/// The words the server puts for a message without any.
bool _noWords(Object? body) => body == null || body == '' || body == 'رسالة صوتية' || body == 'صورة';

String _summary(Map<String, dynamic> m) => switch (m['media_kind']) {
  'voice' => 'رسالة صوتية',
  'image' when _noWords(m['body']) => 'صورة',
  _ => '${m['body']}',
};

/// «10:24» today, the date before that.
String _when(Object? at) {
  final d = DateTime.tryParse('${at ?? ''}')?.toLocal();
  if (d == null) return '';
  final now = DateTime.now();
  return d.year == now.year && d.month == now.month && d.day == now.day ? '${'${d.hour}'.padLeft(2, '0')}:${'${d.minute}'.padLeft(2, '0')}' : fmtDate(at).split(' ').first;
}

class _Server {
  _Server(this.shop, this.rows, this.people, {this.note, this.sessions});
  final HubShop shop;
  List<Map<String, dynamic>> rows;
  final List<SupportPerson> people;
  final String? note;

  /// Waiting and open sessions (shop v201); null = a server without them.
  List<Map<String, dynamic>>? sessions;

  Map<String, dynamic>? sessionOf(SupportPerson p) => sessions?.where(p.owns).firstOrNull;
}

/// «12 د», «1 س 5 د».
String supportDuration(int seconds) {
  final m = (seconds / 60).round();
  if (m < 1) return 'أقل من دقيقة';
  return m < 60 ? '$m د' : '${m ~/ 60} س${m % 60 == 0 ? '' : ' ${m % 60} د'}';
}

/// «منذ 4 د» since a request was made.
String _since(Object? at) {
  final d = DateTime.tryParse('${at ?? ''}');
  if (d == null) return '';
  final m = DateTime.now().difference(d).inMinutes;
  return m < 1 ? 'الآن' : 'منذ\u00a0$m\u00a0د';
}

class SupportInboxScreen extends StatefulWidget {
  SupportInboxScreen({super.key, this.hub, this.shops = const [], this.preview, this.previewPeople, this.previewSessions, this.mic, this.pick, this.openShop, this.openUuid, this.openMember});
  final SupabaseClient? hub;
  final List<HubShop> shops;

  /// Opens this conversation as soon as the list is read (a tap on a
  /// notification): the hub's shop id, and optionally the conversation.
  final String? openShop, openUuid, openMember;

  /// Sample data: everything stays on the screen.
  final List<ServerRows>? preview;
  final List<Map<String, dynamic>>? previewPeople;

  /// Sample sessions (shop v201) of the first sample server; null = none.
  final List<Map<String, dynamic>>? previewSessions;
  final Mic? mic;

  /// Picks a picture instead of the device's file window (tests).
  final Future<Uint8List?> Function()? pick;
  @override
  State<SupportInboxScreen> createState() => _SupportInboxState();
}

class _SupportInboxState extends State<SupportInboxScreen> {
  late Future<List<_Server>> _f = _load();
  bool get _demo => widget.preview != null;
  late final _sample = [
    for (final s in widget.preview ?? const <ServerRows>[]) ServerRows(s.shop, [...s.rows], note: s.note),
  ];

  /// What stays of a closed conversation: one line.
  final _closed = <({String shop, DateTime at, String title, int? seconds})>[];
  late final _sampleSessions = widget.previewSessions == null ? null : [for (final x in widget.previewSessions!) {...x}];

  /// New requests show up by themselves (a push rings too): every 30
  /// seconds while on screen, never two reads at once, none while the app is
  /// in the background, through the same links (no new client each time).
  Timer? _poll;
  AppLifecycleListener? _life;
  bool _away = false, _reading = false;
  final _links = <String, ShopLink>{};

  @override
  void initState() {
    super.initState();
    if (_demo) {
      SupportReads.memoryOnly = true;
    } else {
      _poll = Timer.periodic(const Duration(seconds: 30), (_) => _again());
      _life = AppLifecycleListener(
        onResume: () {
          _away = false;
          _again();
        },
        onHide: () => _away = true,
        onPause: () => _away = true,
      );
    }
    if (widget.openShop != null) unawaited(_f.then(_openFirst));
  }

  void _again() {
    if (!mounted || _away || _reading) return;
    setState(() => _f = _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _life?.dispose();
    for (final l in _links.values) {
      l.dispose();
    }
    super.dispose();
  }

  /// The conversation a notification named; the list when it is not there
  /// (a request still waiting has none yet).
  Future<void> _openFirst(List<_Server> data) async {
    if (!mounted) return;
    for (final s in data) {
      if (s.shop.id != widget.openShop) continue;
      final p = s.people.where((p) => (widget.openUuid == null || p.shopUuid == widget.openUuid) && p.member == widget.openMember).firstOrNull;
      if (p != null) return _open(p, s);
    }
  }

  /// «تم القراءة»: on the shop's server (v182) and on this device (every server).
  Future<void> _markRead(SupportPerson p, _Server s) async {
    final mine = s.rows.where(p.owns).toList();
    if (supportUnread(mine) == 0) return;
    setState(() {}); // the dot goes at once
    await SupportReads.mark(p.shop.id, mine);
    if (mounted) setState(() {});
    if (_demo || !p.full) return;
    try {
      final l = _links.putIfAbsent(p.shop.id, () => ShopLink(p.shop, widget.hub!));
      if (await l.ensure()) await l.supportRead(p.shopUuid, p.member);
    } catch (_) {
      // Kept as read here; the server is told again when the chat opens.
    }
  }

  /// «قراءة الكل».
  Future<void> _markAll(List<_Server> data) async {
    await Future.wait([
      for (final s in data)
        for (final p in s.people)
          if (supportUnread(s.rows.where(p.owns).toList()) > 0) _markRead(p, s),
    ]);
  }

  Future<List<_Server>> _load() async {
    if (_demo) {
      return [
        for (final (i, s) in _sample.indexed) _server(s.shop, s.rows, widget.previewPeople, s.note, i == 0 ? _sampleSessions : null),
      ];
    }
    try {
      final r = await widget.hub!.from('support_closed').select().order('closed_at', ascending: false).limit(50);
      _closed
        ..clear()
        ..addAll([
          for (final c in r) (shop: '${c['shop_name']}', at: DateTime.parse('${c['closed_at']}').toLocal(), title: '${c['title']}', seconds: (c['seconds'] as num?)?.toInt()),
        ]);
    } catch (_) {
      // A hub without v019 yet simply keeps no lines.
    }
    final people = <String, List<Map<String, dynamic>>?>{};
    final sessions = <String, List<Map<String, dynamic>>?>{};
    _reading = true;
    try {
      await SupportReads.load();
      final rows = await loadAllServers(widget.hub!, widget.shops, (l) async {
        final (messages, who, live) = await (l.supportInbox(), l.supportPeople(), l.supportSessions()).wait;
        people[l.shop.id] = who;
        sessions[l.shop.id] = live;
        return SupportReads.apply(l.shop.id, messages);
      }, links: _links);
      return [for (final s in rows) _server(s.shop, s.rows, people[s.shop.id], s.note, sessions[s.shop.id])];
    } finally {
      _reading = false;
    }
  }

  _Server _server(HubShop shop, List<Map<String, dynamic>> rows, List<Map<String, dynamic>>? who, String? note, [List<Map<String, dynamic>>? sessions]) {
    final people = <String, SupportPerson>{};
    void add(SupportPerson p) => people.putIfAbsent(p.key, () => p);
    if (note == null) {
      for (final p in who ?? const <Map<String, dynamic>>[]) {
        add(
          SupportPerson(
            shop: shop,
            shopUuid: '${p['shop_id']}',
            shopName: '${p['shop_name'] ?? shop.name}',
            member: p['member_id'] as String?,
            name: '${p['name'] ?? ''}',
            role: '${p['role'] ?? 'owner'}',
            full: true,
          ),
        );
      }
      // A conversation with someone who is no longer in that list stays; so
      // does whoever asks for a session.
      for (final m in [...rows, ...?sessions]) {
        add(
          SupportPerson(
            shop: shop,
            shopUuid: '${m['shop_id']}',
            shopName: '${m['shop_name'] ?? shop.name}',
            member: m['member_id'] as String?,
            name: '${m['member_name'] ?? ''}',
            role: '${m['member_role'] ?? 'owner'}',
            full: who != null,
          ),
        );
      }
    }
    return _Server(shop, rows, people.values.toList(), note: note, sessions: sessions);
  }

  /// Wide screens: the conversation beside the list; elsewhere each on a page.
  bool _panes = false;
  SupportPerson? _beside;

  SupportChatScreen _chat(SupportPerson p, _Server s, {bool pane = false}) => SupportChatScreen(
    key: ValueKey('talk_${p.key}'),
    person: p,
    hub: widget.hub,
    rows: s.rows,
    demo: _demo,
    mic: widget.mic,
    pick: widget.pick,
    pane: pane,
    sessions: s.sessions != null,
    session: s.sessionOf(p),
    onSession: (x) => setState(() {
      s.sessions?.removeWhere(p.owns);
      if (x != null) s.sessions?.add(x);
    }),
    onRows: pane ? (rows) => setState(() => s.rows = rows) : null,
    onClosed: pane ? (title, seconds) => _reload(p, (title: title, seconds: seconds)) : null,
  );

  void _reload(SupportPerson p, ({String title, int? seconds})? closed) => setState(() {
    if (_demo && closed != null) _closed.insert(0, (shop: p.shopName, at: DateTime.now(), title: closed.title, seconds: closed.seconds));
    if (closed != null) _beside = null;
    _f = _load();
  });

  Future<void> _open(SupportPerson p, _Server s) async {
    unawaited(_markRead(p, s));
    if (_panes) return setState(() => _beside = p);
    final closed = await Navigator.of(context).push<({String title, int? seconds})>(MaterialPageRoute(builder: (_) => _chat(p, s)));
    if (mounted) _reload(p, closed);
  }

  /// «قبول»: the chat opens on both sides.
  Future<void> _accept(Map<String, dynamic> x, _Server s) async {
    final p = s.people.where((p) => p.owns(x)).firstOrNull;
    if (p == null) return;
    if (_demo) {
      setState(() => x['status'] = 'active');
    } else {
      if (blockedByReadOnly(context, p.member == null ? 'chat.reply' : 'chat.staff')) return;
      try {
        final l = ShopLink(s.shop, widget.hub!);
        await l.restore();
        final r = await l.supportAccept('${x['id']}');
        setState(() => x.addAll(r));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(shopError(e))));
        return setState(() => _f = _load());
      }
    }
    if (mounted) await _open(p, s);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => FutureBuilder<List<_Server>>(
      future: _f,
      builder: (context, snap) {
        _panes = hubWide(context, box.maxWidth) && box.maxWidth >= 700;
        final list = ToolFrame2('رسائل الدعم', [_list(snap.data)]);
        if (!_panes) return list;
        final open = _beside, server = snap.data?.where((s) => s.people.any((p) => p.key == open?.key)).firstOrNull;
        return Row(
          children: [
            SizedBox(width: box.maxWidth >= 1000 ? 380 : 320, child: list),
            VerticalDivider(width: 1, thickness: .5, color: HubColors.edge),
            Expanded(
              child: open == null || server == null
                  ? Material(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      child: Center(child: Icon(Icons.forum_outlined, size: 56, color: HubColors.edge)),
                    )
                  : _chat(open, server, pane: true),
            ),
          ],
        );
      },
    ),
  );

  Widget _list(List<_Server>? data) {
    if (data == null)
      return const Padding(
        padding: EdgeInsets.all(30),
        child: Center(child: CircularProgressIndicator()),
      );
    final anyUnread = data.any((s) => s.people.any((p) => supportUnread(s.rows.where(p.owns).toList()) > 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (anyUnread)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton.icon(
                key: const ValueKey('readAll'),
                style: OutlinedButton.styleFrom(shape: const StadiumBorder(), minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 18)),
                onPressed: () => _markAll(data),
                icon: const Icon(Icons.done_all_rounded, size: 18),
                label: const Text('قراءة الكل'),
              ),
            ),
          ),
        ?_requests(data),
        for (final s in data)
          if (s.note != null) _note(s.shop.name, s.note!) else if (s.people.isEmpty) _note(s.shop.name, 'لا توجد رسائل') else ..._shops(s),
        for (final c in _closed)
          _note(c.shop, ['أُغلقت ${fmtDate(c.at.toIso8601String())}', if (c.seconds case final n?) supportDuration(n), if (c.title.isNotEmpty) c.title].join(' · ')),
      ],
    );
  }

  /// «طلبات المحادثة»: who waits, oldest first, each with «قبول».
  Widget? _requests(List<_Server> data) {
    final waiting = [
      for (final s in data)
        for (final x in s.sessions ?? const <Map<String, dynamic>>[])
          if (x['status'] == 'pending') (x: x, s: s),
    ]..sort((a, b) => '${a.x['requested_at']}'.compareTo('${b.x['requested_at']}'));
    if (waiting.isEmpty) return null;
    return Padding(
      key: const ValueKey('supportRequests'),
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
              child: Row(
                children: [
                  const Text('طلبات المحادثة', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(width: 8),
                  Badge.count(key: const ValueKey('requestsBadge'), count: waiting.length, backgroundColor: HubColors.danger),
                ],
              ),
            ),
            for (final w in waiting) _request(w.x, w.s),
          ],
        ),
      ),
    );
  }

  Widget _request(Map<String, dynamic> x, _Server s) {
    final p = s.people.where((p) => p.owns(x)).firstOrNull;
    final who = [x['shop_name'] ?? s.shop.name, if (p != null && p.member != null) p.name].join(' · ');
    final subject = '${x['subject'] ?? ''}'.trim();
    return Padding(
      key: ValueKey('request_${x['id']}'),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Row(
        children: [
          CircleAvatar(radius: 21, backgroundColor: HubColors.card2, child: Icon(Icons.support_agent_rounded, size: 21, color: HubColors.warn)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(who, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 2),
                Text(
                  [subject.isEmpty ? 'بدون موضوع' : subject, _since(x['requested_at'])].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: HubColors.label, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            key: ValueKey('accept_${x['id']}'),
            style: FilledButton.styleFrom(minimumSize: const Size(96, 42), shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 22)),
            onPressed: p == null || !HubPrefs.can(p.member == null ? 'chat.reply' : 'chat.staff') ? null : () => _accept(x, s),
            child: const Text('قبول'),
          ),
        ],
      ),
    );
  }

  List<Widget> _shops(_Server s) {
    final byShop = <String, List<SupportPerson>>{};
    for (final p in s.people) {
      byShop.putIfAbsent(p.shopUuid, () => []).add(p);
    }
    DateTime? last(SupportPerson p) {
      final m = s.rows.where(p.owns).lastOrNull;
      return m == null ? null : DateTime.tryParse('${m['created_at']}');
    }

    return [
      for (final people in byShop.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Panel(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                  child: Text(people.first.shopName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ),
                // Latest first, then those not written to yet, the owner before the staff.
                for (final p in [...people.where((p) => last(p) != null).toList()..sort((a, b) => last(b)!.compareTo(last(a)!)), ...people.where((p) => last(p) == null)])
                  _row(p, s),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _row(SupportPerson p, _Server s) {
    final open = _panes && _beside?.key == p.key;
    final mine = s.rows.where(p.owns).toList();
    final m = mine.lastOrNull, unread = supportUnread(mine);
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        key: ValueKey('person_${p.member ?? 'owner'}'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        selected: open,
        selectedTileColor: HubColors.card2,
        leading: CircleAvatar(
          radius: 21,
          backgroundColor: HubColors.card2,
          child: p.member == null
              ? Icon(Icons.storefront_outlined, size: 21, color: HubColors.text)
              : Text(
                  p.name.isEmpty ? '؟' : p.name.characters.first.toUpperCase(),
                  style: TextStyle(color: HubColors.text, fontWeight: FontWeight.w700),
                ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                p.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
            if (p.member != null) ...[const SizedBox(width: 8), muted(p.roleAr)],
          ],
        ),
        subtitle: Text(
          m == null ? 'ابدأ محادثة' : '${m['from_developer'] == true ? 'أنا: ' : ''}${_summary(m)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: HubColors.label, fontSize: 13),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (s.sessionOf(p)?['status'] == 'active')
              Container(
                key: ValueKey('live_${p.member ?? 'owner'}'),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: HubColors.tagOk, borderRadius: BorderRadius.circular(10)),
                child: Text('جلسة جارية', style: TextStyle(color: HubColors.tagOkText, fontSize: 11)),
              )
            else
              Text(_when(m?['created_at']), style: TextStyle(color: HubColors.label, fontSize: 11.5)),
            if (unread > 0 && !open) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    key: ValueKey('read_${p.member ?? 'owner'}'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _markRead(p, s),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      child: Text('تم القراءة', style: TextStyle(color: HubColors.sage, fontSize: 11.5, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Badge.count(count: unread, backgroundColor: HubColors.danger),
                ],
              ),
            ],
          ],
        ),
        onTap: () => _open(p, s),
      ),
    );
  }

  Widget _note(String name, String t) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Panel(
      child: Row(
        children: [
          Expanded(
            child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Flexible(
            flex: 2,
            child: Text(
              t,
              textAlign: TextAlign.end,
              style: TextStyle(color: HubColors.label, fontSize: 13),
            ),
          ),
        ],
      ),
    ),
  );
}

// ================================================================ one conversation

/// Pops with the title of the problem when the conversation was closed.
class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({
    super.key,
    required this.person,
    required this.rows,
    this.hub,
    this.demo = false,
    this.mic,
    this.pick,
    this.translate,
    this.pane = false,
    this.onRows,
    this.onClosed,
    this.sessions = false,
    this.session,
    this.onSession,
  });
  final SupportPerson person;

  /// The shop's server has sessions (v201): writing needs an open one.
  final bool sessions;

  /// This conversation's waiting or open session.
  final Map<String, dynamic>? session;
  final void Function(Map<String, dynamic>? session)? onSession;

  /// The messages of that server as the list has them.
  final List<Map<String, dynamic>> rows;
  final SupabaseClient? hub;
  final bool demo;
  final Mic? mic;
  final Future<Uint8List?> Function()? pick;

  /// Tests and samples; otherwise the shop's own, once its switch is open.
  final Translate? translate;

  /// Beside the list: no way back of its own; the list hears what is new here.
  final bool pane;
  final void Function(List<Map<String, dynamic>> rows)? onRows;
  final void Function(String title, int? seconds)? onClosed;
  @override
  State<SupportChatScreen> createState() => _SupportChatState();
}

class _SupportChatState extends State<SupportChatScreen> {
  SupportPerson get p => widget.person;

  /// The button an employee needs to write to this person.
  String get _writeKey => p.member == null ? 'chat.reply' : 'chat.staff';
  bool get _mayWrite => HubPrefs.can(_writeKey);
  late Map<String, dynamic>? _session = widget.session;
  bool get _live => _session?['status'] == 'active';
  late List<Map<String, dynamic>> _msgs = widget.rows.where(p.owns).toList();
  late final _mic = widget.mic ?? Mic();

  /// Downloaded pictures and recordings, by message.
  final _files = <String, Uint8List>{};
  Future<ShopLink>? _link;
  Timer? _poll;
  bool _asking = false;
  ChatItem? _replyTo;
  String? _selected;
  ChatTranslation? _translation;

  @override
  void initState() {
    super.initState();
    if (widget.translate case final t?) _useTranslation(t);
    if (widget.demo) {
      for (final m in _msgs) {
        if (m['from_developer'] != true) m['read_at'] ??= DateTime.now().toIso8601String();
      }
      return;
    }
    unawaited(_start());
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _translation?.dispose();
    super.dispose();
  }

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  void _useTranslation(Translate t) => _translation = ChatTranslation(t)..addListener(_translate);

  Future<void> _translate() async {
    if (mounted) setState(() {});
    try {
      await _translation?.fill([for (final m in _msgs) _item(m)]);
    } on ChatError catch (e) {
      _toast(e.message);
    }
  }

  Future<ShopLink> _shop() => _link ??= () async {
    final l = ShopLink(p.shop, widget.hub!);
    await l.restore();
    return l;
  }();

  Future<void> _start() async {
    unawaited(_fetchFiles());
    try {
      final l = await _shop();
      await _markRead(l);
      if (!p.full) return;
      if (await l.translateOpen(p.shopUuid) && mounted) {
        setState(
          () => _useTranslation((texts, to) async {
            try {
              return await l.translate(p.shopUuid, texts, to);
            } on FunctionException catch (e) {
              throw ChatError(switch (e.status) {
                429 => 'انتهى رصيد الترجمة لهذا الشهر',
                403 || 404 || 503 => 'الترجمة غير مفعّلة لهذا المحل بعد',
                _ => 'تعذّرت الترجمة، حاول بعد قليل',
              });
            } catch (_) {
              throw const ChatError('تعذّرت الترجمة، حاول بعد قليل');
            }
          }),
        );
      }
    } catch (e) {
      _toast(shopError(e));
    }
  }

  /// Read on this device (every server) and on the server (v182).
  Future<void> _markRead(ShopLink l) async {
    if (supportUnread(_msgs) == 0) return;
    await SupportReads.mark(p.shop.id, _msgs);
    if (p.full) await l.supportRead(p.shopUuid, p.member);
  }

  /// Reads the conversation again; a refresh that fails leaves what is shown.
  Future<void> _refresh() async {
    if (_asking || widget.demo) return;
    _asking = true;
    try {
      final l = await _shop();
      final all = SupportReads.apply(p.shop.id, await l.supportInbox()), rows = all.where(p.owns).toList();
      if (!mounted) return;
      widget.onRows?.call(all);
      setState(() => _msgs = rows);
      await _markRead(l);
      await _fetchFiles();
      await _translate();
    } catch (_) {
    } finally {
      _asking = false;
    }
  }

  /// Newest first: those are on the screen.
  Future<void> _fetchFiles() async {
    if (widget.demo) return;
    for (final m in _msgs.reversed.toList()) {
      final id = '${m['id']}';
      if (m['media_kind'] == null || _files.containsKey(id)) continue;
      try {
        final bytes = base64Decode(await (await _shop()).supportMedia(id));
        if (!mounted) return;
        setState(() => _files[id] = bytes);
      } catch (_) {
        return; // asked again with the next refresh
      }
    }
  }

  ChatItem _item(Map<String, dynamic> m) {
    final id = '${m['id'] ?? identityHashCode(m)}', kind = m['media_kind'];
    final bytes = m['bytes'] as Uint8List? ?? _files[id] ?? (widget.demo && kind != null ? Uint8List(0) : null);
    final dev = m['from_developer'] == true;
    return ChatItem(
      id: id,
      mine: dev,
      time: _when(m['created_at']),
      text: kind != null && _noWords(m['body']) ? '' : '${m['body'] ?? ''}',
      photo: kind == 'image' ? bytes : null,
      voice: kind == 'voice' && bytes != null ? Voice(bytes, (m['seconds'] as num? ?? m['media_seconds'] as num? ?? 0).toInt(), '${m['media_wave'] ?? ''}') : null,
      loading: kind != null && bytes == null,
      seen: dev ? m['read_at'] != null : null,
      replyTo: m['reply_to'] as String?,
    );
  }

  Future<bool> _send(String text, Uint8List? photo, Voice? voice) async {
    final kind = voice != null ? 'voice' : (photo != null ? 'image' : null);
    if (widget.demo) {
      final m = <String, dynamic>{
        'id': 'demo${DateTime.now().microsecondsSinceEpoch}',
        'shop_id': p.shopUuid,
        'shop_name': p.shopName,
        'member_id': p.member,
        'member_name': p.name,
        'member_role': p.role,
        'from_developer': true,
        'body': text,
        'created_at': DateTime.now().toIso8601String(),
        'media_kind': kind,
        'bytes': voice?.bytes ?? photo,
        'seconds': voice?.seconds,
        'media_wave': voice?.wave,
        'reply_to': _replyTo?.id,
      };
      widget.rows.add(m);
      setState(() => (_msgs = [..._msgs, m], _replyTo = null));
      widget.onRows?.call(widget.rows);
      return true;
    }
    if (blockedByReadOnly(context, _writeKey)) return false;
    try {
      final l = await _shop();
      await l.supportWrite(
        p.shopUuid,
        p.member,
        full: p.full,
        body: text,
        kind: kind,
        bytes: voice?.bytes ?? photo,
        seconds: voice?.seconds ?? 0,
        wave: voice?.wave ?? '',
        reply: _replyTo?.id,
      );
    } catch (e) {
      throw ChatError(shopError(e));
    }
    if (mounted) setState(() => _replyTo = null);
    await _refresh();
    return true;
  }

  Future<Uint8List?> _pick() async {
    final Uint8List? bytes;
    if (widget.pick != null) {
      bytes = await widget.pick!();
    } else {
      final f = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'صور', extensions: ['jpg', 'jpeg', 'png', 'webp'], mimeTypes: ['image/jpeg', 'image/png', 'image/webp']),
        ],
      );
      bytes = await f?.readAsBytes();
    }
    // The picker gives the file as it is: keep a message a sensible size.
    if (bytes != null && bytes.length > 8 * 1024 * 1024) throw const ChatError('الصورة كبيرة جداً (الحد 8 ميغا)');
    return bytes;
  }

  /// «فتح جلسة»: he starts it himself; the shop's chat opens by itself.
  Future<void> _openSession() async {
    Map<String, dynamic> r;
    if (widget.demo) {
      r = {'id': 'demo-s${DateTime.now().microsecondsSinceEpoch}', 'status': 'active', 'shop_id': p.shopUuid, 'member_id': p.member, 'accepted_at': DateTime.now().toIso8601String()};
    } else {
      if (blockedByReadOnly(context, _writeKey)) return;
      try {
        r = {'shop_id': p.shopUuid, 'member_id': p.member, ...await (await _shop()).supportOpen(p.shopUuid, p.member)};
      } catch (e) {
        return _toast(shopError(e));
      }
    }
    if (!mounted) return;
    setState(() => _session = r);
    widget.onSession?.call(r);
  }

  /// «إنهاء المحادثة»: deleted on both sides; the shop sees «انتهت الجلسة».
  Future<void> _end() async {
    final title = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إنهاء المحادثة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('تُحذف الرسائل والصور والتسجيلات من الطرفين، ويظهر للزبون «انتهت الجلسة، شكراً لك». يبقى سطر واحد: اليوم والمحل والمدة.'),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('endTitle'),
              controller: title,
              decoration: const InputDecoration(labelText: 'عنوان المشكلة (اختياري)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('تراجع')),
          FilledButton(
            key: const ValueKey('endConfirm'),
            style: FilledButton.styleFrom(minimumSize: const Size(130, 44), shape: const StadiumBorder(), backgroundColor: HubColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إنهاء وحذف'),
          ),
        ],
      ),
    );
    final text = title.text.trim();
    if (ok != true || !mounted) return;
    int? seconds;
    if (widget.demo) {
      widget.rows.removeWhere(p.owns);
      final at = DateTime.tryParse('${_session?['accepted_at'] ?? ''}');
      seconds = at == null ? 0 : DateTime.now().difference(at).inSeconds;
    } else {
      if (blockedByReadOnly(context, 'chat.close')) return;
      try {
        final r = await (await _shop()).supportEnd('${_session!['id']}');
        seconds = (r['seconds'] as num?)?.toInt();
      } catch (e) {
        return _toast(shopError(e));
      }
      try {
        await widget.hub!.from('support_closed').insert({'shop_name': p.shopName, 'title': text, 'seconds': ?seconds});
      } catch (_) {
        // A hub without v024: the line without how long.
        try {
          await widget.hub!.from('support_closed').insert({'shop_name': p.shopName, 'title': text});
        } catch (_) {}
      }
    }
    if (!mounted) return;
    widget.onSession?.call(null);
    if (widget.onClosed case final done?) return done(text, seconds);
    Navigator.of(context).pop((title: text, seconds: seconds));
  }

  Future<void> _close() async {
    final title = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إغلاق المحادثة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('تُحذف الرسائل والصور والتسجيلات من الطرفين، ولا يمكن استرجاعها.'),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('closeTitle'),
              controller: title,
              decoration: const InputDecoration(labelText: 'عنوان المشكلة (اختياري)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('تراجع')),
          FilledButton(
            key: const ValueKey('closeConfirm'),
            style: FilledButton.styleFrom(minimumSize: const Size(120, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إغلاق وحذف'),
          ),
        ],
      ),
    );
    final text = title.text.trim();
    if (ok != true || !mounted) return;
    if (widget.demo) {
      widget.rows.removeWhere(p.owns);
    } else {
      if (blockedByReadOnly(context, 'chat.close')) return;
      try {
        await (await _shop()).supportClose(p.shopUuid, p.member);
        await widget.hub!.from('support_closed').insert({'shop_name': p.shopName, 'title': text});
      } catch (e) {
        return _toast(shopError(e));
      }
    }
    if (!mounted) return;
    if (widget.onClosed case final done?) return done(text, null);
    Navigator.of(context).pop((title: text, seconds: null));
  }

  @override
  Widget build(BuildContext context) {
    final items = [for (final m in _msgs) _item(m)], byId = {for (final i in items) i.id: i};
    final primary = Theme.of(context).colorScheme.primary, onPrimary = Theme.of(context).colorScheme.onPrimary;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: MediaQuery.sizeOf(context).height < 500 ? 56 : 64,
        centerTitle: false,
        automaticallyImplyLeading: !widget.pane,
        titleSpacing: widget.pane ? 18 : 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              p.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            Text(
              p.member == null ? p.shopName : '${p.roleAr} · ${p.shopName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: HubColors.label, fontSize: 12.5, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: [
          if (_translation case final t?) TranslateButton(t),
          if (widget.sessions && _live && HubPrefs.can('chat.close'))
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 4),
              child: FilledButton(
                key: const ValueKey('endSession'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 38), shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 18), backgroundColor: HubColors.danger, foregroundColor: HubColors.onSand),
                onPressed: _end,
                child: const Text('إنهاء المحادثة'),
              ),
            )
          else if (items.isNotEmpty && HubPrefs.can('chat.close'))
            IconButton(key: const ValueKey('closeThread'), tooltip: 'إغلاق المحادثة', onPressed: _close, icon: const Icon(Icons.task_alt_rounded)),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                Expanded(
                  child: items.isEmpty
                      ? Center(child: muted(!_mayWrite ? 'لا توجد رسائل' : widget.sessions && !_live ? 'لا توجد رسائل' : 'اكتب أول رسالة'))
                      // Newest at the bottom, where the list opens.
                      : ListView.builder(
                          reverse: true,
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                          itemCount: items.length,
                          itemBuilder: (context, i) {
                            final m = items[items.length - 1 - i];
                            return ChatBubble(
                              key: ValueKey('msg_${m.id}'),
                              m,
                              color: m.mine ? primary : HubColors.card,
                              ink: m.mine ? onPrimary : HubColors.text,
                              border: m.mine ? null : HubColors.edge,
                              answered: byId[m.replyTo],
                              translation: _translation,
                              selected: _selected == m.id,
                              onSelect: () => setState(() => _selected = _selected == m.id ? null : m.id),
                              onReply: _mayWrite && (p.full || widget.demo) ? () => setState(() => (_replyTo = m, _selected = null)) : null,
                            );
                          },
                        ),
                ),
                if (!_mayWrite)
                  Padding(padding: const EdgeInsets.fromLTRB(12, 6, 12, 16), child: muted('للقراءة فقط'))
                else if (widget.sessions && !_live)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        muted(_session?['status'] == 'pending' ? 'ينتظر قبولك من «طلبات المحادثة»' : 'لا توجد جلسة مفتوحة'),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const ValueKey('openSession'),
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 48), shape: const StadiumBorder()),
                            onPressed: _openSession,
                            child: Text(_session?['status'] == 'pending' ? 'قبول وفتح المحادثة' : 'فتح جلسة'),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  child: ChatComposer(name: 'sup', recorder: _mic, onPickPhoto: _pick, onSend: _send, reply: _replyTo, onCancelReply: () => setState(() => _replyTo = null)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
