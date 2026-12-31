import 'dart:async';

import 'finger_pager.dart';
import 'activity_log_screen.dart';
import 'mfa_screens.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'alerts.dart' show latestShopBuild;
import 'plans.dart';
import 'message_time.dart';
import 'preview_data.dart';
import 'push_setup.dart';
import 'shell/ui.dart';
import 'shop/screen_theme_row.dart';
import 'shop/extra_tabs.dart';
import 'shop/karats_card.dart';
import 'shop/members_tab.dart';
import 'shop/reset_dialogs.dart';
import 'shop/restore.dart';
import 'export/save_file.dart';
import 'security.dart';
import 'shop_link.dart';
import 'shop_tools_tab.dart';
import 'theme.dart';
import 'tool_screens_2.dart' show askForm, dayOf, editPaymentDue, paymentsChanged, recordPayment;
import 'shop/records_tabs.dart';
import 'whats_new.dart';
import 'hub_prefs.dart';
import 'web_rollback.dart';
import 'widgets.dart';

/// Tabs of the shop page (approved dense preview, 2026-12-15).
const shopTabLabels = ['الاشتراك', 'الموظفين', 'أكتر'];

/// Where each shop's web app is published, by shop id. A shop that is not
/// listed gets no «فتح التطبيق» button.
const shopWebApps = {
  'dar_dahab': 'https://dr-ajaj.github.io/dardahab/app/',
  'saudi_base': 'https://dr-ajaj.github.io/saudibase/app/',
};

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
  'الفواتير',
  'الزيارات',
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
/// counts every payment, a subscription only the month (or the year of an
/// older yearly one) that ends at the next due date (or today). Only payments in the price currency.
(double?, double, double?, String) paidSummary(
  Map<String, dynamic>? bill,
  List<Map<String, dynamic>> payments,
  DateTime now,
) {
  final cur = '${bill?['currency'] ?? 'USD'}';
  final price = (bill?['amount'] as num?)?.toDouble();
  DateTime? from;
  if (bill?['kind'] == 'monthly') {
    final due = DateTime.tryParse('${bill?['next_due'] ?? ''}') ?? now;
    // The last day of the month before, when it is shorter (31 → 30).
    final last = DateTime(due.year, due.month, 0).day;
    from = DateTime(due.year, due.month - 1, due.day > last ? last : due.day);
  } else if (bill?['kind'] == 'yearly') {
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
    this.onChanged,
    this.onBack,
    this.showBack = true,
    this.bottomPadding = 28,
  });
  final HubShop shop;

  /// Called after «احذف المحل» removed this shop from the hub.
  final VoidCallback? onDeleted;

  /// The shop's row changed (its section): the list reloads.
  final VoidCallback? onChanged;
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

