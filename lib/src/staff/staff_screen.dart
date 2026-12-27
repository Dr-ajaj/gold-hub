import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../home_screen.dart' show hubWide;
import '../shell/ui.dart';
import '../shop_link.dart';
import '../theme.dart';
import '../widgets.dart';
import 'perms.dart';

/// Shop servers that know the employees' tickets.
const staffServerVersion = 186;

/// One person of the hub (a row of `developers`, from staff_list()).
class StaffPerson {
  StaffPerson({
    required this.email,
    this.name = '',
    this.admin = false,
    this.kind = 'custom',
    this.perms = const {},
    this.shops,
    this.paused = false,
    this.ready = false,
    this.lastIn,
  });
  factory StaffPerson.fromRow(Map<String, dynamic> r) => StaffPerson(
    email: '${r['email']}',
    name: '${r['name'] ?? ''}',
    admin: r['role'] == 'admin',
    kind: '${r['kind'] ?? 'custom'}',
    perms: {for (final p in r['perms'] as List? ?? const []) '$p'},
    shops: r['shops'] is List
        ? {for (final s in r['shops'] as List) '$s'}
        : null,
    paused: r['paused'] == true,
    ready: r['ready'] == true,
    lastIn: r['last_in'] as String?,
  );
  final String email;
  String name, kind;
  final bool admin, ready;
  Set<String> perms;

  /// Null = every shop, new ones too.
  Set<String>? shops;
  bool paused;
  final String? lastIn;

  String get title => name.isEmpty ? email : name;
}

String staffShopsAr(Set<String>? shops, List<HubShop> all) => shops == null
    ? 'كل المحلات'
    : shops.isEmpty
    ? 'بلا محلات'
    : shops.length > 2
    ? '${shops.length} محلات'
    : [
        for (final s in all)
          if (shops.contains(s.id)) s.name,
      ].join('، ');

/// «الموظفون وصلاحياتهم» (approved preview, 2026-12-26): the people, what
/// they did last, and a page for the buttons of each. Wide screens show that
/// page beside the list.
class StaffScreen extends StatefulWidget {
  const StaffScreen({
    super.key,
    this.hub,
    this.shops = const [],
    this.preview,
    this.open,
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;

  /// Sample answer of staff_list(): everything stays on the screen.
  final Map<String, dynamic>? preview;

  /// E-mail of the person to open at once (previews).
  final String? open;
  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List<StaffPerson>? _people;
  Set<String> _linked = {};
  List<Map<String, dynamic>> _recent = const [];
  String? _error;
  String? _linking;

  /// Wide screens: what is beside the list.
  StaffPerson? _beside;
  bool _adding = false;

  bool get _demo => widget.hub == null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _say(String t) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    }
  }

  Future<void> _load() async {
    try {
      final r =
          widget.preview ??
          (await widget.hub!.rpc('staff_list') as Map).cast<String, dynamic>();
      if (!mounted) return;
      setState(() {
        _people = [
          for (final p in r['people'] as List)
            StaffPerson.fromRow((p as Map).cast()),
        ];
        _linked = {for (final s in r['linked'] as List) '$s'};
        _recent = [
          for (final x in r['recent'] as List) (x as Map).cast(),
        ];
        _error = null;
        final keep = _beside?.email ?? widget.open;
        _beside = _people!
            .where((p) => !p.admin && p.email == keep)
            .firstOrNull;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = isMissingRpc(e)
              ? 'سيرفر القاعدة يحتاج التحديث v023'
              : 'تعذّر التحميل، حاول مرة أخرى',
        );
      }
    }
  }

  /// Gives a shop's server the secret that signs the employees' tickets.
  /// Null = done, else why not.
  Future<String?> _link(HubShop s) async {
    if (_demo) {
      _linked.add(s.id);
      return null;
    }
    final l = ShopLink(s, widget.hub!);
    try {
      if (!await l.restore()) {
        return 'افتح ${s.name} وادخل إلى سيرفره بكلمة سرك أولاً';
      }
      if ((await l.serverVersion() ?? 0) < staffServerVersion) {
        return 'سيرفر ${s.name} يحتاج التحديث $staffServerVersion';
      }
      await l.linkStaff();
      _linked.add(s.id);
      return null;
    } catch (e) {
      return shopError(e);
    }
  }

