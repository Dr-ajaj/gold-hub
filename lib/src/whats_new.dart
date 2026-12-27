import 'discard_guard.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shell/ui.dart';
import 'shop/shop_ui.dart' show ovalInput;
import 'shop_link.dart';
import 'theme.dart';
import 'widgets.dart';

// «شو الجديد» (shop server migration v147): updates the shop app offers to
// its users. Each shop server has its own list (whats_new) with a global
// show switch per update, and a per-shop override (shop_whats_new).

/// The per-shop choices: auto follows the update's global switch.
const wnStates = [('auto', 'تلقائي'), ('on', 'يعمل'), ('off', 'متوقف')];

/// Who sees an update (whats_new.audience).
const wnAudiences = [('admins', 'المالك والمدير'), ('all', 'الكل')];

const wnNeedsUpdate = 'تطبيق المحل يحتاج إلى تحديث';
const wnEmpty = 'لا توجد تحديثات بعد';

String wnAudience(Object? a) => a == 'all' ? 'للكل' : 'للمالك والمدير';

/// Same check as admin_upsert_whats_new.
final wnVersionPattern = RegExp(r'^[0-9]+(\.[0-9]+){1,3}$');

/// Shown in «إضافة تحديث» when no published version is left to add.
const wnNoNewVersion = 'لا يوجد إصدار منشور جديد';

/// Published shop app (its latest.json lists what is really out).
const wnLatestJson = 'https://dr-ajaj.github.io/dardahab/latest.json';

/// Preview «إضافة تحديث»: a fixed published list, no network.
const wnPreviewPublished = [('1.3.20', 34), ('1.3.19', 33), ('1.3.18', 32)];

int _wnInt(Object? v) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}'.trim()) ?? 0;

/// Pure: the distinct (version, build) pairs in a latest.json (top level and
/// every `platforms.*`), newest build first. Bad entries are left out.
List<(String, int)> wnPublishedVersions(String json) {
  final j = (jsonDecode(json) as Map).cast<String, Object?>();
  final out = <(String, int)>{};
  void add(Map? m) {
    if (m == null) return;
    final v = '${m['version'] ?? ''}'.trim(), b = _wnInt(m['build']);
    if (wnVersionPattern.hasMatch(v) && b > 0) out.add((v, b));
  }

  add(j);
  final p = j['platforms'];
  if (p is Map) {
    for (final e in p.values) {
      if (e is Map) add(e);
    }
  }
  return out.toList()..sort((a, b) {
    final c = b.$2.compareTo(a.$2);
    return c != 0 ? c : b.$1.compareTo(a.$1);
  });
}

/// Pure: [published] without the versions already in «شو الجديد».
List<(String, int)> wnOfferable(
  List<(String, int)> published,
  Iterable<String> existing,
) {
  final have = existing.toSet();
  return [
    for (final p in published)
      if (!have.contains(p.$1)) p,
  ];
}

/// Reads the published versions; empty when offline or unreadable.
Future<List<(String, int)>> fetchPublishedVersions() async {
  try {
    final r = await http
        .get(
          Uri.parse('$wnLatestJson?t=${DateTime.now().millisecondsSinceEpoch}'),
        )
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return const [];
    return wnPublishedVersions(utf8.decode(r.bodyBytes));
  } catch (_) {
    return const [];
  }
}

void _toast(BuildContext context, String m) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

// ============================================================ shop page

/// «شو الجديد» inside the shop page's «أكتر»: each update with
/// تلقائي / شغّال / مطفي for this shop. [preview] = demo rows, no server.
class ShopWhatsNewPanel extends StatefulWidget {
  const ShopWhatsNewPanel({
    super.key,
    required this.link,
    required this.shopId,
    this.preview,
  });
  final ShopLink? link;

  /// The shop's id on its own server (uuid).
  final String shopId;
  final List<Map<String, dynamic>>? preview;

  @override
  State<ShopWhatsNewPanel> createState() => _ShopWhatsNewPanelState();
}

