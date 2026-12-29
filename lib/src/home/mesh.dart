import 'package:material_ui/material_ui.dart';

import '../shell/overview.dart' show agoAr;
import '../shell/ui.dart';
import '../theme.dart';

/// «شبكة النداء الآلي» (gold-hub `supabase/mesh/mesh_ping.sql`): every gold
/// server calls the others every 3 hours. Each server answers
/// `public.mesh_status()` with one row per peer, for the developer only.
/// Read only: this view never changes anything on a server.

/// The shop servers that take part in the mesh (rows of the hub's `shops`).
const meshShopIds = ['saudi_base', 'dar_dahab'];

enum MeshState { ok, noAnswer, paused, unmeasured }

class MeshPeer {
  const MeshPeer(
    this.name, {
    this.status,
    this.lastOk,
    this.lastCall,
    this.paused = false,
  });
  final String name;

  /// Last HTTP answer: 2xx ok, 0 = no answer / timeout, 540 = paused.
  final int? status;
  final DateTime? lastOk, lastCall;
  final bool paused;

  MeshState get state {
    final s = status;
    if (paused || s == 540) return MeshState.paused;
    if (s == null) return MeshState.unmeasured;
    if (s >= 200 && s < 300) return MeshState.ok;
    return MeshState.noAnswer;
  }
}

/// `mesh_status()` rows → peers. Null when the answer is not a list of rows
/// (old server, error), empty when the server has no peers to show.
List<MeshPeer>? parseMesh(Object? rows) {
  if (rows is! List) return null;
  final out = <MeshPeer>[];
  for (final r in rows) {
    if (r is! Map || r['peer'] == null) return null;
    DateTime? t(Object? v) => v == null ? null : DateTime.tryParse('$v');
    final s = r['status'];
    out.add(
      MeshPeer(
        '${r['peer']}',
        status: s is num ? s.toInt() : int.tryParse('${s ?? ''}'),
        lastOk: t(r['last_ok']),
        lastCall: t(r['last_call']),
        paused: r['paused'] == true,
      ),
    );
  }
  return out;
}

/// The Arabic name of a peer as written in `mesh_peers.name` («hub»,
/// «gold-saudi», «dar-dahab»…); [shopNames] by shop id wins when known.
String meshPeerName(String raw, [Map<String, String> shopNames = const {}]) {
  final k = raw.trim().toLowerCase().replaceAll('_', '-');
  return switch (k) {
    'hub' || 'gold-hub' => 'القاعدة',
    'gold-saudi' ||
    'saudi-base' ||
    'saudi' => shopNames['saudi_base'] ?? 'سيرفر السعودية التجريبي',
    'dar-dahab' || 'dardahab' => shopNames['dar_dahab'] ?? 'دار دهب',
    _ => shopNames[raw] ?? raw,
  };
}

/// One server of the mesh: its name here and how to read its `mesh_status`.
/// [fetch] returns null when the server has no `mesh_status` or the call
/// failed.
class MeshSource {
  const MeshSource(this.id, this.title, this.fetch);
  final String id, title;
  final Future<List<MeshPeer>?> Function() fetch;
}

Color meshColor(MeshState s) => switch (s) {
  MeshState.ok => HubColors.sage,
  MeshState.noAnswer => HubColors.warn,
  MeshState.paused => HubColors.danger,
  MeshState.unmeasured => HubColors.outline,
};

String meshWord(MeshPeer p) => switch (p.state) {
  MeshState.ok => 'يرد',
  MeshState.noAnswer => p.status == 0 ? 'لا يرد' : 'فشل (${p.status})',
  MeshState.paused => 'نائم',
  MeshState.unmeasured => 'لم يُقَس',
};

/// The worst state among [peers] (paused > no answer > unmeasured > ok).
MeshState meshWorst(List<MeshPeer> peers) {
  const order = [
    MeshState.paused,
    MeshState.noAnswer,
    MeshState.unmeasured,
    MeshState.ok,
  ];
  for (final s in order) {
    if (peers.any((p) => p.state == s)) return s;
  }
  return MeshState.unmeasured;
}

const meshMissing = 'لا تتوفر بيانات الشبكة لهذا السيرفر';
const meshPausedWarning =
    'سيرفر نائم: يُعاد تشغيله من لوحة Supabase بزر Resume';

/// «شبكة النداء»: collapsed until opened; then one call to each server
/// (again only on «تحديث»). Each server is one row; tapping it shows whom
/// it calls and the answer.
class MeshSection extends StatefulWidget {
  const MeshSection({
    super.key,
    required this.sources,
    this.shopNames = const {},
    this.initiallyOpen = false,
    this.expandAll = false,
    this.clock,
  });
  final List<MeshSource> sources;
  final Map<String, String> shopNames;
  final bool initiallyOpen;