  Future<void> _linkTapped(HubShop s) async {
    if (blockedByReadOnly(context)) return;
    setState(() => _linking = s.id);
    final e = await _link(s);
    if (!mounted) return;
    setState(() => _linking = null);
    _say(e ?? 'رُبط ${s.name}');
  }

  Widget _editor(StaffPerson p, {required bool pane}) => StaffEditor(
    key: ValueKey('staff_${p.email}'),
    hub: widget.hub,
    shops: widget.shops,
    person: p,
    pane: pane,
    onChanged: () => setState(() {}),
    onRemoved: () => setState(() {
      _people!.remove(p);
      _beside = null;
    }),
  );

  Widget _adder({required bool pane}) => StaffAdd(
    hub: widget.hub,
    shops: widget.shops,
    pane: pane,
    taken: {for (final p in _people ?? const <StaffPerson>[]) p.email},
    onAdded: (p) async {
      setState(() {
        _people!.add(p);
        _adding = false;
        if (pane) _beside = p;
      });
      // The shops this person may open have to know the tickets.
      for (final s in widget.shops) {
        if (_linked.contains(s.id)) continue;
        if (p.shops == null || p.shops!.contains(s.id)) await _link(s);
      }
      if (mounted) setState(() {});
    },
  );

  void _open(Widget page) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => page)).then((_) => _load());

  List<Widget> _list(bool wide) {
    final people = _people;
    if (_error != null) return [Sec(children: [DRow(title: _error!)])];
    if (people == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(30),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    final names = {for (final s in widget.shops) s.id: s.name};
    return [
      Sec(
        key: const ValueKey('staffList'),
        children: [
          for (final p in people)
            if (p.admin)
              DRow(
                title: p.title,
                sub: 'كل الصلاحيات',
                end: const [EndNote('المدير')],
              )
            else
              ColoredBox(
                color: wide && _beside == p
                    ? HubColors.card2
                    : Colors.transparent,
                child: DRow(
                  key: ValueKey('person_${p.email}'),
                  title: p.title,
                  sub: [
                    staffKindAr(p.kind),
                    staffShopsAr(p.shops, widget.shops),
                    if (p.paused)
                      'موقوف'
                    else if (!p.ready || p.lastIn == null)
                      'لم يدخل بعد'
                    else
                      'آخر دخول ${seenAt(p.lastIn)}',
                  ].join(' · '),
                  onTap: () => _edit(p, wide),
                  end: [ActText('تعديل', onTap: () => _edit(p, wide))],
                ),
              ),
          if (people.every((p) => p.admin))
            const DRow(title: 'لا يوجد موظفون بعد'),
        ],
      ),
      FilledButton(
        key: const ValueKey('addStaff'),
        onPressed: () => wide
            ? setState(() => (_adding = true, _beside = null))
            : _open(_adder(pane: false)),
        child: const Text('إضافة موظف'),
      ),
      const SizedBox(height: 14),
      Sec(
        title: 'آخر ما فعله الموظفون',
        children: [
          if (_recent.isEmpty) const DRow(title: 'لا شيء بعد'),
          for (final r in _recent)
            DRow(
              title: staffActionAr(r['action']),
              sub: [
                '${r['name'] ?? ''}'.isEmpty ? '${r['email']}' : '${r['name']}',
                if (r['shop_id'] != null) names[r['shop_id']] ?? r['shop_id'],
              ].join(' · '),
              end: [EndNote(seenAt(r['at']))],
            ),
        ],
      ),
      Sec(
        key: const ValueKey('staffShops'),
        title: 'المحلات المتاحة للموظفين',
        children: [
          for (final s in widget.shops)
            DRow(
              title: s.name,
              sub: _linked.contains(s.id)
                  ? null
                  : 'لا يفتح الموظف سيرفره قبل الربط',
              dot: _linked.contains(s.id) ? HubColors.sage : HubColors.outline,
              end: [
                if (_linked.contains(s.id))
                  const EndNote('مربوط')
                else
                  ActText(
                    _linking == s.id ? 'جارٍ الربط…' : 'ربط',
                    key: ValueKey('link_${s.id}'),
                    onTap: _linking == null ? () => _linkTapped(s) : null,
                  ),
              ],
            ),
        ],
      ),
    ];
  }

  void _edit(StaffPerson p, bool wide) => wide
      ? setState(() => (_beside = p, _adding = false))
      : _open(_editor(p, pane: false));

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: HubColors.bg,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = hubWide(context, box.maxWidth) && box.maxWidth >= 760;
          final list = ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
            children: [
              PageHead(
                'الموظفون',
                meta: 'لكل موظف كبساته، وما سواها يرفضه السيرفر',
                leading: Navigator.canPop(context)
                    ? BackCircle(onTap: () => Navigator.maybePop(context))
                    : null,
              ),
              ..._list(wide),
            ],
          );
          if (!wide) return list;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: box.maxWidth >= 1000 ? 380 : 330, child: list),
              VerticalDivider(width: 1, thickness: .5, color: HubColors.edge),
              Expanded(
                child: _adding
                    ? _adder(pane: true)
                    : _beside == null
                    ? Center(
                        child: Text('اختر موظفاً', style: mutedStyle),
                      )
                    : _editor(_beside!, pane: true),
              ),
            ],
          );
        },
      ),
    ),
  );
}

