import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alerts.dart' show latestShopBuild;
import 'preview_data.dart';
import 'shop/extra_tabs.dart';
import 'shop/members_tab.dart';
import 'shop/shop_ui.dart';
import 'shop_link.dart';
import 'shop_tools_tab.dart';
import 'theme.dart';
import 'tool_screens_2.dart' show askForm;
import 'widgets.dart';

/// One shop: connect to its server as the developer, then the tabs of the
/// approved panel (2026-12-15): الترخيص، الأدوات، الأعضاء، التواجد،
/// الأحداث، الصيانة والنسخة، النسخ الاحتياطي، ملاحظات الدعم.
/// Keep indexes 0 = الترخيص and 1 = الأدوات (`initialTab`).
/// Tab labels of the shop page, in order (0 = الترخيص, 1 = الأدوات).
const shopTabLabels = [
  'الترخيص',
  'الأدوات',
  'الأعضاء',
  'التواجد',
  'الأحداث',
  'الصيانة والنسخة',
  'النسخ الاحتياطي',
  'ملاحظات الدعم',
];

class ShopScreen extends StatefulWidget {
  ShopScreen({
    super.key,
    required this.shop,
    required this.hub,
    this.initialTab = 0,
    this.onDeleted,
  });
  final HubShop shop;

  /// Called after «احذف المحل» removed this shop from the hub.
  final VoidCallback? onDeleted;
  final SupabaseClient? hub;
  final int initialTab;

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  ShopLink? _link;
  bool _ready = false, _connected = false, _busy = false;
  late int _tab = widget.initialTab;
  final _pass = TextEditingController();
  String? _error;

  // loaded data
  Map<String, dynamic>? _lic;
  List<Map<String, dynamic>> _members = const [],
      _presence = const [],
      _events = const [];

  // «الأدوات»: tool switches (v145), plan and update type.
  Map<String, dynamic>? _features;
  String? _featuresError;
  int? _minBuild;
  int _latestBuild = 0;

  bool get _preview => widget.hub == null;
  String get _shopId => (_lic?['shop_id'] as String?) ?? widget.shop.id;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (_preview) {
      _lic = previewLicense;
      _members = previewMembers;
      _presence = previewPresence;
      _events = previewEvents;
      _features = previewFeatures;
      _minBuild = 30;
      _latestBuild = 31;
      setState(() => _ready = _connected = true);
      return;
    }
    _link = ShopLink(widget.shop, widget.hub!);
    final ok = await _link!.restore();
    if (ok) await _reload();
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _reload() async {
    final l = _link;
    if (l == null) return;
    setState(() => _busy = true);
    try {
      _lic = await l.license();
      _members = await l.members(_shopId);
      _presence = await l.presence();
      _events = await l.authEvents();
      _connected = true;
      _error = null;
    } catch (e) {
      _error = shopError(e);
    }
    if (_connected) await _reloadTools(l);
    if (mounted) setState(() => _busy = false);
  }

  /// Tools, plan and update type load on their own: an older shop server
  /// without the tool switches still shows the other tabs.
  Future<void> _reloadTools(ShopLink l) async {
    final r = await Future.wait<Object?>([
      l.features(_shopId).then<Object?>((v) => v, onError: (Object e) => e),
      l.appConfig(),
      latestShopBuild(widget.shop.id),
    ]);
    if (r[0] is Map) {
      _features = (r[0] as Map).cast<String, dynamic>();
      _featuresError = null;
    } else {
      _features = null;
      _featuresError = 'مفاتيح الأدوات مو مركّبة عسيرفر هالمحل لسا.';
    }
    final cfg = r[1] as Map<String, dynamic>?;
    _minBuild = cfg == null ? null : (cfg['min_build'] as num?)?.toInt() ?? 0;
    _latestBuild = r[2] as int;
  }

  Future<void> _connect() async {
    final email = widget.hub?.auth.currentUser?.email ?? '';
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await _link!.connect(email, _pass.text);
    _pass.clear();
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    await _reload();
  }