  /// Every server shows its peers (previews).
  final bool expandAll;
  final DateTime Function()? clock;

  @override
  State<MeshSection> createState() => _MeshSectionState();
}

class _MeshSectionState extends State<MeshSection> {
  bool _open = false, _loading = false;
  Map<String, List<MeshPeer>?>? _data;
  final _expanded = <String>{};

  @override
  void initState() {
    super.initState();
    if (widget.expandAll) _expanded.addAll(widget.sources.map((s) => s.id));
    if (widget.initiallyOpen) {
      _open = true;
      _load();
    }
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    final got = await Future.wait([
      for (final s in widget.sources)
        () async {
          try {
            return await s.fetch();
          } catch (_) {
            return null;
          }
        }(),
    ]);
    if (!mounted) return;
    setState(() {
      _data = {for (final (i, s) in widget.sources.indexed) s.id: got[i]};
      _loading = false;
    });
  }

  void _toggle() {
    setState(() => _open = !_open);
    if (_open && _data == null) _load();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock?.call() ?? DateTime.now();
    final data = _data;
    final all = [for (final v in (data ?? const {}).values) ...?v];
    final asleep = {
      for (final p in all)
        if (p.state == MeshState.paused) meshPeerName(p.name, widget.shopNames),
    };
    final summary = data == null
        ? null
        : asleep.isNotEmpty
        ? 'سيرفر نائم'
        : all.any((p) => p.state == MeshState.noAnswer)
        ? 'في سيرفر لا يرد'
        : all.isEmpty
        ? null
        : 'كلها ترد';
    return Sec(
      key: const ValueKey('mesh'),
      title: 'شبكة النداء',
      note: _open ? summary : null,
      end: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_open) ...[
            SizedBox(width: 8),
            _loading
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: HubColors.label,
                    ),
                  )
                : ActText(
                    'تحديث',
                    key: const ValueKey('mesh_refresh'),
                    onTap: _load,
                  ),
          ],
          SizedBox(width: 8),
          ActText(
            _open ? 'إخفاء' : 'عرض',
            key: const ValueKey('mesh_toggle'),
            onTap: _toggle,
          ),
        ],
      ),
      children: [
        if (_open && data != null) ...[
          if (asleep.isNotEmpty)
            ColoredBox(
              color: HubColors.danger.withValues(alpha: .14),
              child: DRow(
                key: const ValueKey('mesh_paused'),
                dot: HubColors.danger,
                title: meshPausedWarning,
                sub: asleep.join('، '),
                subColor: HubColors.danger,
              ),
            ),
          for (final s in widget.sources) ..._server(s, data[s.id], now),
        ],
      ],
    );
  }

  List<Widget> _server(MeshSource s, List<MeshPeer>? peers, DateTime now) {
    if (peers == null || peers.isEmpty) {
      return [
        DRow(
          key: ValueKey('mesh_${s.id}'),
          dot: HubColors.outline,
          title: s.title,
          sub: meshMissing,
        ),
      ];
    }
    final open = _expanded.contains(s.id);
    final worst = meshWorst(peers);
    final good = peers.where((p) => p.state == MeshState.ok).length;
    return [
      DRow(
        key: ValueKey('mesh_${s.id}'),
        dot: meshColor(worst),
        title: s.title,
        sub: 'ينادي ${peers.length} · يرد منهم $good',
        onTap: () =>
            setState(() => open ? _expanded.remove(s.id) : _expanded.add(s.id)),
        end: [
          Icon(
            open ? Icons.expand_less : Icons.expand_more,
            size: 18,
            color: HubColors.label,
          ),
        ],
      ),
      if (open)
        for (final p in peers)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 18),
            child: DRow(
              key: ValueKey('mesh_${s.id}_${p.name}'),
              dot: meshColor(p.state),
              title: meshPeerName(p.name, widget.shopNames),
              sub: p.lastOk == null
                  ? (p.lastCall == null ? 'لم يبدأ القياس بعد' : 'لم يرد بعد')
                  : 'آخر رد: ${seenAt(p.lastOk!.toIso8601String(), now)} (${agoAr(p.lastOk, now)})',
              end: [
                EndNote(
                  meshWord(p),
                  color: p.state == MeshState.paused ? HubColors.danger : null,
                ),
              ],
            ),
          ),
    ];
  }
}