// ================================================================ his buttons

/// Two pills a line, as in the preview.
class _Pills extends StatelessWidget {
  const _Pills({
    required this.options,
    required this.selected,
    required this.onTap,
    required this.keyPrefix,
  });
  final List<(String, String)> options;
  final String selected, keyPrefix;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: LayoutBuilder(
      builder: (context, box) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (k, title) in options)
            SizedBox(
              width: (box.maxWidth - 8) / 2,
              child: k == selected
                  ? FillPill(
                      title,
                      key: ValueKey('${keyPrefix}_$k'),
                      small: true,
                      onPressed: () {},
                    )
                  : OutlinePill(
                      title,
                      key: ValueKey('${keyPrefix}_$k'),
                      small: true,
                      onPressed: () => onTap(k),
                    ),
            ),
        ],
      ),
    ),
  );
}

class _ShopsPicker extends StatelessWidget {
  const _ShopsPicker({
    required this.shops,
    required this.value,
    required this.onChanged,
  });
  final List<HubShop> shops;
  final Set<String>? value;
  final ValueChanged<Set<String>?> onChanged;

  @override
  Widget build(BuildContext context) => Sec(
    title: 'المحلات',
    children: [
      _Pills(
        keyPrefix: 'staffShops',
        options: const [('all', 'كل المحلات'), ('some', 'محلات محددة')],
        selected: value == null ? 'all' : 'some',
        onTap: (k) => onChanged(k == 'all' ? null : const {}),
      ),
      if (value case final chosen?)
        for (final s in shops)
          DRow(
            title: s.name,
            end: [
              MiniSwitch(
                key: ValueKey('staffShop_${s.id}'),
                label: s.name,
                value: chosen.contains(s.id),
                onChanged: (on) => onChanged(
                  on ? {...chosen, s.id} : ({...chosen}..remove(s.id)),
                ),
              ),
            ],
          ),
    ],
  );
}

/// The page around [StaffAdd] and [StaffEditor]; no back button beside the
/// list.
Widget _page(
  BuildContext context,
  String title,
  String meta,
  bool pane,
  List<Widget> children,
) => Scaffold(
  backgroundColor: HubColors.bg,
  body: SafeArea(
    child: Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            PageHead(
              title,
              meta: meta,
              leading: pane
                  ? null
                  : BackCircle(onTap: () => Navigator.maybePop(context)),
            ),
            ...children,
          ],
        ),
      ),
    ),
  ),
);

/// The buttons of one person. Every tap is saved at once.
class StaffEditor extends StatefulWidget {
  const StaffEditor({
    super.key,
    required this.hub,
    required this.shops,
    required this.person,
    this.pane = false,
    required this.onChanged,
    required this.onRemoved,
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final StaffPerson person;
  final bool pane;
  final VoidCallback onChanged, onRemoved;
  @override
  State<StaffEditor> createState() => _StaffEditorState();
}

class _StaffEditorState extends State<StaffEditor> {
  StaffPerson get p => widget.person;
  bool _busy = false;

  void _say(String t) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    }
  }

