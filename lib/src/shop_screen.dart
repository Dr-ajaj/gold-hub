import 'activity_log_screen.dart';
import 'mfa_screens.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alerts.dart' show latestShopBuild;
import 'config.dart';
import 'plans.dart';
import 'preview_data.dart';
import 'shell/ui.dart';
import 'shop/screen_theme_row.dart';
import 'shop/extra_tabs.dart';
import 'shop/members_tab.dart';
import 'shop/restore.dart';
import 'shop_link.dart';
import 'shop_tools_tab.dart';
import 'theme.dart';
import 'tool_screens_2.dart' show askForm, dayOf, editPaymentDue, recordPayment;
import 'whats_new.dart';
import 'widgets.dart';

/// Tabs of the shop page (approved dense preview, 2026-12-15).
const shopTabLabels = ['الاشتراك', 'الموظفين', 'أكتر'];

/// Folding sections of «أكتر», in order.
const shopMoreSections = [
  'النشاط',
  'سجل الدخول',
  'الصيانة والنسخة',
  'النسخ الاحتياطي',
  'رسالة لصاحب المحل',
  'ملاحظات الدعم',
  'ملاحظة داخلية',
  'الثيم',
  'ما الجديد',
];

/// The tab (and the open «أكتر» section) for an index of the older 8-tab
/// page: 0 الترخيص and 1 الأدوات → الاشتراك, 2 الأعضاء → الموظفين,
/// 3 التواجد, 4 الأحداث, 5 الصيانة والنسخة, 6 النسخ الاحتياطي and
/// 7 ملاحظات الدعم → أكتر with that section open.
(int, int?) shopTabFor(int legacy) => switch (legacy) {
  0 || 1 => (0, null),
  2 => (1, null),
  3 => (2, 0),
  4 => (2, 1),
  5 => (2, 2),
  6 => (2, 3),
  7 => (2, 5),
  _ => (0, null),
};

/// (price, paid, remaining, currency) of the current period: «دفعة وحدة»
/// counts every payment, «اشتراك سنوي» the year that ends at the next
/// due date (or the last 365 days). Only payments in the price currency.
(double?, double, double?, String) paidSummary(
  Map<String, dynamic>? bill,
  List<Map<String, dynamic>> payments,
  DateTime now,
) {
  final cur = '${bill?['currency'] ?? 'USD'}';
  final price = (bill?['amount'] as num?)?.toDouble();
  DateTime? from;
  if (bill?['kind'] == 'yearly') {
    final due = DateTime.tryParse('${bill?['next_due'] ?? ''}');
    final end = due ?? now;
    from = DateTime(end.year - 1, end.month, end.day);
  }
  var paid = 0.0;
  for (final p in payments) {
    if ('${p['currency'] ?? 'USD'}' != cur) continue;
    final d = DateTime.tryParse('${p['paid_on'] ?? ''}');
    if (from != null && (d == null || !d.isAfter(from))) continue;
    paid += (p['amount'] as num?)?.toDouble() ?? 0;
  }
  final left = price == null ? null : (price - paid).clamp(0, price);
  return (price, paid, left?.toDouble(), cur);
}

String money(double v, String cur) =>
    '${v == v.roundToDouble() ? v.toInt() : v.toStringAsFixed(2)} $cur';

/// One shop: connect to its server as the developer, then three tabs:
/// الاشتراك (plan, license and payment, tools), الموظفين, أكتر (activity,
/// sign-ins, maintenance, backups, messages, notes, theme, sensitive steps).
class ShopScreen extends StatefulWidget {
  const ShopScreen({
    super.key,
    required this.shop,
    required this.hub,
    this.initialTab = 0,
    this.onDeleted,
    this.onBack,
    this.showBack = true,
    this.bottomPadding = 28,
  });
  final HubShop shop;

  /// Called after «احذف المحل» removed this shop from the hub.
  final VoidCallback? onDeleted;
  final SupabaseClient? hub;

  /// Index of the older 8-tab page (see [shopTabFor]): kept for links.
  final int initialTab;

  /// Back arrow; null = pop this page.
  final VoidCallback? onBack;

  /// False beside the shops list (wide screens).
  final bool showBack;

  /// Room under the page (the floating bar on phones).
  final double bottomPadding;

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  ShopLink? _link;
  bool _ready = false, _connected = false, _busy = false;
  late int _tab = shopTabFor(widget.initialTab).$1;
  late final int? _openMore = shopTabFor(widget.initialTab).$2;
  final _pass = TextEditingController();
  String? _error;

  // loaded data
  Map<String, dynamic>? _lic;
  List<Map<String, dynamic>> _members = const [],
      _presence = const [],
      _events = const [];
  Map<String, dynamic>? _bill;

  /// Hub `payments` rows of this shop, newest first.
  List<Map<String, dynamic>> _payments = const [];
  int? _pushCount;

  // Plan, tool switches (v145) and update type.
  Map<String, dynamic>? _features;
  String? _featuresError;
  int? _minBuild;
  int _latestBuild = 0;
  StaffLimit? _staffLimit;