class _ShopWhatsNewPanelState extends State<ShopWhatsNewPanel> {
  List<Map<String, dynamic>>? _items;
  bool _missing = false, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.preview != null) {
      setState(() => _items = widget.preview);
      return;
    }
    final l = widget.link;
    if (l == null) return;
    try {
      final r = await l.whatsNew(widget.shopId);
      if (mounted) setState(() => _items = r);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _missing = isMissingRpc(e);
        _error = _missing ? null : shopError(e);
      });
    }
  }

  Future<void> _set(String version, String state) async {
    if (widget.preview != null) {
      return _toast(context, 'هذه معاينة، لا يوجد خادم');
    }
    final l = widget.link;
    if (l == null || blockedByReadOnly(context, 'tools.news')) return;
    setState(() => _busy = true);
    try {
      final r = await l.setShopWhatsNew(widget.shopId, version, state);
      if (!mounted) return;
      setState(() {
        _items = r;
        _busy = false;
      });
      _toast(context, 'حُفظ');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(context, isMissingRpc(e) ? wnNeedsUpdate : shopError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_missing) {
      return DRow(
        key: ValueKey('wnNeedsUpdate'),
        title: wnNeedsUpdate,
        sub: 'خادم هذا المحل لا يدعم «ما الجديد» بعد',
        dot: HubColors.warn,
      );
    }
    if (_error != null) {
      return DRow(title: _error!, dot: HubColors.danger);
    }
    final items = _items;
    if (items == null) {
      return Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (items.isEmpty) return DRow(key: ValueKey('wnEmpty'), title: wnEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++)
          DecoratedBox(
            decoration: BoxDecoration(
              border: i == 0
                  ? null
                  : Border(top: BorderSide(color: HubColors.edge)),
            ),
            child: _row(items[i]),
          ),
      ],
    );
  }

  Widget _row(Map<String, dynamic> w) {
    final version = '${w['version']}';
    final show = w['show'] == true;
    final on = w['effective'] == true;
    final state = (w['state'] as String?) ?? 'auto';
    return Padding(
      key: ValueKey('wn_$version'),
      padding: EdgeInsets.fromLTRB(13, 10, 13, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 7),
                child: Dot(on ? HubColors.sage : HubColors.outline),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${w['title_ar'] ?? ''}',
                      style: TextStyle(fontSize: 13.5, height: 1.35),
                    ),
                    Text(
                      [
                        version,
                        on ? 'ظاهر في هذا المحل' : 'مخفي في هذا المحل',
                        'العام ${show ? 'يعمل' : 'متوقف'}',
                      ].join(' · '),
                      style: mutedStyle.copyWith(height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          SegBar(
            keyPrefix: 'wn_${version}_state',
            height: 28,
            enabled: !_busy,
            options: wnStates,
            selected: state,
            onTap: (s) => _set(version, s),
          ),
        ],
      ),
    );
  }
}

// ============================================================ settings

/// One shop server's «شو الجديد» list (shops that share a server share it).
class WnServer {
  WnServer(
    this.shops, {
    this.link,
    this.items = const [],
    this.missing = false,
    this.note,
  });
  final List<HubShop> shops;
  final ShopLink? link;
  final List<Map<String, dynamic>> items;

  /// The server lacks the v147 functions.
  final bool missing;

  /// Why there are no rows (not connected, an error).
  final String? note;

  bool get ok => !missing && note == null;
  String get name => shops.map((s) => s.name).join('، ');
}

