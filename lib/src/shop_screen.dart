import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'preview_data.dart';
import 'shop_link.dart';
import 'theme.dart';
import 'widgets.dart';

/// One shop: connect to its server as the developer, then license,
/// staff, online devices and the sign-in log. Reads and writes.
class ShopScreen extends StatefulWidget {
  const ShopScreen({
    super.key,
    required this.shop,
    required this.hub,
    this.initialTab = 0,
  });
  final HubShop shop;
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
  List<Map<String, dynamic>> _members = [], _presence = [], _events = [];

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
    if (mounted) setState(() => _busy = false);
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
      appBar: AppBar(
        title: Text(
          widget.shop.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_connected && !_preview) ...[
            IconButton(
              tooltip: 'تحديث',
              icon: const Icon(Icons.refresh),
              onPressed: _busy ? null : _reload,
            ),
            IconButton(
              tooltip: 'قطع الاتصال',
              icon: const Icon(Icons.link_off),
              onPressed: () async {
                await _link?.disconnect();
                setState(() => _connected = false);
              },
            ),
          ],
        ],
      ),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: _connected ? _body() : _connectPanel(),
              ),
            ),
    );
  }

  Widget _connectPanel() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Panel(
        padding: const EdgeInsets.all(26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'الاتصال بسيرفر المحل',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'بإيميل المطوّر نفسه. اكتب كلمة سرك بهالمحل.',
              style: TextStyle(color: HubColors.label),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _pass,
              obscureText: true,
              textDirection: TextDirection.ltr,
              onSubmitted: (_) => _connect(),
              decoration: InputDecoration(
                hintText: 'كلمة السر',
                hintTextDirection: TextDirection.rtl,
                prefixIcon: const Icon(Icons.lock_outline),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: const BorderSide(
                    color: HubColors.outline,
                    width: 1.4,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: const BorderSide(
                    color: HubColors.outline,
                    width: 1.4,
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: HubColors.danger),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _connect,
              child: const Text('اتصال'),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _body() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: PillTabs(
          labels: const ['الترخيص', 'الموظفين', 'المتصلين', 'سجل الدخول'],
          index: _tab,
          onTap: (i) => setState(() => _tab = i),
        ),
      ),
      if (_busy) const LinearProgressIndicator(minHeight: 2),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(_error!, style: const TextStyle(color: HubColors.danger)),
        ),
      Expanded(
        child: [_licenseTab, _membersTab, _presenceTab, _eventsTab][_tab](),
      ),
    ],
  );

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
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(k, style: const TextStyle(color: HubColors.label)),
          ),
          Expanded(
            child: Text(v, style: const TextStyle(fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'الترخيص',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  PillTag(
                    state(),
                    filled: true,
                    color: active && !paused
                        ? HubColors.sage
                        : HubColors.danger,
                  ),
                ],
              ),
              const SizedBox(height: 10),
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
        const SizedBox(height: 16),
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
                            ? DateTime.now().add(const Duration(days: 3))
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
          DateTime.tryParse(until ?? '') ?? now.add(const Duration(days: 30)),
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
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (t != null) await save(t);
  }

  // ---------- members ----------
  Widget _membersTab() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      if (_members.isEmpty)
        const Panel(
          child: Text('ما في موظفين', style: TextStyle(color: HubColors.label)),
        ),
      for (final m in _members)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${m['email']}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          PillTag(_role(m['role'])),
                          if (m['active'] == false) const PillTag('معطّل'),
                          if (m['blocked_by_developer'] == true)
                            const PillTag(
                              'محظور',
                              filled: true,
                              color: HubColors.danger,
                            ),
                          if (m['last_login_at'] != null)
                            PillTag('آخر دخول ${fmtDate(m['last_login_at'])}'),
                        ],
                      ),
                    ],
                  ),
                ),
                OutlinePill(
                  m['blocked_by_developer'] == true ? 'فك الحظر' : 'حظر',
                  danger: m['blocked_by_developer'] != true,
                  onPressed: _busy || _preview
                      ? null
                      : () async {
                          final blocked = m['blocked_by_developer'] == true;
                          if (!blocked &&
                              !await confirmDialog(
                                context,
                                'حظر',
                                'حظر ${m['email']}؟',
                              ))
                            return;
                          await _write(
                            (k) => k.setBlocked(
                              '${m['id']}',
                              '${m['email']}',
                              !blocked,
                              '',
                            ),
                            blocked ? 'انفك الحظر' : 'انحظر',
                          );
                        },
                ),
              ],
            ),
          ),
        ),
    ],
  );

  String _role(Object? r) => switch (r) {
    'owner' => 'مالك',
    'manager' => 'مدير',
    'employee' || 'staff' => 'موظف',
    'viewer' => 'مشاهد',
    _ => '$r',
  };

  // ---------- presence ----------
  Widget _presenceTab() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      if (_presence.isEmpty)
        const Panel(
          child: Text('ما في أجهزة', style: TextStyle(color: HubColors.label)),
        ),
      for (final p in _presence)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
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
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p['email']}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${p['platform'] ?? '—'} · نسخة ${p['build'] ?? '—'} · ${fmtDate(p['last_seen'])}',
                        style: const TextStyle(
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

  // ---------- sign-in log ----------
  Widget _eventsTab() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      if (_events.isEmpty)
        const Panel(
          child: Text('السجل فاضي', style: TextStyle(color: HubColors.label)),
        ),
      for (final e in _events)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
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
                const SizedBox(width: 10),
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
                        style: const TextStyle(
                          color: HubColors.label,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  fmtDate(e['at']),
                  style: const TextStyle(color: HubColors.label, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  String _outcome(Object? o) => switch (o) {
    'success' => 'دخول ناجح',
    'denied_not_member' => 'مرفوض: مو موظف',
    'denied_blocked' => 'مرفوض: محظور',
    'denied_license' => 'مرفوض: الترخيص',
    _ => '$o',
  };
}