  bool get _preview => widget.hub == null;
  String get _shopId => (_lic?['shop_id'] as String?) ?? widget.shop.id;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    if (_preview) {
      _lic = previewLicense;
      _members = previewMembers;
      _presence = previewPresence;
      _events = previewEvents;
      _features = previewFeatures;
      _staffLimit = const StaffLimit.value(previewStaffLimit);
      _minBuild = 30;
      _latestBuild = 31;
      _pushCount = 0;
      _bill = {
        'shop_id': widget.shop.id,
        ...?previewBilling.$1
            .where((b) => b['shop_id'] == widget.shop.id)
            .firstOrNull,
        'kind': 'once',
        'amount': 500,
        'owner_name': 'صاحب المحل (مثال)',
        'owner_phone': '0900 000 000',
        'shop_info': 'سوق الصاغة، محل رقم 12 (مثال)',
      };
      _payments = [
        for (final p in previewBilling.$2)
          if (p['shop_id'] == widget.shop.id) {...p, 'paid_via': 'كاش'},
      ];
      UndoStack.of(widget.shop.id).seed([
        for (final r in previewHistory().reversed) ?UndoEntry.fromAudit(r),
      ]);
      setState(() => _ready = _connected = true);
      return;
    }
    _link = ShopLink(widget.shop, widget.hub!);
    _loadBill();
    final ok = await _link!.restore();
    if (ok && !await _link!.mfa.check()) await _reload();
    if (mounted) setState(() => _ready = true);
  }

  /// Next payment row (hub `billing`); amounts are never shown here.
  Future<void> _loadBill() async {
    try {
      final r = await widget.hub!
          .from('billing')
          .select()
          .eq('shop_id', widget.shop.id)
          .maybeSingle();
      if (mounted) setState(() => _bill = r);
    } catch (_) {}
    try {
      final p = await widget.hub!
          .from('payments')
          .select()
          .eq('shop_id', widget.shop.id)
          .order('paid_on', ascending: false);
      if (mounted) {
        setState(() => _payments = List<Map<String, dynamic>>.from(p));
      }
    } catch (_) {}
  }

  /// Payment type of the shop (hub `billing.kind`, v009). Only two are
  /// offered (2026-12-19); an older «monthly» still shows its name.
  static const payKinds = [('once', 'دفعة واحدة'), ('yearly', 'اشتراك سنوي')];

  static String? payKindName(Object? k) => k == 'monthly'
      ? 'اشتراك شهري'
      : payKinds.where((e) => e.$1 == k).map((e) => e.$2).firstOrNull;

  /// Saves part of this shop's hub `billing` row (other columns kept).
  Future<void> _saveBill(Map<String, dynamic> values, String done) async {
    if (blockedByReadOnly(context)) return;
    if (_preview) {
      setState(() => _bill = {...?_bill, ...values});
      return _previewToast();
    }
    setState(() => _busy = true);
    try {
      await widget.hub!.from('billing').upsert({
        'shop_id': widget.shop.id,
        ...values,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'shop_id');
      await _loadBill();
      _toast(done);
    } catch (e) {
      _toast(
        '$e'.contains('owner_') || '$e'.contains('shop_info')
            ? 'يجب تطبيق تحديث الخادم v010 أولاً'
            : 'تعذّر: $e',
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _editPrice() async {
    final v = await askForm(
      context,
      _bill?['kind'] == 'yearly' ? 'سعر السنة' : 'المبلغ الكامل',
      ['المبلغ', 'العملة'],
      initial: ['${_bill?['amount'] ?? ''}', '${_bill?['currency'] ?? 'USD'}'],
    );
    if (v == null) return;
    final a = double.tryParse(v[0].trim());
    if (a == null) return _toast('اكتب المبلغ رقم');
    await _saveBill({
      'amount': a,
      'currency': v[1].trim().isEmpty ? 'USD' : v[1].trim().toUpperCase(),
    }, 'حُفظ المبلغ');
  }

  Future<void> _editOwner() async {
    final v = await askForm(
      context,
      'صاحب المحل · ${widget.shop.name}',
      ['الاسم', 'رقم الجوال', 'نص: معلومات المحل (العنوان، السجل…)'],
      initial: [
        '${_bill?['owner_name'] ?? ''}',
        '${_bill?['owner_phone'] ?? ''}',
        '${_bill?['shop_info'] ?? ''}',
      ],
    );
    if (v == null) return;
    String? t(String x) => x.trim().isEmpty ? null : x.trim();
    await _saveBill({
      'owner_name': t(v[0]),
      'owner_phone': t(v[1]),
      'shop_info': t(v[2]),
    }, 'حُفظت معلومات صاحب المحل');
  }

  /// Saves «طريقة الدفع» (keeps the other billing columns). Read-only mode
  /// blocks it like the other hub writes here; a preview only shows it.
  Future<void> _setPayKind(String kind) async {
    if (blockedByReadOnly(context)) return;
    if (_preview) {
      setState(() => _bill = {...?_bill, 'kind': kind});
      return _previewToast();
    }
    setState(() => _busy = true);
    try {
      await widget.hub!.from('billing').upsert({
        'shop_id': widget.shop.id,
        'kind': kind,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'shop_id');
      await _loadBill();
      _toast('حُفظت طريقة الدفع');
    } catch (e) {
      _toast('تعذّر: $e');
    }
    if (mounted) setState(() => _busy = false);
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
    if (_connected) {
      await _reloadTools(l);
      _pushCount = (await l.pushTokens(_shopId)).length;
      // Fills «↶ تراجع» from the hub's log once per run (REFERENCE §35).
      if (!UndoStack.of(widget.shop.id).seeded) {
        try {
          await loadHistory(widget.hub!, widget.shop.id);
        } catch (_) {}
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Tools, plan and update type load on their own: an older shop server
  /// without the tool switches still shows the other tabs.
  Future<void> _reloadTools(ShopLink l) async {
    final r = await Future.wait<Object?>([
      l.features(_shopId).then<Object?>((v) => v, onError: (Object e) => e),
      l.appConfig(),
      latestShopBuild(widget.shop.id),
      ShopToolsTab.loadStaffLimit(l, _shopId),
    ]);
    if (r[0] is Map) {
      _features = (r[0] as Map).cast<String, dynamic>();
      _featuresError = null;
    } else {
      _features = null;
      _featuresError = 'مفاتيح الأدوات غير مركّبة على خادم هذا المحل بعد.';
    }
    final cfg = r[1] as Map<String, dynamic>?;
    _minBuild = cfg == null ? null : (cfg['min_build'] as num?)?.toInt() ?? 0;
    _latestBuild = r[2] as int;
    _staffLimit = r[3] as StaffLimit?;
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
    if (_link!.mfa.needsCode) {
      setState(() => _busy = false);
      return;
    }
    await _reload();
  }

  Future<String?> _enterCode(String code) async {
    final e = await _link!.enterCode(code);
    if (e == null) await _reload();
    return e;
  }

  /// Runs a write, then reloads. Shows the server's answer on failure.
  /// Preview: says so and writes nothing.
  Future<void> _write(Future<void> Function(ShopLink l) f, String done) async {
    if (_preview) return _previewToast();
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  void _previewToast() => _toast('هذه معاينة، لا يوجد خادم');

  void _back() {
    if (widget.onBack != null) return widget.onBack!();
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HubColors.bg,
      body: SafeArea(
        child: !_ready
            ? Center(child: CircularProgressIndicator())
            : Align(
                alignment: AlignmentDirectional.topStart,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 820),
                  child: ListView(
                    key: ValueKey('shopPage'),
                    padding: EdgeInsets.fromLTRB(
                      16,
                      18,
                      16,
                      widget.bottomPadding,
                    ),
                    children: [
                      _header(),
                      if (_connected) ..._body() else _connectPanel(),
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
    if (!_connected) return ('غير متصل', HubColors.outline, false);
    final l = _lic ?? const {};
    if (l['active'] == false) return ('ملغى', HubColors.danger, true);
    if (l['paused'] == true) return ('موقوف', HubColors.danger, true);
    final until = DateTime.tryParse('${l['until'] ?? ''}');
    if (l['type'] == 'until' && until != null) {
      final days = until.difference(DateTime.now()).inDays;
      if (days < 0) return ('تم', HubColors.danger, true);
      if (days <= 14) return ('ينتهي قريباً', HubColors.warn, false);
    }
    return ('فعّال', HubColors.sage, true);
  }

  String _subLine() {
    final s = widget.shop, l = _lic ?? const {};
    final plan = _features?['plan'] as String?;
    final planAr = ShopToolsTab.planName(plan);
    final until = l['until'] as String?;
    return [
      if (s.city.isNotEmpty) s.city,
      if (planAr != null) 'خطة $planAr',
      ?payKindName(_bill?['kind']),
      if (_connected)
        l['type'] == 'until' && until != null ? 'لحد ${dmy(until)}' : 'دائم',
      if (s.pilot) 'محل تجربة',
      if (s.maintenance) 'صيانة',
    ].join(' · ');
  }

  Widget _header() {
    final (label, color, filled) = _status();
    return PageHead(
      widget.shop.name,
      meta: _subLine(),
      leading: widget.showBack ? BackCircle(onTap: _back) : null,
      end: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_connected) _undoArrows(),
          if (_connected && !_preview)
            IconButton(
              tooltip: 'تحديث',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.refresh, size: 18, color: HubColors.label),
              onPressed: _busy ? null : _reload,
            ),
          PillTag(label, color: color, filled: filled),
        ],
      ),
    );
  }

  // ---------- ↶ تراجع / ↷ إعادة (REFERENCE §35) ----------
  Widget _undoArrows() => ValueListenableBuilder<int>(
    valueListenable: UndoStack.changed,
    builder: (context, _, _) {
      final st = UndoStack.of(widget.shop.id);
      Widget arrow(bool redo, bool on) => IconButton(
        key: ValueKey(redo ? 'redoArrow' : 'undoArrow'),
        tooltip: redo
            ? 'إعادة${st.nextRedo == null ? '' : ': ${st.nextRedo!.label}'}'
            : 'تراجع${st.nextUndo == null ? '' : ': ${st.nextUndo!.label}'}',
        visualDensity: VisualDensity.compact,
        style: IconButton.styleFrom(side: BorderSide(color: HubColors.outline)),
        icon: Icon(
          redo ? Icons.redo : Icons.undo,
          size: 18,
          color: on ? HubColors.text : HubColors.outline,
        ),
        onPressed: on && !_busy ? () => _undo(redo) : null,
      );
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [arrow(false, st.canUndo), arrow(true, st.canRedo)],
      );
    },
  );

  Future<void> _undo(bool redo) async {
    final st = UndoStack.of(widget.shop.id);
    if (!_preview && blockedByReadOnly(context)) return;
    final e = redo ? st.takeRedo() : st.takeUndo();
    if (e == null) return;
    if (_preview) return _undoToast(e, redo);
    setState(() => _busy = true);
    final err = await applyUndo(_link!, e, redo: redo);
    if (err != null) {
      st.giveBack(e, wasUndo: !redo);
      _toast('تعذّر: $err');
    } else {
      _undoToast(e, redo);
    }
    await _reload();
  }

  void _undoToast(UndoEntry e, bool redo) {
    if (!mounted) return;
    final first = e.lines.firstOrNull;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          first == null
              ? '${redo ? 'رجع' : 'انرجع'}: ${e.label}'
              : '${redo ? 'رجع' : 'انرجع'}: ${first.what} '
                    '«${(redo ? first.to : first.from) ?? ''}»',
        ),
        action: SnackBarAction(
          label: redo ? '↶ تراجع' : '↷ إعادة',
          onPressed: () => _undo(!redo),
        ),
      ),
    );
  }

  Widget _connectPanel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Sec(
        title: 'الاتصال بسيرفر المحل',
        children: [
          Padding(
            padding: EdgeInsets.all(13),
            child: _link?.mfa.needsCode ?? false
                ? CodeForm(button: 'تأكيد', onCode: _enterCode)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'بإيميل المطوّر نفسه. اكتب كلمة سرك في هذا المحل.',
                        style: mutedStyle,
                      ),
                      SizedBox(height: 10),
                      TextField(
                        controller: _pass,
                        obscureText: true,
                        textDirection: TextDirection.ltr,
                        onSubmitted: (_) => _connect(),
                        decoration: InputDecoration(
                          hintText: 'كلمة السر',
                          hintTextDirection: TextDirection.rtl,
                        ),
                      ),
                      if (_error != null) ...[
                        SizedBox(height: 8),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: HubColors.danger,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      SizedBox(height: 10),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FillPill(
                          'اتصال',
                          small: true,
                          onPressed: _busy ? null : _connect,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
      Sec(
        title: 'إجراءات حساسة',
        children: [
          DRow(
            title: 'احذف المحل من القاعدة',
            sub: 'لا يتأثر خادم المحل وبياناته',
            end: [
              OutlinePill(
                'حذف',
                small: true,
                danger: true,
                onPressed: _busy ? null : _deleteShop,
              ),
            ],
          ),
        ],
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
      setState(() => _error = 'الاسم غير مطابق، لم يُحذف شيء');
      return;
    }
    final ok = await confirmDialog(
      context,
      'حذف «${s.name}»',
      'يُزال المحل وجميع سجلاته من القاعدة فقط. لا يتأثر خادم المحل وبياناته.',
    );
    if (!ok || widget.hub == null) return;
    setState(() => _busy = true);
    try {
      await widget.hub!.from('shops').delete().eq('id', s.id);
      widget.onDeleted?.call();
      if (mounted && widget.onBack == null) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> _body() => [
    LineTabs(
      labels: shopTabLabels,
      index: _tab,
      onTap: (i) => setState(() => _tab = i),
    ),
    if (_busy) ...[LinearProgressIndicator(minHeight: 2), SizedBox(height: 10)],
    if (_error != null)
      Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Text(
          _error!,
          style: TextStyle(color: HubColors.danger, fontSize: 12.5),
        ),
      ),
    ...switch (_tab) {
      0 => _subscriptionTab(),
      1 => [_membersTab()],
      _ => _moreTab(),
    },
  ];

  // ---------- الاشتراك ----------
  ShopToolsTab _tools(Set<ShopToolsPart> parts) => ShopToolsTab(
    parts: parts,
    embedded: true,
    features: _features,
    featuresError: _featuresError,
    minBuild: _minBuild,
    latestBuild: _latestBuild,
    busy: _busy,
    onSetFeature: (key, state) {
      _write((k) => k.setFeature(_shopId, key, state), switch (state) {
        'on' => 'فُتحت لهذا المحل',
        'off' => 'أُقفلت لهذا المحل',
        _ => 'رجعت حسب الخطة',
      });
    },
    onSetPlan: (plan) async {
      if (plan != 'trial') {
        return _write((k) => k.setPlan(_shopId, plan), 'حُفظت الخطة');
      }
      // «تجربة»: everything open for 7 days, then the license date locks it.
      const n = ShopToolsTab.trialDays;
      final now = DateTime.now();
      final until = dayOf(
        DateTime(now.year, now.month, now.day + n).toIso8601String(),
      );
      if (!await confirmDialog(
        context,
        'تجربة $n أيام',
        'يصبح كل شيء مفتوحاً لهذا المحل حتى ${dmy(until)}، وبعدها يُقفل الحفظ '
            'حتى يدفع. سيصبح تاريخ انتهاء الترخيص ${dmy(until)}.',
      )) {
        return;
      }
      await _write((k) async {
        await k.setPlan(_shopId, 'trial');
        await k.setLicense(
          _shopId,
          type: 'until',
          until: until,
          active: true,
          note: 'تجربة $n أيام',
        );
      }, 'أصبحت تجربة $n أيام، حتى ${dmy(until)}');
    },
    staffLimit: _staffLimit,
    onSetStaffLimit: (n) {
      _write((k) => k.setStaffLimit(_shopId, n), 'حُفظ عدد الموظفين');
    },
    onSetUpdate: (big) async {
      if (_preview) return _previewToast();
      if (big &&
          !await confirmDialog(
            context,
            'تحديث كبير',
            'تُقفل الإصدارات الأقدم من $_latestBuild في هذا المحل حتى يُحدَّث.',
          )) {
        return;
      }
      await _write(
        (k) => k.setMinBuild(big ? _latestBuild : 0),
        big ? 'أصبح التحديث كبيراً' : 'أصبح التحديث صغيراً',
      );
    },
  );

  List<Widget> _subscriptionTab() {
    final l = _lic ?? const {};
    final type = (l['type'] as String?) ?? 'permanent';
    final until = l['until'] as String?;
    final grace = l['lock_grace_until'];
    final today = DateTime.now();
    int? daysTo(Object? v) {
      final d = DateTime.tryParse('${v ?? ''}');
      if (d == null) return null;
      return d.difference(DateTime(today.year, today.month, today.day)).inDays;
    }

    final left = type == 'until' ? daysTo(until) : null;
    final due = daysTo(_bill?['next_due']);
    final push = _pushCount;
    final (price, paid, rest, cur) = paidSummary(_bill, _payments, today);
    final lastPay = _payments.firstOrNull;
    String own(String k) {
      final v = '${_bill?[k] ?? ''}'.trim();
      return v.isEmpty ? '—' : v;
    }

    return [
      if (previewScreen.isNotEmpty) ShopPlanCard() else _tools({ShopToolsPart.plan}),
      Sec(
        key: ValueKey('licenseCard'),
        title: 'الترخيص والدفع',
        children: [
          Padding(
            key: ValueKey('payKindRow'),
            padding: EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'طريقة الدفع',
                  style: TextStyle(fontSize: 13.5, height: 1.35),
                ),
                SizedBox(height: 7),
                SegBar(
                  keyPrefix: 'payKind',
                  height: 28,
                  options: previewScreen.isNotEmpty
                      ? const [('once', 'دائم'), ('monthly', 'اشتراك شهري')]
                      : payKinds,
                  selected: '${_bill?['kind'] ?? ''}',
                  enabled: !_busy,
                  onTap: _setPayKind,
                ),
                if (_bill?['kind'] == 'monthly')
                  Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'محفوظ قديم: اشتراك شهري · اختر أحد الخيارين',
                      style: mutedStyle.copyWith(color: HubColors.warn),
                    ),
                  ),
              ],
            ),
          ),
          DRow(
            key: ValueKey('priceRow'),
            title: _bill?['kind'] == 'yearly' ? 'سعر السنة' : 'المبلغ الكامل',
            sub: price == null ? 'لم يُكتب · اضغط لكتابته' : money(price, cur),
            onTap: _busy ? null : _editPrice,
            end: [ActText('تعديل', onTap: _busy ? null : _editPrice)],
          ),
          DRow(
            key: ValueKey('paidRow'),
            title: 'المدفوع',
            sub: [
              money(paid, cur),
              if (lastPay != null)
                'آخر دفعة ${dmy(lastPay['paid_on'])}'
                    '${'${lastPay['paid_via'] ?? ''}'.isEmpty ? '' : ' · ${lastPay['paid_via']}'}',
            ].join(' · '),
            end: [ActText('سجّل دفعة', onTap: _recordPayment)],
          ),
          DRow(
            key: ValueKey('leftRow'),
            title: 'الباقي',
            sub: rest == null
                ? '—'
                : rest == 0
                ? 'مسدّد، لا يوجد مستحق'
                : money(rest, cur),
            subColor: rest == null
                ? null
                : rest == 0
                ? HubColors.sage
                : HubColors.warn,
          ),
          DRow(
            title: type == 'until' && until != null
                ? 'ينتهي ${dmy(until)}'
                : 'ترخيص دائم',
            sub: left == null
                ? 'بلا نهاية'
                : left < 0
                ? 'انتهى منذ ${-left} يوم'
                : 'باقي $left يوم',
            subColor: left != null && left < 0 ? HubColors.danger : null,
            end: [
              OutlinePill(
                'تمديد',
                key: ValueKey('extend'),
                small: true,
                onPressed: _busy ? null : () => _extendSheet(until),
              ),
            ],
          ),
          DRow(
            key: ValueKey('paymentRow'),
            title: 'الدفعة الجاية',
            sub: _bill == null || due == null
                ? 'لا يوجد موعد محدد · اضغط لتحديده'
                : due < 0
                ? '${dmy(_bill!['next_due'])} · متأخرة ${-due} يوم'
                : '${dmy(_bill!['next_due'])} · باقي $due يوم',
            subColor: due != null && due < 0 ? HubColors.danger : null,
            onTap: _editDue,
            end: [ActText('سجّل دفعة', onTap: _recordPayment)],
          ),
          DRow(
            key: ValueKey('pushRow'),
            title: 'أجهزة الإشعارات',
            sub: push == null
                ? 'لم تُقرأ'
                : push == 0
                ? '0 مفعّلة · لن يصلهم إشعار'
                : '$push مفعّلة',
            subColor: push == 0 ? HubColors.warn : null,
            end: [if (push == 0) EndNote('تنبيه', color: HubColors.warn)],
          ),
          DRow(
            title: 'مهلة قبل القفل',
            sub: grace == null ? 'لا توجد مهلة' : 'لحد ${fmtDate(grace)}',
            end: [
              ActText(
                grace == null ? 'مهلة ٣ أيام' : 'شيلها',
                onTap: _busy
                    ? null
                    : () => _write(
                        (k) => k.setLockGrace(
                          _shopId,
                          grace == null
                              ? DateTime.now().add(Duration(days: 3))
                              : null,
                        ),
                        grace == null ? 'مُنحت مهلة ٣ أيام' : 'أُزيلت المهلة',
                      ),
              ),
            ],
          ),
        ],
      ),
      if (previewScreen.isEmpty) Sec(
        key: ValueKey('ownerCard'),
        title: 'صاحب المحل',
        end: ActText('تعديل', onTap: _busy ? null : _editOwner),
        children: [
          DRow(title: 'الاسم', end: [EndNote(own('owner_name'))]),
          DRow(
            title: 'رقم الجوال',
            end: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: EndNote(own('owner_phone')),
              ),
            ],
          ),
          DRow(title: 'معلومات المحل', sub: own('shop_info')),
        ],
      ),
      if (previewScreen.isNotEmpty) ShopDataCard(),
      if (previewScreen.isNotEmpty) ...featureSecs(1) else _tools({ShopToolsPart.tools}),
    ];
  }

  Future<void> _recordPayment() async {
    if (_preview) return _previewToast();
    if (await recordPayment(context, widget.hub, widget.shop, _bill)) {
      await _loadBill();
      _toast('سُجّلت الدفعة');
    }
  }

  Future<void> _editDue() async {
    if (_preview) return _previewToast();
    if (await editPaymentDue(context, widget.hub, widget.shop, _bill)) {
      await _loadBill();
      _toast('حُفظ موعد الدفعة');
    }
  }

  /// One sheet for every extension: شهر، سنة، لتاريخ…، دائم.
  Future<void> _extendSheet(String? until) async {
    String plus(int days) {
      final base = DateTime.tryParse(until ?? '') ?? DateTime.now();
      final from = base.isBefore(DateTime.now()) ? DateTime.now() : base;
      return dmy(from.add(Duration(days: days)).toIso8601String());
    }

    final pick = await pickSheet(
      context,
      title: 'تمديد الترخيص',
      sub: until == null ? 'الترخيص دائم حالياً' : 'ينتهي حالياً ${dmy(until)}',
      options: [
        ('month', 'شهر', 'لحد ${plus(30)}'),
        ('year', 'سنة', 'لحد ${plus(365)}'),
        ('date', 'لتاريخ…', 'تختاره'),
        ('permanent', 'دائم', 'بلا نهاية'),
      ],
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case 'month':
        await _extend(until, 30);
      case 'year':
        await _extend(until, 365);
      case 'date':
        await _pickUntil(until);
      case 'permanent':
        await _write(
          (k) => k.setLicense(
            _shopId,
            type: 'permanent',
            active: true,
            note: (_lic?['note'] as String?) ?? '',
          ),
          'أصبح الترخيص دائماً',
        );
    }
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
        title: Text(title, style: TextStyle(fontSize: 16)),
        content: TextField(controller: c, maxLines: 3),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إلغاء')),
          FillPill(
            'حفظ',
            small: true,
            onPressed: () => Navigator.pop(ctx, c.text),
          ),
        ],
      ),
    );
    c.dispose();
    if (t != null) await save(t);
  }

  // ---------- الموظفين ----------
  Widget _membersTab() => ShopMembersTab(
    embedded: true,
    link: _preview ? null : _link,
    shopId: _shopId,
    members: _members,
    presence: _presence,
    busy: _busy,
    onChanged: _reload,
  );

  // ---------- أكتر ----------
  List<Widget> _moreTab() {
    final l = _lic ?? const {};
    final type = (l['type'] as String?) ?? 'permanent';
    final until = l['until'] as String?;
    final active = (l['active'] as bool?) ?? true;
    final paused = (l['paused'] as bool?) ?? false;
    final note = (l['note'] as String?) ?? '';
    final msg = (l['owner_message'] as String?) ?? '';
    final theme = l['active_theme'];
    final online = _presence.where((p) => p['online'] == true).length;

    Widget fold(int i, Widget child, {String? note}) => Fold(
      key: ValueKey('more_$i'),
      title: shopMoreSections[i],
      note: note,
      initiallyOpen: _openMore == i,
      child: child,
    );

    return [
      Sec(
        key: ValueKey('moreCard'),
        children: [
          fold(0, _activity(), note: '$online متصلين'),
          fold(1, _signIns(), note: '${_events.length}'),
          fold(
            2,
            FlatPanels(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ShopDevTab(
                    embedded: true,
                    shop: widget.shop,
                    hub: widget.hub,
                    link: _link,
                    shopId: _shopId,
                    minBuild: _minBuild,
                    latestBuild: _latestBuild,
                    presence: _presence,
                    ownerMessage: msg,
                    onChanged: _reload,
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(13, 0, 13, 0),
                    child: _tools({ShopToolsPart.update}),
                  ),
                ],
              ),
            ),
          ),
          fold(
            3,
            FlatPanels(
              child: ShopBackupsTab(
                embedded: true,
                shop: widget.shop,
                hub: widget.hub,
                link: _link,
                onChanged: _reload,
              ),
            ),
          ),
          fold(
            4,
            DRow(
              title: msg.isEmpty ? 'لا توجد رسالة' : msg,
              sub: msg.isEmpty ? 'تظهر لصاحب المحل في التطبيق' : 'ظاهرة الآن',
              end: [
                ActText(
                  'عدّل',
                  onTap: _busy
                      ? null
                      : () => _editText(
                          'رسالة لصاحب المحل',
                          msg,
                          (t) => _write(
                            (k) => k.setOwnerMessage(_shopId, t),
                            'حُفظت الرسالة',
                          ),
                        ),
                ),
              ],
            ),
          ),
          fold(
            5,
            FlatPanels(
              child: ShopNotesTab(
                embedded: true,
                shop: widget.shop,
                hub: widget.hub,
              ),
            ),
          ),
          fold(
            6,
            DRow(
              title: note.isEmpty ? 'لا توجد ملاحظة' : note,
              sub: 'تراها أنت فقط',
              end: [
                ActText(
                  'عدّل',
                  onTap: _busy
                      ? null
                      : () => _editText(
                          'ملاحظة داخلية',
                          note,
                          (t) => _write(
                            (k) => k.setLicense(
                              _shopId,
                              type: type,
                              until: until,
                              active: active,
                              note: t,
                            ),
                            'حُفظت الملاحظة',
                          ),
                        ),
                ),
              ],
            ),
          ),
          fold(
            7,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DRow(
                  title: theme == null ? 'ثيم الشتوي' : 'ثيم $theme',
                  sub: theme == null ? 'متوقف' : 'يعمل',
                  end: [
                    MiniSwitch(
                      label: 'الثيم',
                      value: theme != null,
                      onChanged: _busy
                          ? null
                          : (v) => _write(
                              (k) => k.setTheme(_shopId, v ? 'winter' : null),
                              v ? 'اشتغل الثيم' : 'أُوقف الثيم',
                            ),
                    ),
                  ],
                ),
                // TV screen theme (shops with a screen only, from shop.json).
                ScreenThemeRow(
                  shopId: widget.shop.id,
                  link: _preview ? null : _link,
                  onDone: _toast,
                ),
              ],
            ),
            note: theme == null ? 'متوقف' : 'يعمل',
          ),
          fold(
            8,
            ShopWhatsNewPanel(
              link: _link,
              shopId: _shopId,
              preview: _preview ? previewWhatsNew : null,
            ),
          ),
        ],
      ),
      Sec(
        key: ValueKey('sensitiveCard'),
        title: 'إجراءات حساسة',
        children: [
          DRow(
            title: paused ? 'المحل موقوف مؤقتاً' : 'إيقاف مؤقت',
            sub: paused ? 'أعد تشغيله بضغطة' : 'يُستعاد بضغطة',
            end: [
              OutlinePill(
                paused ? 'شغّل' : 'إيقاف',
                small: true,
                danger: !paused,
                onPressed: _busy
                    ? null
                    : () async {
                        if (!paused &&
                            !await confirmDialog(
                              context,
                              'إيقاف المحل',
                              'سيتوقف التطبيق لدى جميع موظفي المحل.',
                            )) {
                          return;
                        }
                        await _write(
                          (k) => k.setPaused(_shopId, !paused),
                          paused ? 'رجع المحل يشتغل' : 'أُوقف المحل',
                        );
                      },
              ),
            ],
          ),
          DRow(
            title: active ? 'إلغاء الترخيص' : 'الترخيص ملغى',
            sub: active ? 'يغلق التطبيق لديهم' : 'فعّلو ليرجع يشتغل',
            end: [
              OutlinePill(
                active ? 'إلغاء' : 'تفعيل',
                small: true,
                danger: active,
                onPressed: _busy
                    ? null
                    : () async {
                        if (active &&
                            !await confirmDialog(
                              context,
                              'إلغاء الترخيص',
                              'سيُقفل المحل حتى تعيد تفعيله.',
                            )) {
                          return;
                        }
                        await _write(
                          (k) => k.setLicense(
                            _shopId,
                            type: type,
                            until: until,
                            active: !active,
                            note: note,
                          ),
                          active ? 'أُلغي الترخيص' : 'فُعّل الترخيص',
                        );
                      },
              ),
            ],
          ),
          DRow(
            key: const ValueKey('shopMfa'),
            title: 'رمز التحقق',
            end: [const Icon(Icons.chevron_right, size: 18)],
            onTap: _preview
                ? _previewToast
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MfaScreen(
                        server: widget.shop.name,
                        mfa: _link!.mfa,
                        onChanged: _link!.saveSession,
                      ),
                    ),
                  ),
          ),
          if (!_preview)
            DRow(
              title: 'قطع الاتصال بسيرفر المحل',
              sub: 'تعود للوصول بكلمة سرك',
              end: [
                OutlinePill(
                  'قطع',
                  small: true,
                  onPressed: () async {
                    await _link?.disconnect();
                    setState(() => _connected = false);
                  },
                ),
              ],
            ),
        ],
      ),
    ];
  }

  // ---------- activity ----------
  Widget _activity() {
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
    final online = _presence.where((p) => p['online'] == true).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DRow(
          title:
              '$online متصلين الآن · ${today.length} دخلوا اليوم · ${_presence.length} أجهزة',
          titleStyle: mutedStyle.copyWith(fontSize: 12.5),
        ),
        _divided(
          DRow(
            key: const ValueKey('activityLog'),
            title: 'سجل النشاط',
            end: [const Icon(Icons.chevron_right, size: 18)],
            onTap: _openLog,
          ),
        ),
        if (_presence.isEmpty) _divided(DRow(title: 'لا توجد أجهزة')),
        for (final p in _presence)
          _divided(
            DRow(
              dot: p['online'] == true ? HubColors.sage : HubColors.outline,
              title: '${p['email']}',
              ltrTitle: true,
              sub:
                  '${p['platform'] ?? '—'} · نسخة ${p['build'] ?? '—'} · ${fmtDate(p['last_seen'])}',
              end: [EndNote(p['online'] == true ? 'متصل' : 'غير متصل')],
            ),
          ),
      ],
    );
  }

  void _openLog() {
    final l = _link;
    if (!_preview && (l == null || _shopId.isEmpty)) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ActivityLogScreen(
          shopName: widget.shop.name,
          load: () async => _preview ? previewActivity() : l!.activity(_shopId),
          delete: (id) async =>
              _preview ? _previewToast() : l!.deleteActivity(_shopId, id),
          clear: (before) async =>
              _preview ? _previewToast() : l!.clearActivity(_shopId, before),
        ),
      ),
    );
  }

  Widget _divided(Widget w) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: HubColors.edge)),
    ),
    child: w,
  );

  // ---------- sign-in log ----------
  String _evf = 'all';

  Widget _signIns() {
    final shown = [
      for (final e in _events)
        if (_evf == 'all' || (_evf == 'ok') == (e['outcome'] == 'success')) e,
    ];
    final ok = _events.where((e) => e['outcome'] == 'success').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.all(10),
          child: SegBar(
            keyPrefix: 'evf',
            options: [
              ('all', 'الكل ${_events.length}'),
              ('ok', 'ناجح $ok'),
              ('bad', 'مرفوض ${_events.length - ok}'),
            ],
            selected: _evf,
            onTap: (v) => setState(() => _evf = v),
          ),
        ),
        if (shown.isEmpty) _divided(DRow(title: 'السجل فاضي')),
        for (final e in shown)
          _divided(
            DRow(
              dot: e['outcome'] == 'success'
                  ? HubColors.sage
                  : HubColors.danger,
              title: '${e['email'] ?? ''}',
              ltrTitle: true,
              sub:
                  '${_outcome(e['outcome'])} · ${e['platform'] ?? ''} ${e['app_version'] ?? ''}',
              end: [EndNote(fmtDate(e['at']))],
            ),
          ),
      ],
    );
  }

  String _outcome(Object? o) => switch (o) {
    'success' => 'دخول ناجح',
    'denied_not_member' => 'مرفوض: ليس موظفاً',
    'denied_blocked' => 'مرفوض: محظور',
    'denied_license' => 'مرفوض: الترخيص',
    _ => '$o',
  };
}