  /// Shows the change, saves it, and takes it back when the server says no.
  Future<void> _save(void Function() change) async {
    if (blockedByReadOnly(context)) return;
    final was = (p.name, p.kind, p.perms, p.shops, p.paused);
    setState(change);
    widget.onChanged();
    if (widget.hub == null) return;
    setState(() => _busy = true);
    try {
      await widget.hub!
          .from('developers')
          .update({
            'name': p.name,
            'kind': p.kind,
            'perms': p.perms.toList(),
            'shops': p.shops?.toList(),
            'paused': p.paused,
          })
          .eq('email', p.email)
          .eq('role', 'support')
          .select()
          .single();
    } catch (_) {
      p.name = was.$1;
      p.kind = was.$2;
      p.perms = was.$3;
      p.shops = was.$4;
      p.paused = was.$5;
      _say('لم يُحفظ، حاول مرة أخرى');
      widget.onChanged();
    }
    if (mounted) setState(() => _busy = false);
  }

  void _toggle(String key, bool on) => _save(() {
    p.perms = staffToggle(p.perms, key, on);
    p.kind = staffKindOf(p.perms);
  });

  Future<void> _kind(String kind) async {
    final set = staffKinds.firstWhere((k) => k.$1 == kind).$3;
    if (kind == 'custom') return _save(() => p.kind = kind);
    if (p.kind == 'custom' &&
        p.perms.isNotEmpty &&
        !await confirmDialog(
          context,
          staffKindAr(kind),
          'تحلّ كبسات «${staffKindAr(kind)}» محل الكبسات التي اخترتها.',
        )) {
      return;
    }
    await _save(() => (p.kind = kind, p.perms = {...set}));
  }

  Future<void> _rename() async {
    final c = TextEditingController(text: p.name);
    final name = await showDialog<String>(
      context: context,
      builder: (c2) => AlertDialog(
        title: const Text('الاسم', style: TextStyle(fontSize: 16)),
        content: TextField(controller: c, autofocus: true, maxLength: 60),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c2),
            child: const Text('إلغاء'),
          ),
          FillPill(
            'حفظ',
            small: true,
            onPressed: () => Navigator.pop(c2, c.text.trim()),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) await _save(() => p.name = name);
  }

  Future<void> _remove() async {
    if (blockedByReadOnly(context)) return;
    if (!await confirmDialog(
      context,
      'إزالة ${p.title}؟',
      'لا يعود يستطيع دخول القاعدة ولا سيرفر أي محل.',
    )) {
      return;
    }
    try {
      if (widget.hub != null) {
        await widget.hub!
            .from('developers')
            .delete()
            .eq('email', p.email)
            .eq('role', 'support');
        await widget.hub!.from('audit_log').insert({
          'action': 'remove_support',
          'detail': {'email': p.email},
        });
      }
      widget.onRemoved();
      if (!widget.pane && mounted) Navigator.of(context).pop();
    } catch (_) {
      _say('لم يُزل، حاول مرة أخرى');
    }
  }

  Widget _row(Perm b) => DRow(
    title: b.title,
    sub: b.sub,
    end: [
      MiniSwitch(
        key: ValueKey('perm_${b.key}'),
        label: b.title,
        value: p.perms.contains(b.key),
        onChanged: _busy ? null : (v) => _toggle(b.key, v),
      ),
    ],
  );

  String _count(List<Perm> list) =>
      '${list.where((b) => p.perms.contains(b.key)).length} من ${list.length}';

  Widget _group((String, List<Perm>) g) => Sec(
    title: g.$1,
    end: EndNote(_count(g.$2)),
    children: [for (final b in g.$2) _row(b)],
  );