  /// Runs a write, then reloads. Shows the server's answer on failure.
  Future<void> _write(Future<void> Function(ShopLink l) f, String done) async {
    final l = _link;
    if (l == null) return;
    setState(() => _busy = true);
    try {
      await f(l);
      await _reload();
      _toast(done);
    } catch (e) {
      setState(() => _busy = false);
      _toast(shopError(e));
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(m), backgroundColor: HubColors.line));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: !_ready
            ? Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 1040),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(),
                      Expanded(child: _connected ? _body() : _connectPanel()),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  // ---------- header ----------
  /// (label, color, filled) of the shop's license state.
  (String, Color, bool) _status() {
    if (!_connected) return ('مو متصل', HubColors.outline, false);
    final l = _lic ?? const {};
    if (l['active'] == false) return ('ملغى', HubColors.danger, true);
    if (l['paused'] == true) return ('موقوف', HubColors.danger, true);
    final until = DateTime.tryParse('${l['until'] ?? ''}');
    if (l['type'] == 'until' && until != null) {
      final days = until.difference(DateTime.now()).inDays;
      if (days < 0) return ('خلص', HubColors.danger, true);
      if (days <= 14) return ('قرّب يخلص', HubColors.danger, false);
    }
    return ('فعّال', HubColors.sage, true);
  }

  String _subLine() {
    final s = widget.shop, l = _lic ?? const {};
    final plan = _features?['plan'] as String?;
    final planAr = ShopToolsTab.plans
        .where((p) => p.$1 == plan)
        .map((p) => p.$2)
        .firstOrNull;
    final until = l['until'] as String?;
    return [
      if (s.city.isNotEmpty) s.city,
      if (s.country.isNotEmpty) s.country,
      if (planAr != null) 'خطة $planAr',
      if (_connected)
        l['type'] == 'until' && until != null ? 'لحد $until' : 'دائم',
      if (s.pilot) 'محل تجربة',
    ].join(' · ');
  }

  Widget _header() {
    final (label, color, filled) = _status();
    final sub = _subLine();
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              OutlinePill(
                'رجوع للمحلات',
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              Spacer(),
              if (_connected && !_preview) ...[
                IconButton(
                  tooltip: 'تحديث',
                  icon: Icon(Icons.refresh),
                  onPressed: _busy ? null : _reload,
                ),
                IconButton(
                  tooltip: 'قطع الاتصال',
                  icon: Icon(Icons.link_off),
                  onPressed: () async {
                    await _link?.disconnect();
                    setState(() => _connected = false);
                  },
                ),
              ],
            ],
          ),
          SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                widget.shop.name,
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
              ),
              PillTag(label, color: color, filled: filled),
            ],
          ),
          if (sub.isNotEmpty) ...[
            SizedBox(height: 4),
            Text(sub, style: TextStyle(color: HubColors.label, fontSize: 14)),
          ],
        ],
      ),
    );
  }

  Widget _connectPanel() => ListView(
    padding: EdgeInsets.all(20),
    children: [
      Panel(
        padding: EdgeInsets.all(26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'الاتصال بسيرفر المحل',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 8),
            Text(
              'بإيميل المطوّر نفسه. اكتب كلمة سرك بهالمحل.',
              style: TextStyle(color: HubColors.label),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 20),
            TextField(
              controller: _pass,
              obscureText: true,
              textDirection: TextDirection.ltr,
              onSubmitted: (_) => _connect(),
              decoration: InputDecoration(
                hintText: 'كلمة السر',
                hintTextDirection: TextDirection.rtl,
                prefixIcon: Icon(Icons.lock_outline),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: HubColors.outline, width: 1.4),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: HubColors.outline, width: 1.4),
                ),
              ),
            ),
            if (_error != null) ...[
              SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: HubColors.danger),
                textAlign: TextAlign.center,
              ),
            ],
            SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _connect,
              child: Text('اتصال'),
            ),
          ],
        ),
      ),
      SizedBox(height: 24),
      Center(
        child: OutlinePill(
          'احذف المحل من القاعدة',
          danger: true,
          onPressed: _busy ? null : _deleteShop,
        ),
      ),
    ],
  );

  /// Removes the shop from the hub only (its own server is not touched).
  /// The developer types the shop id to confirm.
  Future<void> _deleteShop() async {
    if (blockedByReadOnly(context)) return;
    final s = widget.shop;
    final v = await askForm(context, 'حذف «${s.name}» من القاعدة', [
      'اكتب: ${s.id}',
    ]);
    if (v == null || !mounted) return;
    if (v[0].trim() != s.id) {
      setState(() => _error = 'الاسم مو مطابق، ما انحذف شي');
      return;
    }
    final ok = await confirmDialog(
      context,
      'حذف «${s.name}»',
      'بينشال المحل وكل سجلاته من القاعدة بس. سيرفر المحل وبياناته ما بيتأثروا.',
    );
    if (!ok || widget.hub == null) return;
    setState(() => _busy = true);
    try {
      await widget.hub!.from('shops').delete().eq('id', s.id);
      widget.onDeleted?.call();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _body() => Column(
    children: [
      Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: PillTabs(
          labels: shopTabLabels,
          index: _tab,
          onTap: (i) => setState(() => _tab = i),
        ),
      ),
      if (_busy) LinearProgressIndicator(minHeight: 2),
      if (_error != null)
        Padding(
          padding: EdgeInsets.all(8),
          child: Text(_error!, style: TextStyle(color: HubColors.danger)),
        ),
      Expanded(
        child: [
          _licenseTab,
          _toolsTab,
          _membersTab,
          _presenceTab,
          _eventsTab,
          _devTab,
          _backupsTab,
          _notesTab,
        ][_tab.clamp(0, shopTabLabels.length - 1)](),
      ),
    ],
  );

  // ---------- maintenance, backups, notes ----------
  Widget _devTab() => ShopDevTab(
    shop: widget.shop,
    hub: widget.hub,
    link: _link,
    shopId: _shopId,
    minBuild: _minBuild,
    latestBuild: _latestBuild,
    presence: _presence,
    ownerMessage: (_lic?['owner_message'] as String?) ?? '',
    onChanged: _reload,
  );

  Widget _backupsTab() =>
      ShopBackupsTab(shop: widget.shop, hub: widget.hub, link: _link);

  Widget _notesTab() => ShopNotesTab(shop: widget.shop, hub: widget.hub);

  // ---------- tools ----------
  Widget _toolsTab() => ShopToolsTab(
    features: _features,
    featuresError: _featuresError,
    minBuild: _minBuild,
    latestBuild: _latestBuild,
    busy: _busy,
    onSetFeature: (key, state) {
      if (_preview) return _previewToast();
      _write((k) => k.setFeature(_shopId, key, state), switch (state) {
        'on' => 'انفتحت لهالمحل',
        'off' => 'انقفلت لهالمحل',
        _ => 'رجعت حسب الخطة',
      });
    },
    onSetPlan: (plan) {
      if (_preview) return _previewToast();
      _write((k) => k.setPlan(_shopId, plan), 'انحفظت الخطة');
    },
    onSetUpdate: (big) async {
      if (_preview) return _previewToast();
      if (big &&
          !await confirmDialog(
            context,
            'تحديث كبير',
            'النسخ الأقدم من $_latestBuild بهالمحل رح تتسكّر لحد ما تحدّث.',
          )) {
        return;
      }
      await _write(
        (k) => k.setMinBuild(big ? _latestBuild : 0),
        big ? 'صار التحديث كبير' : 'صار التحديث صغير',
      );
    },
  );

  void _previewToast() => _toast('هي معاينة، ما في سيرفر');

  // ---------- license ----------
  Widget _licenseTab() {
    final l = _lic ?? const {};
    final type = (l['type'] as String?) ?? 'permanent';
    final until = l['until'] as String?;
    final active = (l['active'] as bool?) ?? true;
    final paused = (l['paused'] as bool?) ?? false;
    final note = (l['note'] as String?) ?? '';
    final msg = (l['owner_message'] as String?) ?? '';
    final grace = l['lock_grace_until'];
    final theme = l['active_theme'];
    String state() {
      if (!active) return 'ملغى';
      if (paused) return 'موقوف';
      if (type == 'until' && until != null) return 'لتاريخ $until';
      return 'دائم';
    }

    Widget row(String k, String v) => Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(k, style: TextStyle(color: HubColors.label)),
          ),
          Expanded(
            child: Text(v, style: TextStyle(fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );

    return ListView(
      padding: EdgeInsets.all(20),
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'الترخيص',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  Spacer(),
                  PillTag(
                    state(),
                    filled: true,
                    color: active && !paused
                        ? HubColors.sage
                        : HubColors.danger,
                  ),
                ],
              ),
              SizedBox(height: 10),
              row('النوع', type == 'until' ? 'لتاريخ' : 'دائم'),
              row('ينتهي', until ?? '—'),
              row('الموظفين', '${l['members_used'] ?? '—'}'),
              row('المهلة لحد', grace == null ? '—' : fmtDate(grace)),
              row('الثيم', theme == null ? 'مطفي' : '$theme'),
              row('ملاحظة', note.isEmpty ? '—' : note),
              row('رسالة للمالك', msg.isEmpty ? '—' : msg),
            ],
          ),
        ),
        SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinePill(
              'تمديد شهر',
              onPressed: _busy ? null : () => _extend(until, 30),
            ),
            OutlinePill(
              'تمديد سنة',
              onPressed: _busy ? null : () => _extend(until, 365),
            ),
            OutlinePill(
              'لتاريخ…',
              onPressed: _busy ? null : () => _pickUntil(until),
            ),
            OutlinePill(
              'دائم',
              onPressed: _busy
                  ? null
                  : () => _write(
                      (k) => k.setLicense(
                        _shopId,
                        type: 'permanent',
                        active: true,
                        note: note,
                      ),
                      'صار الترخيص دائم',
                    ),
            ),
            OutlinePill(
              paused ? 'إلغاء الإيقاف' : 'إيقاف مؤقت',
              danger: !paused,
              onPressed: _busy
                  ? null
                  : () async {
                      if (!paused &&
                          !await confirmDialog(
                            context,
                            'إيقاف المحل',
                            'رح يوقف التطبيق عند كل موظفي المحل.',
                          ))
                        return;
                      await _write(
                        (k) => k.setPaused(_shopId, !paused),
                        paused ? 'رجع المحل يشتغل' : 'انوقف المحل',
                      );
                    },
            ),
            OutlinePill(
              active ? 'إلغاء الترخيص' : 'تفعيل الترخيص',
              danger: active,
              onPressed: _busy
                  ? null
                  : () async {
                      if (active &&
                          !await confirmDialog(
                            context,
                            'إلغاء الترخيص',
                            'المحل رح ينقفل لحتى ترجع تفعّله.',
                          ))
                        return;
                      await _write(
                        (k) => k.setLicense(
                          _shopId,
                          type: type,
                          until: until,
                          active: !active,
                          note: note,
                        ),
                        active ? 'انلغى الترخيص' : 'انفعّل الترخيص',
                      );
                    },
            ),
            OutlinePill(
              grace == null ? 'مهلة ٣ أيام' : 'شيل المهلة',
              onPressed: _busy
                  ? null
                  : () => _write(
                      (k) => k.setLockGrace(
                        _shopId,
                        grace == null
                            ? DateTime.now().add(Duration(days: 3))
                            : null,
                      ),
                      grace == null ? 'انعطت مهلة ٣ أيام' : 'انشالت المهلة',
                    ),
            ),
            OutlinePill(
              theme == null ? 'شغّل ثيم الشتوي' : 'طفّي الثيم',
              onPressed: _busy
                  ? null
                  : () => _write(
                      (k) =>
                          k.setTheme(_shopId, theme == null ? 'winter' : null),
                      theme == null ? 'اشتغل الثيم' : 'انطفى الثيم',
                    ),
            ),
            OutlinePill(
              'رسالة للمالك',
              onPressed: _busy
                  ? null
                  : () => _editText(
                      'رسالة للمالك',
                      msg,
                      (t) => _write(
                        (k) => k.setOwnerMessage(_shopId, t),
                        'انحفظت الرسالة',
                      ),
                    ),
            ),
            OutlinePill(
              'ملاحظة',
              onPressed: _busy
                  ? null
                  : () => _editText(
                      'ملاحظة الترخيص',
                      note,
                      (t) => _write(
                        (k) => k.setLicense(
                          _shopId,
                          type: type,
                          until: until,
                          active: active,
                          note: t,
                        ),
                        'انحفظت الملاحظة',
                      ),
                    ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _extend(String? until, int days) async {
    final base = DateTime.tryParse(until ?? '') ?? DateTime.now();
    final from = base.isBefore(DateTime.now()) ? DateTime.now() : base;
    final d = from.add(Duration(days: days)).toIso8601String().substring(0, 10);
    final note = (_lic?['note'] as String?) ?? '';
    await _write(
      (k) => k.setLicense(
        _shopId,
        type: 'until',
        until: d,
        active: true,
        note: note,
      ),
      'الترخيص لحد $d',
    );
  }

  Future<void> _pickUntil(String? until) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate:
          DateTime.tryParse(until ?? '') ?? now.add(Duration(days: 30)),
      firstDate: now,
      lastDate: DateTime(now.year + 10),
    );
    if (d == null) return;
    final s = d.toIso8601String().substring(0, 10);
    final note = (_lic?['note'] as String?) ?? '';
    await _write(
      (k) => k.setLicense(
        _shopId,
        type: 'until',
        until: s,
        active: true,
        note: note,
      ),
      'الترخيص لحد $s',
    );
  }

  Future<void> _editText(
    String title,
    String initial,
    Future<void> Function(String) save,
  ) async {
    final c = TextEditingController(text: initial);
    final t = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: HubColors.bg,
        title: Text(title),
        content: TextField(controller: c, maxLines: 3),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: Text('حفظ'),
          ),
        ],
      ),
    );
    if (t != null) await save(t);
  }

  // ---------- members ----------
  Widget _membersTab() => ShopMembersTab(
    link: _preview ? null : _link,
    shopId: _shopId,
    members: _members,
    busy: _busy,
    onChanged: _reload,
  );

  // ---------- presence ----------
  Widget _kpi(String label, int n, {Color? color}) => Expanded(
    child: Panel(
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: HubColors.label, fontSize: 13)),
          SizedBox(height: 4),
          Text(
            '$n',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _presenceTab() {
    final now = DateTime.now();
    bool isToday(Object? at) {
      final d = DateTime.tryParse('${at ?? ''}')?.toLocal();
      return d != null &&
          d.year == now.year &&
          d.month == now.month &&
          d.day == now.day;
    }

    final today = <String>{
      for (final e in _events)
        if (e['outcome'] == 'success' && isToday(e['at'])) '${e['email']}',
    };
    return ListView(
      padding: EdgeInsets.all(20),
      children: [
        Row(
          children: [
            _kpi(
              'متصلين هلق',
              _presence.where((p) => p['online'] == true).length,
              color: HubColors.sage,
            ),
            SizedBox(width: 10),
            _kpi('دخلوا اليوم', today.length),
            SizedBox(width: 10),
            _kpi('أجهزة مسجّلة', _presence.length),
          ],
        ),
        SizedBox(height: 14),
        if (_presence.isEmpty)
          Panel(
            child: Text(
              'ما في أجهزة',
              style: TextStyle(color: HubColors.label),
            ),
          ),
        for (final p in _presence)
          Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Panel(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p['online'] == true
                          ? HubColors.sage
                          : HubColors.outline,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${p['email']}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '${p['platform'] ?? '—'} · نسخة ${p['build'] ?? '—'} · ${fmtDate(p['last_seen'])}',
                          style: TextStyle(
                            color: HubColors.label,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PillTag(p['online'] == true ? 'متصل' : 'مو متصل'),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ---------- sign-in log ----------
  String _evf = 'all';

  Widget _eventsTab() {
    final shown = [
      for (final e in _events)
        if (_evf == 'all' || (_evf == 'ok') == (e['outcome'] == 'success')) e,
    ];
    final ok = _events.where((e) => e['outcome'] == 'success').length;
    return ListView(
      padding: EdgeInsets.all(20),
      children: [
        HubSeg(
          keyPrefix: 'evf',
          options: [
            ('all', 'الكل ${_events.length}'),
            ('ok', 'دخول ناجح $ok'),
            ('bad', 'مرفوض ${_events.length - ok}'),
          ],
          selected: _evf,
          onTap: (v) => setState(() => _evf = v),
        ),
        SizedBox(height: 14),
        if (shown.isEmpty)
          Panel(
            child: Text('السجل فاضي', style: TextStyle(color: HubColors.label)),
          ),
        for (final e in shown)
          Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Panel(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    e['outcome'] == 'success'
                        ? Icons.check_circle_outline
                        : Icons.block,
                    color: e['outcome'] == 'success'
                        ? HubColors.sage
                        : HubColors.danger,
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${e['email'] ?? ''}',
                          textDirection: TextDirection.ltr,
                        ),
                        Text(
                          '${_outcome(e['outcome'])} · ${e['platform'] ?? ''} ${e['app_version'] ?? ''}',
                          style: TextStyle(
                            color: HubColors.label,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    fmtDate(e['at']),
                    style: TextStyle(color: HubColors.label, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _outcome(Object? o) => switch (o) {
    'success' => 'دخول ناجح',
    'denied_not_member' => 'مرفوض: مو موظف',
    'denied_blocked' => 'مرفوض: محظور',
    'denied_license' => 'مرفوض: الترخيص',
    _ => '$o',
  };
}