/// Reads every shop server once (shops grouped by server address).
Future<List<WnServer>> loadWhatsNew(
  SupabaseClient hub,
  List<HubShop> shops,
) async {
  final byUrl = <String, List<HubShop>>{};
  for (final s in shops) {
    if (s.url.isEmpty) continue;
    byUrl.putIfAbsent(s.url, () => []).add(s);
  }
  return Future.wait([
    for (final group in byUrl.values)
      () async {
        final l = ShopLink(group.first, hub);
        if (!await l.restore()) {
          return WnServer(group, note: 'غير متصل بخادم هذا المحل');
        }
        try {
          final uuid = (await l.license())?['shop_id'] ?? group.first.id;
          return WnServer(group, link: l, items: await l.whatsNew('$uuid'));
        } catch (e) {
          return isMissingRpc(e)
              ? WnServer(group, link: l, missing: true)
              : WnServer(group, link: l, note: shopError(e));
        }
      }(),
  ]);
}

/// One update across the servers that have it.
class WnMerged {
  WnMerged(this.version, this.build, this.title, this.audience);
  final String version, title, audience;
  final int build;

  /// The global switch on each server that has this update.
  final show = <WnServer, bool>{};
  bool get allOn => show.values.every((v) => v);
  bool get mixed => show.values.toSet().length > 1;
}

/// Updates of all working servers, newest build first.
List<WnMerged> mergeWhatsNew(List<WnServer> servers) {
  final m = <String, WnMerged>{};
  for (final s in servers.where((s) => s.ok)) {
    for (final w in s.items) {
      final v = '${w['version']}';
      final e = m.putIfAbsent(
        v,
        () => WnMerged(
          v,
          (w['build'] as num?)?.toInt() ?? 0,
          '${w['title_ar'] ?? ''}',
          '${w['audience'] ?? 'admins'}',
        ),
      );
      e.show[s] = w['show'] == true;
    }
  }
  return m.values.toList()..sort((a, b) {
    final c = b.build.compareTo(a.build);
    return c != 0 ? c : b.version.compareTo(a.version);
  });
}

/// «2 من 3 · ما زبط: دار دهب» or null when every server took it.
String? wnFailures(int total, List<String> failed) => failed.isEmpty
    ? null
    : 'نجح في ${total - failed.length} من $total · تعذّر: ${failed.join('، ')}';

/// الإعدادات → الإصدارات → «شو الجديد»: the global switch of each update
/// (set on every connected shop server) and «إضافة تحديث».
/// Shows «إضافة تحديث» on «شو الجديد» (hidden since 2026-12-16).
const showWhatsNewAdd = false;