  Widget _folds(Iterable<(String, List<Perm>)> groups) => Sec(
    children: [
      for (final g in groups)
        Fold(
          key: ValueKey('group_${g.$1}'),
          title: g.$1,
          note: _count(g.$2),
          child: Column(
            children: [
              for (final (i, b) in g.$2.indexed) ...[
                if (i > 0) Divider(height: 1, color: HubColors.edge),
                _row(b),
              ],
            ],
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final kind = Sec(
      title: 'نوع العمل',
      children: [
        _Pills(
          keyPrefix: 'staffKind',
          options: [for (final k in staffKinds) (k.$1, k.$2)],
          selected: p.kind,
          onTap: _busy ? (_) {} : _kind,
        ),
      ],
    );
    final shops = _ShopsPicker(
      shops: widget.shops,
      value: p.shops,
      onChanged: (v) => _busy ? null : _save(() => p.shops = v),
    );
    final account = Sec(
      children: [
        DRow(
          title: 'الاسم',
          sub: p.name,
          end: [ActText('تعديل', onTap: _rename)],
        ),
        DRow(
          title: 'رمز دخول',
          sub: p.ready
              ? 'إذا نسي كلمة سره'
              : 'يختار به كلمة سره أول مرة',
          end: [
            ActText(
              'أنشئ رمزاً',
              key: const ValueKey('staffCode'),
              onTap: () => showStaffCode(context, widget.hub, p),
            ),
          ],
        ),
        DRow(
          title: 'إيقاف الموظف مؤقتاً',
          end: [
            MiniSwitch(
              key: const ValueKey('staffPaused'),
              label: 'إيقاف الموظف',
              value: p.paused,
              onChanged: _busy ? null : (v) => _save(() => p.paused = v),
            ),
          ],
        ),
        DRow(
          title: 'إزالة الموظف',
          end: [
            ActText(
              'إزالة',
              key: const ValueKey('staffRemove'),
              color: HubColors.danger,
              onTap: _remove,
            ),
          ],
        ),
      ],
    );
    return _page(
      context,
      p.title,
      '${p.email} · ${staffKindAr(p.kind)} · ${staffShopsAr(p.shops, widget.shops)}',
      widget.pane,
      [
        LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth < 640) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  kind,
                  shops,
                  for (final g in staffGroups.take(2)) _group(g),
                  _folds(staffGroups.skip(2)),
                  account,
                ],
              );
            }
            Widget col(List<Widget> c) => Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: c,
              ),
            );
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                col([
                  kind,
                  for (final g in staffGroups.take(2)) _group(g),
                ]),
                const SizedBox(width: 14),
                col([shops, _folds(staffGroups.skip(2)), account]),
              ],
            );
          },
        ),
      ],
    );
  }
}

// ================================================================ a new one

class StaffAdd extends StatefulWidget {
  const StaffAdd({
    super.key,
    required this.hub,
    required this.shops,
    required this.onAdded,
    this.pane = false,
    this.taken = const {},
  });
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final bool pane;

  /// E-mails that are here already.
  final Set<String> taken;
  final Future<void> Function(StaffPerson p) onAdded;
  @override
  State<StaffAdd> createState() => _StaffAddState();
}