double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');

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

  // Packages (v012): the catalog, this shop's package and its data.
  List<Plan> _plans = const [];
  ShopPlan? _pkg;

  /// The packages of this shop's market.
  List<Plan> get _market => plansFor(_plans, _country);
  Map<String, dynamic> _data = const {};

  String get _priceTitle => switch (_bill?['kind']) {
    'monthly' => 'سعر الشهر',
    'yearly' => 'سعر السنة',
    _ => 'المبلغ الكامل',
  };

  bool get _preview => widget.hub == null;
  String get _shopId => (_lic?['shop_id'] as String?) ?? widget.shop.id;

  @override
  void initState() {
    super.initState();
    paymentsChanged.addListener(_paymentDeleted);
    _init();
  }

  void _paymentDeleted() {
    if (!_preview) _loadBill();
  }

  /// This shop's notifications link themselves (2026-12-31): once per run,
  /// and only when the hub has no key of the shop yet.
  Future<void> _linkPush() async {
    final r = await autoConnectPush(widget.hub!, _link!);
    if (r != null) _toast(r.message);
  }

  @override
  void dispose() {
    paymentsChanged.removeListener(_paymentDeleted);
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
      _plans = [...previewPlans, ...previewSyrianPlans];
      _pkg = ShopPlan.of(_market[1]).customized(month: 220);
      _data = previewShopData;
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
    final package = _loadPackage();
    final ok = await _link!.restore();
    if (!ok && !HubPrefs.admin) {
      _error = 'سيرفر هذا المحل غير مربوط بحسابات الموظفين بعد، أخبر المدير';
    }
    if (ok && !await _link!.mfa.check()) await _reload();
    if (mounted) setState(() => _ready = true);
    if (_connected) unawaited(_linkPush());
    await package;
    await _syncPackage();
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

  /// Payment type of the shop (hub `billing.kind`, v009): permanent or
  /// monthly (2026-12-25); an older «yearly» still shows its name.
  static const payKinds = [('once', 'دائم'), ('monthly', 'اشتراك شهري')];

  static String? payKindName(Object? k) => k == 'yearly'
      ? 'اشتراك سنوي'
      : payKinds.where((e) => e.$1 == k).map((e) => e.$2).firstOrNull;

  /// Saves part of this shop's hub `billing` row (other columns kept).
  Future<void> _saveBill(
    Map<String, dynamic> values,
    String done, {
    String key = 'money.edit',
  }) async {
    if (blockedByReadOnly(context, key)) return;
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
      _priceTitle,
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

  /// Packages, this shop's package and its data (v012). A hub server without
  /// v012 leaves the older cards.
  Future<void> _loadPackage() async {
    try {
      final hub = widget.hub!, id = widget.shop.id;
      final r = await Future.wait<Object?>([
        PlanStore(hub).load(),
        hub.from('shop_plans').select().eq('shop_id', id).maybeSingle(),
        hub.from('shop_profiles').select().eq('shop_id', id).maybeSingle(),
        hub.from('shops').select('name, city, created_at').eq('id', id).maybeSingle(),
        if (!HubPrefs.admin && HubPrefs.can('shop.info'))
          hub.rpc('shop_owner_info', params: {'p_shop': id}),
      ]);
      if (!mounted) return;
      setState(() {
        _plans = r[0] as List<Plan>;
        _pkg = ShopPlan.fromRow(r[1] as Map<String, dynamic>?, _plans);
        _data = {
          ...?(r[2] as Map<String, dynamic>?),
          ...?(r[3] as Map<String, dynamic>?),
          if (r.length > 4) ...?(r[4] as Map?)?.cast<String, dynamic>(),
        };
      });
    } catch (_) {}
  }

  /// Saves the package in the hub, then opens and closes the tools and sets
  /// the staff limit on the shop's server to match it.
  Future<void> _savePackage(
    ShopPlan p,
    String done, {
    String key = 'tools.package',
  }) async {
    if (_busy || blockedByReadOnly(context, key)) return;
    if (_preview) {
      setState(() => _pkg = p);
      return _previewToast();
    }
    setState(() => _busy = true);
    try {
      final row = p.toRow(widget.shop.id);
      final table = widget.hub!.from('shop_plans');
      // An employee with «مفاتيح الأدوات» changes the row that is there.
      if (HubPrefs.admin || _pkg == null) {
        await table.upsert(row, onConflict: 'shop_id');
      } else {
        await table.update(row).eq('shop_id', widget.shop.id);
      }
      await widget.hub!.from('audit_log').insert({
        'action': 'set_package',
        'shop_id': widget.shop.id,
        'detail': {'plan': p.plan.name, 'custom': p.custom},
      });
      _pkg = p;
      final price = p.priceFor(_bill?['kind']);
      if (price != null &&
          price != _num(_bill?['amount']) &&
          HubPrefs.can('money.edit')) {
        await widget.hub!.from('billing').upsert({
          'shop_id': widget.shop.id,
          'amount': price,
          'currency': p.plan.currency,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'shop_id');
        await _loadBill();
      }
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      return _toast('تعذّر: $e');
    }
    if (mounted) setState(() => _busy = false);
    await _applyPackage(done);
  }

  Map? _serverFeature(PlanFeature f) => (_features?['features'] as List?)
      ?.cast<Map>()
      .where((x) => x['key'] == f.server)
      .firstOrNull;

  /// What the shop's app really shows now; null = the server didn't say.
  bool? _realOpen(PlanFeature f) =>
      _preview ? null : _serverFeature(f)?['open'] as bool?;

  String? _featureNote(PlanFeature f) {
    if (_preview || f.server == null || _features == null) return null;
    final s = _serverFeature(f);
    if (s == null) return 'سيرفر المحل لا يعرفها بعد';
    final want = _pkg!.features.contains(f.key);
    if (s['open'] is! bool || s['open'] == want) return null;
    return want
        ? 'في باقته، ولم تُفتح عنده بعد'
        : 'ليست في باقته، ومفتوحة عنده';
  }

  bool _synced = false;

  /// The package reaches the shop by itself when its page opens: a change of
  /// the package while the shop was not connected is not left behind.
  Future<void> _syncPackage() async {
    if (_synced || _pkg == null || !_connected || _features == null) return;
    if (HubPrefs.readOnly || !HubPrefs.admin || _busy || !mounted) return;
    _synced = true;
    if (_switchChanges.isEmpty && _limitChanges.isEmpty && !_staffPending) {
      return;
    }
    await _applyPackage('طُبّقت الباقة على المحل');
  }

  /// What the shop's server still has to change to match the package.
  Map<String, String> get _switchChanges =>
      _pkg == null ? const {} : planSwitchChanges(_pkg!, _features);

  Map<String, Map<String, int?>> get _limitChanges =>
      _pkg == null ? const {} : planLimitChanges(_pkg!, _features);

  bool get _staffPending =>
      _pkg != null &&
      _staffLimit != null &&
      !_staffLimit!.missing &&
      _staffLimit!.limit != _pkg!.limits['users'];

  Future<void> _applyPackage(String done) async {
    if (_features == null) return _toast('حُفظت، ولم تُطبَّق على المحل بعد');
    final changes = _switchChanges, limits = _limitChanges;
    final staff = _staffPending;
    if (changes.isEmpty && limits.isEmpty && !staff) return _toast(done);
    await _write((k) async {
      for (final MapEntry(:key, :value) in changes.entries) {
        await k.setFeature(_shopId, key, value);
      }
      for (final MapEntry(:key, :value) in limits.entries) {
        await k.setFeatureLimits(_shopId, key, null, value);
      }
      if (staff) await k.setStaffLimit(_shopId, _pkg!.limits['users']);
    }, done);
  }

  Future<void> _pickPackage(Plan p) async {
    if (_busy || blockedByReadOnly(context, 'tools.package')) return;
    if (_pkg != null && !_pkg!.custom && _pkg!.plan.id == p.id) return;
    if (!await confirmDialog(
      context,
      'الباقة ${p.name}',
      'تُفتح أدوات هذه الباقة وتُقفل الأدوات غير الموجودة فيها، '
          'ويصبح عدد الموظفين: ${staffLimitText(p.limits['users'])}.',
    )) {
      return;
    }
    await _savePackage(ShopPlan.of(p), 'حُفظت الباقة');
  }

  Future<void> _customPackage() async {
    if (_market.isEmpty || _pkg?.custom == true) return;
    if (_pkg != null) return _savePackage(_pkg!.customized(), 'أصبحت مخصصة');
    // No package yet: what is open now stays open.
    final open = {
      for (final f in (_features?['features'] as List? ?? const []))
        if ((f as Map)['open'] == true || f['state'] == 'on') f['key'],
    };
    final known = {
      for (final f in (_features?['features'] as List? ?? const []))
        (f as Map)['key'],
    };
    final now = serverPlanLimits(_features);
    final start = ShopPlan.of(_market.last);
    await _savePackage(
      start.customized(
        limits: {...start.limits}
          ..removeWhere((k, _) => k == 'users' || now.known.contains(k))
          ..addAll({
            ...now.values,
            if (_staffLimit?.limit != null) 'users': _staffLimit!.limit!,
          }),
        features: {
          for (final (_, list) in planFeatureGroups)
            for (final f in list)
              if (!known.contains(f.server)
                  ? start.features.contains(f.key)
                  : open.contains(f.server))
                f.key,
        },
      ),
      'أصبحت مخصصة',
    );
  }

  Future<void> _packagePrice(bool monthly) async {
    final p = _pkg!;
    final now = monthly ? p.month : p.life;
    final v = await askForm(
      context,
      monthly ? 'السعر الشهري' : 'السعر الدائم',
      ['المبلغ'],
      initial: [now == null ? '' : planNumber(now)],
    );
    if (v == null) return;
    final n = double.tryParse(v[0].replaceAll(',', ''));
    if (n == null || n < 0) return _toast('اكتب المبلغ رقماً');
    await _savePackage(
      monthly ? p.customized(month: n) : p.customized(life: n),
      'حُفظ السعر',
    );
  }

  Future<void> _packageLimit(String key, String title) async {
    final p = _pkg!;
    final r = await askLimit(context, title, p.limits[key], min: limitMin(key));
    if (r == null) return;
    final limits = {...p.limits}..remove(key);
    if (r.$1 != null) limits[key] = r.$1!;
    await _savePackage(p.customized(limits: limits), 'حُفظ الحد');
  }

  Future<void> _packageFeature(PlanFeature f, bool on) => _savePackage(
    _pkg!.customized(
      features: {..._pkg!.features}
        ..remove(f.key)
        ..addAll([if (on) f.key]),
    ),
    on ? 'فُتحت لهذا المحل' : 'أُقفلت لهذا المحل',
    key: HubPrefs.can('tools.switches') ? 'tools.switches' : 'tools.package',
  );

  Map<String, dynamic> get _shopData => {
    'name': widget.shop.name,
    'city': widget.shop.city,
    'owner_name': _bill?['owner_name'],
    'owner_phone': _bill?['owner_phone'],
    'shop_info': _bill?['shop_info'],
    ..._data,
  };

  /// `shops.country` as saved now (a move changes it before the list reloads).
  late String _country = widget.shop.country;

  /// «نقل للقسم»: `shops.country`, and what the hub decides by it (its
  /// section, its packages and tools). A package of the other market is taken
  /// off the shop's row here, then he picks one of the new market. No folder
  /// on GitHub moves, and nothing is sent to the shop's own server.
  Future<void> _moveCountry() async {
    final to = await pickSheet(
      context,
      title: 'نقل للقسم',
      sub: 'الآن في ${countryName(_country)}',
      options: [
        for (final (c, name) in shopCountries)
          if (c != _country) (c, name, 'ينتقل المحل إلى قسم $name'),
      ],
    );
    if (to == null || !mounted) return;
    final old = _pkg;
    final drop = old != null && !old.plan.fits(to);
    if (!await confirmDialog(
      context,
      'نقل إلى ${countryName(to)}؟',
      'ينتقل: قسم المحل في القاعدة، والباقات والأدوات التي تُعرض له، وعملة السعر مع الباقة الجديدة.\n'
          '${drop ? '\nتُزال عنه الباقة «${old.plan.name}» لأنها من السوق الآخر، ثم تختار له باقة من سوق ${countryName(to)}. وحتى تختارها تبقى أدوات تطبيقه كما هي.\n' : ''}'
          '\nلا ينتقل: مجلد كود التطبيق على GitHub، وسيرفر المحل وبياناته ومبيعاته، ودفعاته المسجّلة، ولغة تطبيقه وأسعاره.',
    )) {
      return;
    }
    if (_preview) {
      setState(() {
        _country = to;
        if (drop) _pkg = null;
      });
      return _previewToast();
    }
    if (!mounted || blockedByReadOnly(context)) return;
    final from = _country;
    setState(() => _busy = true);
    var moved = false;
    try {
      await widget.hub!
          .from('shops')
          .update({
            'country': to,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', widget.shop.id);
      moved = true;
      if (mounted) setState(() => _country = to);
      if (drop) {
        await widget.hub!
            .from('shop_plans')
            .delete()
            .eq('shop_id', widget.shop.id);
        if (mounted) setState(() => _pkg = null);
      }
      try {
        await widget.hub!.from('audit_log').insert({
          'action': 'move_country',
          'shop_id': widget.shop.id,
          // The package as it was, with its own prices and limits.
          'detail': {
            'from': from,
            'to': to,
            if (drop) 'package': old.toRow(widget.shop.id),
          },
        });
      } catch (_) {}
      _toast('انتقل المحل إلى ${countryName(to)}');
    } catch (e) {
      _toast(moved ? 'انتقل القسم، ولم تُزل الباقة: $e' : 'تعذّر: $e');
    }
    if (mounted) setState(() => _busy = false);
    if (moved && mounted && _pkg == null) await _askPackage(to);
    if (moved) widget.onChanged?.call();
  }

  /// After a move: one of the new market's packages.
  Future<void> _askPackage(String country) async {
    if (_plans.isEmpty) return;
    if (_market.isEmpty) {
      return _toast(
        'لا توجد باقات لسوق ${countryName(country)} بعد: أضفها من الإعدادات ← الباقات',
      );
    }
    final id = await pickSheet(
      context,
      title: 'اختر باقة من سوق ${countryName(country)}',
      sub: 'أو أغلق القائمة واخترها لاحقاً من بطاقة «الباقة»',
      options: [
        for (final p in _market)
          (p.id, p.name, '${planNumber(p.month)} ${currencyAr(p.currency)} شهرياً'),
      ],
    );
    final p = _market.where((p) => p.id == id).firstOrNull;
    if (p != null && mounted) await _pickPackage(p);
  }

  /// The shop's name is the admin's (it reaches the shop's app too).
  bool _mayEdit(String key) =>
      HubPrefs.admin || HubPrefs.can('shop.info') && shopDataTable(key) != 'shops';

  Future<void> _editData(String key, String title) async {
    if (blockedByReadOnly(context, 'shop.info')) return;
    if (!_mayEdit(key)) return _toast('هذا الحقل للمدير فقط');
    final long = key == 'description' || key == 'shop_info';
    final v = await askForm(
      context,
      title,
      [
        key == 'map_url'
            ? 'رابط خرائط Google'
            : long
            ? 'نص: $title'
            : title,
      ],
      initial: ['${_shopData[key] ?? ''}'],
    );
    if (v == null) return;
    final t = v[0];
    if (key == 'name' && t.isEmpty) return;
    if (key == 'map_url' && t.isNotEmpty && !isGoogleMapsUrl(t)) {
      return _toast('الصق رابطاً من خرائط Google');
    }
    if (_preview) {
      setState(() => _data = {..._data, key: t});
      return _previewToast();
    }
    if (shopDataTable(key) == 'billing' && HubPrefs.admin) {
      return _saveBill({key: t.isEmpty ? null : t}, 'حُفظت بيانات المحل');
    }
    setState(() => _busy = true);
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      if (shopDataTable(key) == 'billing') {
        // An employee sees and changes the owner's row without the money.
        await widget.hub!.rpc(
          'shop_owner_info_set',
          params: {
            'p_shop': widget.shop.id,
            'p_info': {key: t.isEmpty ? null : t},
          },
        );
      } else if (shopDataTable(key) == 'shops') {
        await widget.hub!
            .from('shops')
            .update({key: t, 'updated_at': now})
            .eq('id', widget.shop.id);
      } else {
        await widget.hub!.from('shop_profiles').upsert({
          'shop_id': widget.shop.id,
          key: t.isEmpty ? null : t,
          'updated_at': now,
        }, onConflict: 'shop_id');
      }
      await _loadPackage();
      _toast(key == 'name' ? await _nameToShop(t) : 'حُفظت بيانات المحل');
    } catch (e) {
      _toast('تعذّر: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  /// The app shows the name its own server gives, so a new name goes there too
  /// (2026-12-26). Returns what to tell the developer.
  Future<String> _nameToShop(String name) async {
    final l = _link;
    if (l == null || !_connected) {
      return 'حُفظ الاسم هنا فقط. اتصل بالمحل ثم احفظه ثانيةً ليظهر في تطبيقه';
    }
    try {
      if (!await l.setShopName(_shopId, name)) {
        return 'حُفظ الاسم هنا فقط: سيرفر المحل يحتاج تحديثاً ليظهر في تطبيقه';
      }
      _lic = {...?_lic, 'name_ar': name};
      return 'تغيّر الاسم هنا وفي تطبيق المحل';
    } catch (e) {
      return 'حُفظ الاسم هنا فقط. ${shopError(e)}';
    }
  }

  /// Saves «طريقة الدفع» (keeps the other billing columns). Read-only mode
  /// blocks it like the other hub writes here; a preview only shows it.
  Future<void> _setPayKind(String kind) async {
    if (blockedByReadOnly(context, 'money.edit')) return;
    if (_preview) {
      setState(() => _bill = {...?_bill, 'kind': kind});
      return _previewToast();
    }
    setState(() => _busy = true);
    try {
      await widget.hub!.from('billing').upsert({
        'shop_id': widget.shop.id,
        'kind': kind,
        if (_pkg?.priceFor(kind) case final price?) ...{
          'amount': price,
          'currency': _pkg!.plan.currency,
        },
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
      if (_mayMembers) _members = await l.members(_shopId);
      if (HubPrefs.canAny(const ['shop.status', 'devices.decide'])) {
        _presence = await l.presence();
      }
      if (HubPrefs.can('shop.status')) _events = await l.authEvents();
      _connected = true;
      _error = null;
    } catch (e) {
      _error = shopError(e);
    }
    if (_connected) {
      await _reloadTools(l);
      if (HubPrefs.can('care.push')) {
        _pushCount = (await l.pushTokens(_shopId)).length;
      }
      // Fills «↶ تراجع» from the hub's log once per run (REFERENCE §35).
      if (HubPrefs.admin && !UndoStack.of(widget.shop.id).seeded) {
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
    if (!_mayTools) return;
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
    if (_connected) unawaited(_linkPush());
    await _syncPackage();
  }

  Future<String?> _enterCode(String code) async {
    final e = await _link!.enterCode(code);
    if (e == null) {
      await _reload();
      if (_connected) unawaited(_linkPush());
      await _syncPackage();
    }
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
                      if (_connected || !HubPrefs.admin)
                        ..._body()
                      else
                        _connectPanel(),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  // ---------- header ----------
  bool get _mayMembers => HubPrefs.canAny(const [
    'members.requests',
    'members.edit',
    'members.block',
  ]);
  bool get _mayTools =>
      HubPrefs.canAny(const ['tools.switches', 'tools.package']);

  /// One of an employee's buttons that needs the shop's own server.
  bool _live(String key) => _connected && HubPrefs.can(key);

  /// The tabs this person has something in (indexes of [shopTabLabels]).
  List<int> get _tabs => HubPrefs.admin
      ? const [0, 1, 2]
      : [
          if (_subscriptionTab().isNotEmpty) 0,
          if (_connected && _mayMembers) 1,
          if (_moreTab().isNotEmpty) 2,
        ];

  /// (label, color, filled) of the shop's license state.
  (String, Color, bool) _status() {
    if (!_connected) return ('غير متصل', HubColors.outline, false);
    final l = _lic ?? const {};
    // An employee without «حالة المحل» is not told the licence.
    if (!l.containsKey('active')) return ('متصل', HubColors.sage, false);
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
      if (_pkg != null)
        _pkg!.custom ? 'باقة مخصصة' : 'الباقة ${_pkg!.plan.name}'
      else if (planAr != null)
        'خطة $planAr',
      ?payKindName(_bill?['kind']),
      if (_connected && l['type'] != null)
        l['type'] == 'until' && until != null ? 'لحد ${dmy(until)}' : 'دائم',
      if (s.pilot) 'محل تجربة',
      if (s.maintenance) 'صيانة',
    ].join(' · ');
  }

  Widget _header() {
    final (label, color, filled) = _status();
    return PageHead(
      '${_shopData['name']}',
      meta: _subLine(),
      leading: widget.showBack ? BackCircle(onTap: _back) : null,
      end: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_connected && HubPrefs.admin) _undoArrows(),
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

  List<Widget> _body() {
    final tabs = _tabs;
    if (tabs.isEmpty) {
      return [
        if (_busy) LinearProgressIndicator(minHeight: 2),
        Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Text(
            _busy ? 'جارٍ التحميل…' : _error ?? 'لا شيء لك في هذا المحل بعد',
            textAlign: TextAlign.center,
            style: mutedStyle,
          ),
        ),
      ];
    }
    final at = tabs.contains(_tab) ? tabs.indexOf(_tab) : 0;
    return [
      LineTabs(
        labels: [for (final t in tabs) shopTabLabels[t]],
        index: at,
        onTap: (i) => setState(() => _tab = tabs[i]),
        trailing: _openAppButton(),
      ),
      if (_busy) ...[
        LinearProgressIndicator(minHeight: 2),
        SizedBox(height: 10),
      ],
      if (_error != null)
        Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            _error!,
            style: TextStyle(color: HubColors.danger, fontSize: 12.5),
          ),
        ),
      FingerPager(
        key: const ValueKey('shopTabs'),
        tall: true,
        gap: 32,
        index: at,
        count: tabs.length,
        onChanged: (i) => setState(() => _tab = tabs[i]),
        builder: (_, i) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: switch (tabs[i]) {
            0 => _subscriptionTab(),
            1 => [_membersTab()],
            _ => _moreTab(),
          },
        ),
      ),
    ];
  }

  Widget? _openAppButton() {
    final url = shopWebApps[widget.shop.id];
    if (url == null) return null;
    return Padding(
      padding: EdgeInsets.only(bottom: 6),
      child: OutlinedButton(
        key: const ValueKey('open_app'),
        onPressed: () => launchUrl(Uri.parse(url)),
        style: OutlinedButton.styleFrom(
          foregroundColor: HubColors.sand,
          side: BorderSide(color: HubColors.sand),
          shape: const StadiumBorder(),
          padding: EdgeInsets.symmetric(horizontal: 14),
          minimumSize: Size(0, 30),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text('فتح التطبيق', style: TextStyle(fontSize: 12.5)),
      ),
    );
  }

  // ---------- الاشتراك ----------
  ShopToolsTab _tools(
    Set<ShopToolsPart> parts, {
    bool outsidePackages = false,
  }) => ShopToolsTab(
    parts: parts,
    outsidePackages: outsidePackages,
    embedded: true,
    country: _country,
    onSetLimits: (key, l) => _write(
      (k) => k.setFeatureLimits(_shopId, key, l.version, l.values),
      'حُفظت حدود النسخة',
    ),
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
    onSetPlan: _setPlan,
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

  Future<void> _setPlan(String? plan) async {
    if (plan != 'trial') {
      return _write((k) => k.setPlan(_shopId, plan), 'حُفظت الخطة');
    }
    // «تجربة»: open for the days the developer picks, then the license
    // date locks it (the shop server's license_ok).
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String dayPlus(int n) =>
        dayOf(DateTime(now.year, now.month, now.day + n).toIso8601String());
    final pick = await pickSheet(
      context,
      title: 'مدة التجربة',
      sub: 'تنتهي تلقائياً، ثم يُقفل الحفظ حتى يدفع',
      options: [
        for (final n in ShopToolsTab.trialChoices)
          ('$n', daysAr(n), 'حتى ${dmy(dayPlus(n))}'),
        ('date', 'لتاريخ…', 'تختاره'),
      ],
    );
    if (pick == null || !mounted) return;
    String until;
    if (pick == 'date') {
      final d = await showDatePicker(
        context: context,
        initialDate: today.add(const Duration(days: ShopToolsTab.trialDays)),
        firstDate: today.add(const Duration(days: 1)),
        lastDate: today.add(const Duration(days: 366)),
      );
      if (d == null || !mounted) return;
      until = dayOf(d.toIso8601String());
    } else {
      until = dayPlus(int.parse(pick));
    }
    final n = DateTime.parse(until).difference(today).inDays;
    // With a package: the trial can keep it (its tools and limits only).
    var keepPkg = false;
    if (_pkg != null) {
      final what = await pickSheet(
        context,
        title: 'ماذا تفتح التجربة؟',
        options: [
          (
            'pkg',
            _pkg!.custom ? 'الباقة المخصصة' : 'باقة ${_pkg!.plan.name}',
            'تبقى الباقة بأدواتها وحدودها',
          ),
          ('all', 'كل شيء مفتوح', 'تُلغى الباقة وحدودها'),
        ],
      );
      if (what == null || !mounted) return;
      keepPkg = what == 'pkg';
    }
    final opens = !keepPkg
        ? 'يصبح كل شيء مفتوحاً'
        : _pkg!.custom
        ? 'تبقى الباقة المخصصة مفتوحة'
        : 'تبقى باقة ${_pkg!.plan.name} مفتوحة';
    if (!await confirmDialog(
      context,
      'تجربة ${daysAr(n)}',
      '$opens لهذا المحل حتى ${dmy(until)}، وبعدها يُقفل الحفظ '
          'حتى يدفع. سيصبح تاريخ انتهاء الترخيص ${dmy(until)}.',
    )) {
      return;
    }
    await _write((k) async {
      if (_pkg != null && !keepPkg) {
        // The trial opens everything: drop the package and its switches.
        await widget.hub!
            .from('shop_plans')
            .delete()
            .eq('shop_id', widget.shop.id);
        for (final f in (_features?['features'] as List? ?? const [])) {
          if ((f as Map)['state'] != 'auto') {
            await k.setFeature(_shopId, f['key'] as String, 'auto');
          }
          if (((f['limits'] as Map?)?['values'] as Map? ?? const {})
              .isNotEmpty) {
            await k.setFeatureLimits(
              _shopId,
              f['key'] as String,
              null,
              const {},
            );
          }
        }
        await k.setStaffLimit(_shopId, null);
        _pkg = null;
      }
      await k.setPlan(_shopId, 'trial');
      await k.setLicense(
        _shopId,
        type: 'until',
        until: until,
        active: true,
        note: 'تجربة ${daysAr(n)}',
      );
    }, 'أصبحت تجربة ${daysAr(n)}، حتى ${dmy(until)}');
  }

  /// «أنهِ التجربة»: the plan stops being «تجربة» (the package, if any,
  /// stays). The licence date is left as it is: extend it from «الترخيص».
  Future<void> _endTrial() async {
    if (!await confirmDialog(
      context,
      'إنهاء التجربة؟',
      _pkg == null
          ? 'تُقفل الأدوات إلا ما تفتحه أو تختار له باقة. تاريخ الترخيص لا يتغيّر، مدّده من «الترخيص والدفع».'
          : 'تبقى الباقة كما هي. تاريخ الترخيص لا يتغيّر، مدّده من «الترخيص والدفع».',
    )) {
      return;
    }
    await _write((k) => k.setPlan(_shopId, null), 'انتهت التجربة');
  }

  /// «تصفير كامل لبيانات المحل» (the developer's alone): what goes and what
  /// stays, a full copy first if he wants, «تصفير» typed, then the shop
  /// server's `storage_reset`.
  Future<void> _resetData() async {
    if (_preview) return _previewToast();
    if (blockedByReadOnly(context) || _link == null) return;
    final name = widget.shop.name;
    final step = await showDialog<ShopResetStep>(
      context: context,
      builder: (_) => ShopResetIntro(shopName: name),
    );
    if (step == null || !mounted) return;
    if (step == ShopResetStep.backupFirst) {
      setState(() => _busy = true);
      try {
        final data = await _link!.export(_shopId);
        final day = DateTime.now().toIso8601String().split('T').first;
        final path = await saveTextFile('gold-shop-${widget.shop.id}-$day.json', data);
        _toast('حُفظت النسخة: $path');
      } catch (e) {
        if (mounted) setState(() => _busy = false);
        _toast('لم تُحفظ النسخة، ولم يُصفَّر شيء (${shopError(e)})');
        return;
      }
      if (!mounted) return;
      setState(() => _busy = false);
    }
    final typed = await showDialog<bool>(
      context: context,
      builder: (_) => ShopResetTyped(shopName: name),
    );
    if (typed != true || !mounted) return;
    if (HubSecurity.secureConfirm &&
        !await HubSecurity.verify(context, 'أكّد: تصفير بيانات $name')) {
      _toast('لم يتم التأكيد، ولم يُنفَّذ شيء');
      return;
    }
    await _write((k) => k.resetShopData(_shopId), 'صُفّرت بيانات «$name»');
  }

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

    final admin = HubPrefs.admin, can = HubPrefs.can;
    final permanent = type != 'until';
    final licence = [
      if (admin)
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
                  options: payKinds,
                  selected: '${_bill?['kind'] ?? ''}',
                  enabled: !_busy,
                  onTap: _setPayKind,
                ),
                if (_bill?['kind'] == 'yearly')
                  Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'محفوظ قديم: اشتراك سنوي · اختر أحد الخيارين',
                      style: mutedStyle.copyWith(color: HubColors.warn),
                    ),
                  ),
              ],
            ),
          ),
          if (can('money.view'))
          DRow(
            key: ValueKey('priceRow'),
            title: _priceTitle,
            sub: price == null ? 'لم يُكتب · اضغط لكتابته' : money(price, cur),
            onTap: _busy || !can('money.edit') ? null : _editPrice,
            end: [
              if (can('money.edit'))
                ActText('تعديل', onTap: _busy ? null : _editPrice),
            ],
          ),
          if (can('money.view'))
          DRow(
            key: ValueKey('paidRow'),
            title: 'المدفوع',
            sub: [
              money(paid, cur),
              if (lastPay != null)
                'آخر دفعة ${dmy(lastPay['paid_on'])}'
                    '${'${lastPay['paid_via'] ?? ''}'.isEmpty ? '' : ' · ${lastPay['paid_via']}'}',
            ].join(' · '),
            end: [
              if (can('money.pay')) ActText('سجّل دفعة', onTap: _recordPayment),
            ],
          ),
          if (can('money.view'))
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
          if (admin ||
          l['type'] != null &&
              HubPrefs.canAny(const ['license.extend', 'money.view']))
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
              // Only the admin changes a permanent licence.
              if (admin || can('license.extend') && !permanent)
              OutlinePill(
                'تمديد',
                key: ValueKey('extend'),
                small: true,
                onPressed: _busy ? null : () => _extendSheet(until),
              ),
            ],
          ),
          if (can('money.view'))
          DRow(
            key: ValueKey('paymentRow'),
            title: 'الدفعة الجاية',
            sub: _bill == null || due == null
                ? 'لا يوجد موعد محدد · اضغط لتحديده'
                : due < 0
                ? '${dmy(_bill!['next_due'])} · متأخرة ${-due} يوم'
                : '${dmy(_bill!['next_due'])} · باقي $due يوم',
            subColor: due != null && due < 0 ? HubColors.danger : null,
            onTap: can('money.pay') ? _editDue : null,
            end: [
              if (can('money.pay')) ActText('سجّل دفعة', onTap: _recordPayment),
            ],
          ),
          if (admin || _live('care.push'))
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
          if (admin || _live('license.extend'))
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
    ];
    return [
      if (_plans.isEmpty) ...[
        if (admin) _tools({ShopToolsPart.plan}),
      ] else if (admin || _live('tools.package'))
        ShopPlanCard(
          plans: _market,
          current: _pkg,
          country: _country,
          serverPlan: ShopToolsTab.planName(_features?['plan'] as String?),
          busy: _busy,
          pending:
              _features != null &&
              (_switchChanges.isNotEmpty ||
                  _limitChanges.isNotEmpty ||
                  _staffPending),
          onPick: _pickPackage,
          onCustom: _customPackage,
          onApply: () => _applyPackage('طُبّقت الباقة'),
          onTrial: admin ? () => _setPlan('trial') : null,
          onEndTrial: admin && _features?['plan'] == 'trial' ? _endTrial : null,
          onPrice: can('money.edit') ? _packagePrice : null,
          onLimit: _packageLimit,
        ),
      if ((_preview || _connected) && _mayTools)
        KaratsCard(
          link: _preview ? null : _link,
          shopId: _shopId,
          preview: const KaratRules(
            manual: true,
            enabled: {21, 18, 12},
            planCount: 5,
            all: [24, 22, 21, 18, 14, 12],
          ),
        ),
      if (licence.isNotEmpty)
        Sec(
          key: ValueKey('licenseCard'),
          title: 'الترخيص والدفع',
          children: licence,
        ),
      if (can('shop.info'))
      ShopDataCard(
        data: _shopData,
        country: _country,
        onMoveCountry: admin && !_busy ? _moveCountry : null,
        dates: [
          if (DateTime.tryParse('${_lic?['created_at'] ?? ''}') case final d?)
            ('تاريخ إنشاء المحل', d),
          if (DateTime.tryParse('${_data['created_at'] ?? ''}') ??
                  widget.shop.createdAt
              case final d?)
            ('تاريخ الانضمام إلى القاعدة', d),
        ],
        onEdit: _busy ? null : _editData,
        onOpenMap: (u) =>
            launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication),
      ),
      if (!admin && (!_connected || !_mayTools))
        ...const []
      else if (_pkg == null)
        _tools({ShopToolsPart.tools})
      else ...[
        ...featureSections(
          shopPage: true,
          valueOf: (f) => _realOpen(f) ?? _pkg!.features.contains(f.key),
          onChanged: _busy ? null : _packageFeature,
          noteOf: _featureNote,
        ),
        _tools({ShopToolsPart.tools}, outsidePackages: true),
      ],
    ];
  }

  /// After a monthly payment: moves the due date and the license one month.
  Future<void> _renewMonth() async {
    final end = nextMonthlyEnd(
      DateTime.tryParse('${_bill?['next_due'] ?? ''}'),
      DateTime.now(),
    );
    final day = dayOf(end.toIso8601String());
    if (!mounted ||
        !await confirmDialog(
          context,
          'تجديد الاشتراك',
          'يصبح الاشتراك سارياً حتى ${dmy(day)}.',
        )) {
      return;
    }
    await _saveBill(
      {'next_due': day},
      'جُدّد الاشتراك حتى ${dmy(day)}',
      key: 'money.pay',
    );
    if (!HubPrefs.can('license.extend')) {
      return _toast('سُجّل الموعد الجديد. تمديد الترخيص نفسه للمدير');
    }
    await _write(
      (k) => k.setLicense(
        _shopId,
        type: 'until',
        until: day,
        active: true,
        note: 'اشتراك شهري',
      ),
      'جُدّد الاشتراك حتى ${dmy(day)}',
    );
  }

  Future<void> _recordPayment() async {
    if (_preview) return _previewToast();
    if (await recordPayment(context, widget.hub, widget.shop, _bill)) {
      await _loadBill();
      _toast('سُجّلت الدفعة');
      if (_bill?['kind'] == 'monthly') await _renewMonth();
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
        if (HubPrefs.admin) ('permanent', 'دائم', 'بلا نهاية'),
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
    final base = DateTime.tryParse(until ?? '') ?? now;
    final d = await showDatePicker(
      context: context,
      initialDate:
          DateTime.tryParse(until ?? '') ?? now.add(Duration(days: 30)),
      firstDate: now,
      lastDate: HubPrefs.admin
          ? DateTime(now.year + 10)
          : (base.isBefore(now) ? now : base).add(const Duration(days: 365)),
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

  Future<void> _ownerMessage(String now) async {
    final r = await ownerMessageDialog(context, now);
    if (r == null || !mounted) return;
    if (_preview) return _previewToast();
    final l = _link;
    if (l == null) return;
    setState(() => _busy = true);
    var old = false;
    try {
      await l.setOwnerMessage(_shopId, r.text, minutes: r.minutes);
      await _reload();
      _toast(
        r.minutes == null
            ? 'حُفظت الرسالة'
            : 'حُفظت الرسالة لمدة ${minutesAr(r.minutes!)}',
      );
    } on MessageTimeUnsupported {
      old = true;
    } catch (e) {
      _toast(shopError(e));
    }
    if (mounted) setState(() => _busy = false);
    // An older server: he decides, the time is never dropped quietly.
    if (old &&
        mounted &&
        await confirmDialog(
          context,
          'الإرسال بلا مدة؟',
          'سيرفر هذا المحل لا يدعم مدة الرسالة بعد، ولم يُحفظ شيء. '
              'هل تُرسل الرسالة بلا مدة، فتبقى ظاهرة حتى تمسحها؟',
        )) {
      await _write((k) => k.setOwnerMessage(_shopId, r.text), 'حُفظت الرسالة');
    }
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
    final msgUntil = DateTime.tryParse('${l['owner_message_until'] ?? ''}');
    final theme = l['active_theme'];
    final online = _presence.where((p) => p['online'] == true).length;

    Widget fold(int i, Widget child, {String? note}) => Fold(
      key: ValueKey('more_$i'),
      title: shopMoreSections[i],
      note: note,
      initiallyOpen: _openMore == i,
      child: child,
    );

    final admin = HubPrefs.admin, can = HubPrefs.can;
    final rows = <Widget>[
          if (_live('shop.status'))
          fold(0, _activity(), note: '$online متصلين'),
          if (_live('shop.status'))
          fold(1, _signIns(), note: '${_events.length}'),
          if (admin)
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
                  if (shopWebApps[widget.shop.id] case final app? when widget.shop.id != 'dar_dahab')
                    Padding(
                      padding: const EdgeInsets.fromLTRB(13, 0, 13, 0),
                      child: WebRollbackPanel(
                        appUrl: app,
                        link: _preview ? null : _link,
                        minBuild: _minBuild,
                        onChanged: _reload,
                        preview: _preview ? (current: (version: '1.3.34', build: 48), previous: (version: '1.3.33', build: 47), skip: 0) : null,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (can('care.backup'))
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
          if (_live('shop.message'))
          fold(
            4,
            DRow(
              key: ValueKey('ownerMessageRow'),
              title: msg.isEmpty ? 'لا توجد رسالة' : msg,
              sub: msg.isEmpty
                  ? 'تظهر لصاحب المحل في التطبيق'
                  : msgUntil == null
                  ? 'ظاهرة الآن، بلا نهاية'
                  : 'ظاهرة حتى ${untilAr(msgUntil, DateTime.now())}',
              end: [
                ActText(
                  'عدّل',
                  onTap: _busy
                      ? null
                      : () => _ownerMessage(msg),
                ),
              ],
            ),
          ),
          if (can('shop.notes'))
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
          if (admin)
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
          if (_live('shop.theme'))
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
          if (_live('tools.news'))
          fold(
            8,
            ShopWhatsNewPanel(
              link: _link,
              shopId: _shopId,
              preview: _preview ? previewWhatsNew : null,
            ),
          ),
          if (can('money.view'))
          fold(9, ShopReceiptsTab(shop: widget.shop, hub: widget.hub)),
          if (can('shop.notes'))
          fold(10, ShopVisitsTab(shop: widget.shop, hub: widget.hub)),
    ];
    return [
      if (rows.isNotEmpty) Sec(key: ValueKey('moreCard'), children: rows),
      if (admin)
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
            key: const ValueKey('shopReset'),
            title: 'تصفير كامل لبيانات المحل',
            sub: 'يمسح المبيعات والزبائن والمخزون، ويُبقي المحل والموظفين',
            end: [
              OutlinePill(
                'صفّر',
                small: true,
                danger: true,
                onPressed: _busy ? null : _resetData,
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
          // Only the admin removes anything from it.
          delete: !HubPrefs.admin
              ? null
              : (id) async =>
                    _preview ? _previewToast() : l!.deleteActivity(_shopId, id),
          clear: !HubPrefs.admin
              ? null
              : (before) async => _preview
                    ? _previewToast()
                    : l!.clearActivity(_shopId, before),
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
    const kinds = ['all', 'ok', 'bad'];
    List<Map<String, dynamic>> shown(String f) => [
      for (final e in _events)
        if (f == 'all' || (f == 'ok') == (e['outcome'] == 'success')) e,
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
        FingerPager(
          key: const ValueKey('evfPager'),
          clip: true,
          index: kinds.indexOf(_evf),
          count: kinds.length,
          onChanged: (i) => setState(() => _evf = kinds[i]),
          builder: (_, i) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (shown(kinds[i]).isEmpty) _divided(DRow(title: 'السجل فاضي')),
              for (final e in shown(kinds[i]))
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