class WhatsNewScreen extends StatefulWidget {
  const WhatsNewScreen({
    super.key,
    this.hub,
    this.shops = const [],
    this.preview,
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final List<WnServer>? preview;
  @override
  State<WhatsNewScreen> createState() => _WhatsNewScreenState();
}

class _WhatsNewScreenState extends State<WhatsNewScreen> {
  List<WnServer>? _servers;
  bool _busy = false;

  bool get _isPreview => widget.preview != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = _isPreview
        ? widget.preview!
        : widget.hub == null
        ? <WnServer>[]
        : await loadWhatsNew(widget.hub!, widget.shops);
    if (mounted) setState(() => _servers = r);
  }

  /// Runs [f] on each server, reloads and reports which shops failed.
  Future<void> _onAll(
    List<WnServer> targets,
    Future<void> Function(ShopLink l) f,
    String done,
  ) async {
    if (_isPreview) return _toast(context, 'هذه معاينة، لا يوجد خادم');
    if (blockedByReadOnly(context, 'tools.news')) return;
    if (targets.isEmpty) return _toast(context, 'لا يوجد محل متصل');
    setState(() => _busy = true);
    final failed = <String>[];
    await Future.wait([
      for (final s in targets)
        () async {
          try {
            await f(s.link!);
          } catch (_) {
            failed.add(s.name);
          }
        }(),
    ]);
    await _load();
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(context, wnFailures(targets.length, failed) ?? done);
  }

  Future<void> _toggle(WnMerged w, bool v) => _onAll(
    w.show.keys.toList(),
    (l) => l.setWhatsNewShow(w.version, v),
    v ? 'اشتغل «${w.version}»' : 'أُوقف «${w.version}»',
  );

  Future<void> _add() async {
    final existing = mergeWhatsNew(_servers ?? const []).map((w) => w.version);
    final offered =
        (_isPreview
                ? Future.value(wnPreviewPublished)
                : fetchPublishedVersions())
            .then((p) => wnOfferable(p, existing));
    final r = await showModalBottomSheet<(String, int, String, String)>(
      // A drag would skip the «تجاهل التغييرات؟» question.
      enableDrag: false,
      context: context,
      isScrollControlled: true,
      backgroundColor: HubColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: HubColors.edge),
      ),
      builder: (_) => DiscardGuard(child: WnAddSheet(versions: offered)),
    );
    if (r == null || !mounted) return;
    await _onAll(
      (_servers ?? const <WnServer>[]).where((s) => s.ok).toList(),
      (l) => l.upsertWhatsNew(
        version: r.$1,
        build: r.$2,
        titleAr: r.$3,
        audience: r.$4,
      ),
      'أُضيف «${r.$1}»، وهو متوقف حتى تشغّله',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: HubColors.bg,
    body: SafeArea(
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 820),
          child: ListView(
            key: ValueKey('whatsNewPage'),
            padding: EdgeInsets.fromLTRB(16, 18, 16, 28),
            children: [
              PageHead(
                'ما الجديد',
                meta: (_servers ?? const []).where((s) => s.ok).length > 1
                    ? 'يُطبَّق المفتاح على جميع المحلات المتصلة'
                    : 'تحديثات تظهر لأصحاب المحلات في التطبيق',
                leading: BackCircle(
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
              ..._body(),
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _body() {
    final servers = _servers;
    if (servers == null) {
      return [
        Padding(
          padding: EdgeInsets.all(30),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    final ok = servers.where((s) => s.ok).toList();
    final bad = servers.where((s) => !s.ok).toList();
    if (ok.isEmpty) {
      final missing = servers.isNotEmpty && servers.every((s) => s.missing);
      return [
        Sec(
          children: [
            DRow(
              key: ValueKey('wnNeedsUpdate'),
              title: missing ? wnNeedsUpdate : 'لا يوجد محل متصل',
              sub: missing
                  ? 'خوادم المحلات لا تدعم «ما الجديد» بعد'
                  : 'اتصل بسيرفر محل من صفحتو أول',
              dot: HubColors.warn,
            ),
          ],
        ),
        if (!missing) _badSec(bad),
      ];
    }
    final list = mergeWhatsNew(servers);
    return [
      Sec(
        key: ValueKey('wnList'),
        title: 'التحديثات',
        // «إضافة تحديث» hidden (owner 2026-12-16): every shop server update
        // already brings its own note. The sheet stays for later.
        end: showWhatsNewAdd
            ? Padding(
                padding: EdgeInsetsDirectional.only(start: 8),
                child: ActText('إضافة تحديث', onTap: _busy ? null : _add),
              )
            : null,
        children: [
          if (list.isEmpty) DRow(key: ValueKey('wnEmpty'), title: wnEmpty),
          for (final w in list)
            DRow(
              key: ValueKey('wnG_${w.version}'),
              title: w.title,
              dot: w.allOn ? HubColors.sage : HubColors.outline,
              sub: [
                w.version,
                wnAudience(w.audience),
                if (w.mixed) 'مفعّل في بعض المحلات',
                if (w.show.length < ok.length)
                  'موجود على ${w.show.length} من ${ok.length}',
              ].join(' · '),
              end: [
                MiniSwitch(
                  key: ValueKey('wnShow_${w.version}'),
                  label: w.title,
                  value: w.allOn,
                  onChanged: _busy ? null : (v) => _toggle(w, v),
                ),
              ],
            ),
        ],
      ),
      if (bad.isNotEmpty) _badSec(bad),
    ];
  }

  Widget _badSec(List<WnServer> bad) => Sec(
    key: ValueKey('wnBad'),
    title: 'محلات ما وصلنالها',
    children: [
      for (final s in bad)
        DRow(
          title: s.name,
          sub: s.missing ? wnNeedsUpdate : s.note,
          dot: HubColors.warn,
        ),
    ],
  );
}

/// «إضافة تحديث»: one of the published versions (no free typing, so no
/// made-up version reaches the shops), Arabic title and who sees it. Pops
/// (version, build, title, audience). The video stays the app's default.
class WnAddSheet extends StatefulWidget {
  const WnAddSheet({super.key, required this.versions});

  /// Published (version, build) pairs not in «شو الجديد» yet.
  final Future<List<(String, int)>> versions;
  @override
  State<WnAddSheet> createState() => _WnAddSheetState();
}

class _WnAddSheetState extends State<WnAddSheet> {
  final _title = TextEditingController();
  List<(String, int)>? _versions;
  (String, int)? _picked;
  String _audience = 'admins';
  String? _err;

  @override
  void initState() {
    super.initState();
    widget.versions.then(
      (v) {
        if (mounted) {
          setState(() {
            _versions = v;
            _picked = v.firstOrNull;
          });
        }
      },
      onError: (_) {
        if (mounted) setState(() => _versions = const []);
      },
    );
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save() {
    final p = _picked, t = _title.text.trim();
    final err = p == null
        ? 'اختر النسخة'
        : t.isEmpty
        ? 'اكتب العنوان'
        : null;
    if (err != null) return setState(() => _err = err);
    Navigator.pop(context, (p!.$1, p.$2, t, _audience));
  }

  Widget _label(String t) => Padding(
    padding: EdgeInsets.only(top: 12, bottom: 6),
    child: Text(t, style: mutedStyle),
  );

  Widget _picker(List<(String, int)> list) => Container(
    key: ValueKey('wnVersions'),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      border: Border.all(color: HubColors.edge),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        for (var i = 0; i < list.length; i++)
          Material(
            color: list[i] == _picked ? HubColors.card2 : Colors.transparent,
            child: InkWell(
              key: ValueKey('wnVer_${list[i].$1}'),
              onTap: () => setState(() => _picked = list[i]),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                decoration: BoxDecoration(
                  border: i == 0
                      ? null
                      : Border(top: BorderSide(color: HubColors.edge)),
                ),
                child: Row(
                  children: [
                    Icon(
                      list[i] == _picked
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 18,
                      color: list[i] == _picked
                          ? HubColors.sand
                          : HubColors.label,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        list[i].$1,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.start,
                        style: TextStyle(fontSize: 13.5, fontFeatures: tabular),
                      ),
                    ),
                    Text('بناء ${list[i].$2}', style: mutedStyle),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final list = _versions;
    final canAdd = list != null && list.isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          key: ValueKey('wnAddSheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'إضافة تحديث',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            Text('يبدأ متوقفاً، وتشغّله من المفتاح', style: mutedStyle),
            _label('النسخة'),
            if (list == null)
              Padding(
                padding: EdgeInsets.all(14),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (list.isEmpty)
              Text(
                wnNoNewVersion,
                key: ValueKey('wnNoVersion'),
                style: TextStyle(fontSize: 13.5),
              )
            else ...[
              _picker(list),
              _label('العنوان'),
              TextField(
                key: ValueKey('wnTitle'),
                controller: _title,
                decoration: ovalInput('ما الجديد في هذا الإصدار'),
              ),
              _label('من يراه'),
              SegBar(
                keyPrefix: 'wnAud',
                height: 30,
                options: wnAudiences,
                selected: _audience,
                onTap: (v) => setState(() => _audience = v),
              ),
            ],
            if (_err != null) ...[
              SizedBox(height: 10),
              Text(_err!, style: TextStyle(color: HubColors.danger)),
            ],
            SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinePill(
                    'إلغاء',
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                if (canAdd) ...[
                  SizedBox(width: 10),
                  Expanded(
                    child: FillPill(
                      'أضف',
                      key: ValueKey('wnAddSave'),
                      onPressed: _save,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