class _StaffAddState extends State<StaffAdd> {
  final _name = TextEditingController(), _email = TextEditingController();
  String _kind = 'support';
  Set<String>? _shops;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final email = _email.text.trim().toLowerCase(), name = _name.text.trim();
    final wrong = name.isEmpty
        ? 'اكتب اسمه'
        : !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
        ? 'اكتب بريداً صحيحاً'
        : widget.taken.contains(email)
        ? 'هذا البريد مضاف من قبل'
        : _shops?.isEmpty == true
        ? 'اختر محلاً واحداً على الأقل'
        : null;
    if (wrong != null) return setState(() => _error = wrong);
    if (blockedByReadOnly(context)) return;
    final p = StaffPerson(
      email: email,
      name: name,
      kind: _kind,
      perms: {...staffKinds.firstWhere((k) => k.$1 == _kind).$3},
      shops: _shops,
    );
    setState(() => (_busy = true, _error = null));
    try {
      if (widget.hub != null) {
        await widget.hub!.from('developers').insert({
          'email': email,
          'name': name,
          'role': 'support',
          'kind': p.kind,
          'perms': p.perms.toList(),
          'shops': p.shops?.toList(),
        });
        await widget.hub!.from('audit_log').insert({
          'action': 'add_support',
          'detail': {'email': email},
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e is PostgrestException && e.code == '23505'
              ? 'هذا البريد مضاف من قبل'
              : 'لم يُضف، حاول مرة أخرى';
        });
      }
      return;
    }
    if (!mounted) return;
    await showStaffCode(context, widget.hub, p);
    if (!mounted) return;
    final nav = Navigator.of(context);
    final done = widget.onAdded(p);
    if (!widget.pane) nav.pop();
    await done;
  }

  Widget _field(String title, TextEditingController c, {bool ltr = false}) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: TextField(
          key: ValueKey('staffField_$title'),
          controller: c,
          textDirection: ltr ? TextDirection.ltr : null,
          keyboardType: ltr ? TextInputType.emailAddress : null,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(labelText: title),
        ),
      );

  @override
  Widget build(BuildContext context) => _page(
    context,
    'موظف جديد',
    'يعطيك رمزاً ترسله له، وبه يختار كلمة سره بنفسه',
    widget.pane,
    [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Sec(
              children: [
                Column(
                  children: [
                    _field('الاسم', _name),
                    _field('البريد', _email, ltr: true),
                    const SizedBox(height: 12),
                  ],
                ),
              ],
            ),
            Sec(
              title: 'نوع العمل',
              children: [
                _Pills(
                  keyPrefix: 'staffKind',
                  options: [for (final k in staffKinds) (k.$1, k.$2)],
                  selected: _kind,
                  onTap: (k) => setState(() => _kind = k),
                ),
                DRow(
                  title: switch (_kind) {
                    'support' => 'المحادثات والرد، حالة المحل، الملاحظات',
                    'tech' =>
                      'فوق الدعم: طلبات الدخول والأجهزة والأعطال والنسخ',
                    'accounts' => 'الدفعات والأسعار والعقود، بلا محادثات',
                    _ => 'كلها مطفأة، وتفتح ما تريده بعد الإضافة',
                  },
                  titleStyle: mutedStyle,
                ),
              ],
            ),
            _ShopsPicker(
              shops: widget.shops,
              value: _shops,
              onChanged: (v) => setState(() => _shops = v),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _error!,
                  style: TextStyle(color: HubColors.danger, fontSize: 13),
                ),
              ),
            FilledButton(
              key: const ValueKey('saveStaff'),
              onPressed: _busy ? null : _add,
              child: Text(_busy ? 'جارٍ الإضافة…' : 'إضافة الموظف'),
            ),
          ],
        ),
      ),
    ],
  );
}

// ================================================================ his code

/// What the employee gets, ready to send.
String staffInvite(StaffPerson p, String code) =>
    'أهلاً ${p.title}،\n'
    'افتح ${siteBase}app/ واضغط «أول دخول»، ثم اكتب:\n'
    'البريد: ${p.email}\n'
    'الرمز: $code\n'
    'وبعدها تختار كلمة سرك بنفسك. الرمز لمرة واحدة ولوقت قصير.';

/// Makes a one-time sign-in code for [p] and shows it once; it is not kept.
Future<void> showStaffCode(
  BuildContext context,
  SupabaseClient? hub,
  StaffPerson p,
) async {
  if (blockedByReadOnly(context)) return;
  String? code;
  if (hub == null) {
    code = '482 913'.replaceAll(' ', '');
  } else {
    try {
      final r = await hub.functions.invoke(
        'staff-login',
        body: {'email': p.email},
      );
      code = (r.data as Map?)?['code'] as String?;
    } catch (_) {}
  }
  if (!context.mounted) return;
  if (code == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('لم يُنشأ الرمز، حاول بعد قليل')),
    );
    return;
  }
  final text = staffInvite(p, code);
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      key: const ValueKey('staffCodeDialog'),
      title: Text('رمز دخول ${p.title}', style: const TextStyle(fontSize: 16)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectableText(
            code!,
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontSize: 30,
              letterSpacing: 4,
              fontWeight: FontWeight.w600,
              color: HubColors.sand,
              fontFeatures: tabular,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'أرسله له الآن مع رابط القاعدة. يعمل مرة واحدة ولوقت قصير، وتستطيع إنشاء غيره متى شئت.',
            textAlign: TextAlign.center,
            style: mutedStyle,
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        OutlinePill(
          'نسخ الرسالة',
          key: const ValueKey('copyInvite'),
          small: true,
          onPressed: () => Clipboard.setData(ClipboardData(text: text)),
        ),
        FillPill(
          'إرسال بواتساب',
          small: true,
          onPressed: () => launchUrl(
            Uri.https('wa.me', '/', {'text': text}),
            mode: LaunchMode.externalApplication,
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('تم'),
        ),
      ],
    ),
  );
}
