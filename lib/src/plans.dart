import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shell/ui.dart';
import 'theme.dart';
import 'tool_screens_2.dart' show ToolFrame2, askForm, muted;
import 'widgets.dart';

/// One feature of the packages (the fees file, 2026-12-25).
class PlanFeature {
  const PlanFeature(
    this.key,
    this.title, {
    this.server,
    this.built = true,
    this.always = false,
  });
  final String key, title;

  /// Switch of the shop's server (admin_set_feature) that really opens or
  /// closes it; null = the shop app has no lock for it yet.
  final String? server;

  /// False: not in the shop app yet.
  final bool built;

  /// Never locked in the shop app (the calculation, rights, support).
  final bool always;
}

const planFeatureGroups = <(String, List<PlanFeature>)>[
  (
    'مزايا الأساسية',
    [
      PlanFeature('calc', 'الحسبة الكاملة: بيع وشراء وتبديل', always: true),
      PlanFeature('drafts', 'المسودات والأسعار اليومية', server: 'sale_drafts'),
      PlanFeature('zakat', 'حاسبة زكاة الذهب', server: 'zakat'),
      PlanFeature('qr', 'باركود ورمز QR لكل قطعة', server: 'piece_qr'),
      PlanFeature('reports', 'التقارير بالغرام', server: 'reports'),
      PlanFeature('customers', 'سجل العملاء والديون', server: 'customers'),
      PlanFeature('whatsapp', 'الفواتير عبر واتساب', server: 'whatsapp'),
      // The app writes the code only on the sample account's invoices so far.
      PlanFeature(
        'zatca',
        'الفوترة الإلكترونية ZATCA',
        server: 'zatca',
        built: false,
      ),
      PlanFeature('permissions', 'الصلاحيات والنسخ الاحتياطي', always: true),
      PlanFeature('support', 'الدعم الفني', always: true),
    ],
  ),
  (
    'مزايا الاحترافية',
    [
      PlanFeature('stock', 'المخزون بالقطعة', server: 'display_pieces'),
      PlanFeature('stickers', 'طباعة الملصقات', server: 'stickers'),
      PlanFeature('scrap', 'حساب الكسر', server: 'scrap'),
      PlanFeature('cashbox', 'إدارة الصندوق اليومي', server: 'cashbox'),
      PlanFeature(
        'compare',
        'الأفرع ومقارنة أدائها',
        server: 'branches',
      ),
    ],
  ),
  (
    'مزايا الشاملة',
    [
      PlanFeature('expenses', 'المصروفات ودراسات الجدوى', server: 'expenses'),
      PlanFeature(
        'transfer',
        'نقل البضاعة بين الفروع',
        server: 'branch_transfer',
      ),
      PlanFeature('owner_panel', 'لوحة المالك', server: 'owner_panel'),
      PlanFeature('priority_support', 'دعم أولوية', always: true),
    ],
  ),
  (
    'مزايا الماسية',
    [
      PlanFeature('shield', 'الدرع الذهبي', server: 'shield'),
      PlanFeature('showcase', 'المعرض الحي', server: 'showcase'),
      PlanFeature('album', 'الألبوم الخاص', server: 'album'),
      PlanFeature('vip', 'كبار العملاء', server: 'vip'),
      PlanFeature('expert_eye', 'القطع الراكدة', server: 'expert_eye'),
      PlanFeature('seasons', 'بوصلة المواسم', server: 'seasons'),
      PlanFeature('opportunity', 'تنبيه السعر', server: 'opportunity'),
      PlanFeature('wealth', 'ميزان الثروة', server: 'wealth'),
    ],
  ),
  (
    'أدوات إضافية',
    [
      PlanFeature(
        'auto_prices',
        'تحديث الأسعار التلقائي',
        server: 'auto_prices',
      ),
      PlanFeature('workshop', 'الورشة', server: 'workshop'),
      PlanFeature('custom_orders', 'طلبات التفصيل', server: 'custom_orders'),
      PlanFeature('repairs', 'التصليح', server: 'repairs'),
      PlanFeature('price_alerts', 'تنبيه حركة السعر', server: 'price_alerts'),
      PlanFeature(
        'settings_tools',
        'أدوات الإعدادات',
        server: 'settings_tools',
      ),
    ],
  ),
];

/// Switches of the shop's server that some package decides.
final packageServerKeys = <String>{
  for (final (_, list) in planFeatureGroups)
    for (final f in list) ?f.server,
};

/// Limits of a package, in order; a missing value = no limit.
const planLimits = <(String, String)>[
  ('branches', 'الفروع'),
  ('users', 'المستخدمون'),
  ('pieces', 'القطع'),
  ('groups', 'المجموعات'),
  ('karats', 'العيارات'),
  ('workshops', 'الورشات'),
];

/// Limits the shop's server enforces: package limit → (switch, its number).
/// Staff has its own call.
const planServerLimits = <String, (String, String)>{
  'branches': ('branches', 'branches'),
  'pieces': ('display_pieces', 'pieces'),
  'groups': ('display_pieces', 'categories'),
  'karats': ('shop_limits', 'karats'),
  'workshops': ('workshop', 'workshops'),
};

double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');

/// Limits as saved: whole numbers only, the rest dropped.
Map<String, int> _limits(Object? v) => {
  for (final MapEntry(:key, :value) in (v as Map? ?? const {}).entries)
    if (value is num) '$key': value.toInt(),
};

/// 10320 → «10,320».
String planNumber(num? v) {
  if (v == null) return '—';
  final whole = v == v.roundToDouble();
  final s = whole ? '${v.toInt()}' : v.toStringAsFixed(2);
  return s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
}

String currencyAr(String c) => switch (c) {
  'SAR' => 'ر.س',
  'SYP' => 'ل.س',
  'USD' => r'$',
  _ => c,
};

String limitText(String key, int? n) => switch ((key, n)) {
  ('karats', null) => 'الجميع',
  (_, null) => 'بلا حد',
  ('users', final n) => 'المالك + $n',
  (_, final n) => planNumber(n),
};

/// Reads a typed whole number («2,000» too). Empty = no limit.
/// Returns null when it is not a number.
(int?,)? parseLimit(String t) {
  final s = t.replaceAll(RegExp(r'[,\s]'), '');
  if (s.isEmpty) return (null,);
  final n = int.tryParse(s);
  return n == null || n < 0 ? null : (n,);
}

class Plan {
  const Plan({
    required this.id,
    required this.name,
    this.desc = '',
    this.currency = 'SAR',
    this.monthBase,
    this.month,
    this.lifeBase,
    this.life,
    this.limits = const {},
    this.features = const {},
    this.market,
  });
  final String id, name, desc, currency;

  /// Whose shops choose it: 'SA' or 'SY' (hub v026). Null = the hub's server
  /// does not know markets yet, so every shop sees it, as before.
  final String? market;
  final double? monthBase, month, lifeBase, life;
  final Map<String, int> limits;
  final Set<String> features;

  factory Plan.fromRow(Map<String, dynamic> r) => Plan(
    id: r['id'] as String,
    name: r['name'] as String,
    desc: (r['description'] ?? '') as String,
    currency: (r['currency'] ?? 'SAR') as String,
    monthBase: _num(r['month_base']),
    month: _num(r['month_price']),
    lifeBase: _num(r['life_base']),
    life: _num(r['life_price']),
    limits: _limits(r['limits']),
    features: {...?(r['features'] as List?)?.cast<String>()},
    market: r['market'] as String?,
  );

  /// Pure: is it for shops of [country]?
  bool fits(String country) => market == null || market == planMarket(country);
}

/// The market of a shop: Syria's packages for Syria, the Saudi ones otherwise.
String planMarket(String country) => country == 'SY' ? 'SY' : 'SA';

/// Pure: the packages a shop of [country] chooses from.
List<Plan> plansFor(List<Plan> plans, String country) => [
  for (final p in plans)
    if (p.fits(country)) p,
];

/// «باقات السوق …», in the order of the page.
const planMarkets = [
  ('SA', 'باقات السوق السعودي'),
  ('SY', 'باقات السوق السوري'),
];

/// The package of one shop: the catalog's values, or its own when [custom].
class ShopPlan {
  const ShopPlan({
    required this.plan,
    required this.custom,
    required this.month,
    required this.life,
    required this.limits,
    required this.features,
  });
  final Plan plan;
  final bool custom;
  final double? month, life;
  final Map<String, int> limits;
  final Set<String> features;

  factory ShopPlan.of(Plan p) => ShopPlan(
    plan: p,
    custom: false,
    month: p.month,
    life: p.life,
    limits: p.limits,
    features: p.features,
  );

  /// Null when the shop has no package (or its package is unknown).
  static ShopPlan? fromRow(Map<String, dynamic>? r, List<Plan> plans) {
    final p = plans.where((p) => p.id == r?['plan_id']).firstOrNull;
    if (r == null || p == null) return null;
    if (r['custom'] != true) return ShopPlan.of(p);
    return ShopPlan(
      plan: p,
      custom: true,
      month: _num(r['month_price']),
      life: _num(r['life_price']),
      limits: _limits(r['limits']),
      features: {...?(r['features'] as List?)?.cast<String>()},
    );
  }

  /// The same package with something of its own.
  ShopPlan customized({
    double? month,
    double? life,
    Map<String, int>? limits,
    Set<String>? features,
  }) => ShopPlan(
    plan: plan,
    custom: true,
    month: month ?? this.month,
    life: life ?? this.life,
    limits: limits ?? this.limits,
    features: features ?? this.features,
  );

  Map<String, dynamic> toRow(String shopId) => {
    'shop_id': shopId,
    'plan_id': plan.id,
    'custom': custom,
    'month_price': custom ? month : null,
    'life_price': custom ? life : null,
    'limits': custom ? limits : null,
    'features': custom ? features.toList() : null,
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  };

  /// Price for a way of paying (`billing.kind`), null when not known.
  double? priceFor(Object? kind) => switch (kind) {
    'monthly' => month,
    'once' => life,
    _ => null,
  };
}

/// Pure: the switches of the shop's server that differ from [p]
/// (key → 'on' / 'off'). Only keys this server knows ([features] is its
/// admin_features answer).
Map<String, String> planSwitchChanges(
  ShopPlan p,
  Map<String, dynamic>? features,
) {
  final known = {
    for (final f in (features?['features'] as List? ?? const []))
      (f as Map)['key'] as String: f,
  };
  final out = <String, String>{};
  for (final (_, list) in planFeatureGroups) {
    for (final f in list) {
      final s = known[f.server];
      if (s == null) continue;
      final want = p.features.contains(f.key) ? 'on' : 'off';
      if (s['state'] != want) out[f.server!] = want;
    }
  }
  return out;
}

Map<String, int?> _savedLimits(Map f) => {
  for (final MapEntry(:key, :value)
      in ((f['limits'] as Map?)?['values'] as Map? ?? const {}).entries)
    if (value is num) '$key': value.toInt(),
};

/// Pure: the limits of the shop's server that differ from [p], as whole new
/// values per switch (what the package does not set stays as it is).
Map<String, Map<String, int?>> planLimitChanges(
  ShopPlan p,
  Map<String, dynamic>? features,
) {
  final out = <String, Map<String, int?>>{};
  for (final f in (features?['features'] as List? ?? const []).cast<Map>()) {
    final keys = f['limit_keys'] as List? ?? const [];
    final saved = _savedLimits(f), next = {...saved};
    for (final MapEntry(:key, value: (tool, what))
        in planServerLimits.entries) {
      if (tool != f['key'] || !keys.contains(what)) continue;
      final v = p.limits[key];
      v == null ? next.remove(what) : next[what] = v;
    }
    if (!mapEquals(saved, next)) out[f['key'] as String] = next;
  }
  return out;
}

/// Pure: the package limits as the shop's server has them now; a limit it
/// does not know is left out of both sets.
({Map<String, int> values, Set<String> known}) serverPlanLimits(
  Map<String, dynamic>? features,
) {
  final values = <String, int>{}, known = <String>{};
  for (final f in (features?['features'] as List? ?? const []).cast<Map>()) {
    for (final MapEntry(:key, value: (tool, what))
        in planServerLimits.entries) {
      if (tool != f['key'] ||
          !(f['limit_keys'] as List? ?? const []).contains(what)) {
        continue;
      }
      known.add(key);
      final v = _savedLimits(f)[what];
      if (v != null) values[key] = v;
    }
  }
  return (values: values, known: known);
}

/// The day one month later; the 31st becomes the last day of a short month.
DateTime addMonth(DateTime d) {
  final last = DateTime(d.year, d.month + 2, 0).day;
  return DateTime(d.year, d.month + 1, d.day > last ? last : d.day);
}

/// Pure: end of the month just paid: from the old end while it is still
/// running, from today when it has passed.
DateTime nextMonthlyEnd(DateTime? due, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return addMonth(due == null || due.isBefore(today) ? today : due);
}

/// A Google Maps link («share» links and long ones).
bool isGoogleMapsUrl(String s) {
  final u = Uri.tryParse(s.trim());
  if (u == null || u.scheme != 'https') return false;
  final h = u.host;
  if (h == 'maps.app.goo.gl') return true;
  if (h == 'goo.gl') return u.path.startsWith('/maps');
  if (RegExp(r'^maps\.google\.[a-z.]{2,6}$').hasMatch(h)) return true;
  return RegExp(r'^(www\.)?google\.[a-z.]{2,6}$').hasMatch(h) &&
      u.path.startsWith('/maps');
}

/// Packages in the hub's database; [db] null = sample data in memory.
class PlanStore {
  PlanStore(this.db);
  final SupabaseClient? db;

  Future<List<Plan>> load() async {
    if (db == null) return [...previewPlans, ...previewSyrianPlans];
    final r = await db!
        .from('plans')
        .select()
        .order('sort')
        .order('created_at');
    return [for (final x in r) Plan.fromRow(x)];
  }

  Future<void> update(String id, Map<String, dynamic> values) async {
    if (db == null) return;
    await db!
        .from('plans')
        .update({
          ...values,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id);
    await _log('edit_plan', {'plan': id, 'fields': values.keys.toList()});
  }

  /// False: the hub's server is older than v026 (no markets).
  Future<bool> hasMarkets() async {
    if (db == null) return true;
    try {
      await db!.from('plans').select('market').limit(1);
      return true;
    } on PostgrestException catch (e) {
      if (e.code == '42703') return false;
      rethrow;
    }
  }

  /// [market] null: a server without markets.
  Future<void> add(String name, [String? market]) async {
    if (db == null) return;
    await db!.from('plans').insert({
      'name': name,
      'market': ?market,
      if (market == 'SY') 'currency': 'USD',
    });
    await _log('add_plan', {'name': name, 'market': ?market});
  }

  Future<void> remove(Plan p) async {
    if (db == null) return;
    await db!.from('plans').delete().eq('id', p.id);
    await _log('delete_plan', {'name': p.name});
  }

  Future<void> _log(String action, Map<String, dynamic> detail) async {
    try {
      await db!.from('audit_log').insert({'action': action, 'detail': detail});
    } catch (_) {}
  }
}

/// The four packages as v012 seeds them (previews and tests).
final previewPlans = () {
  Set<String> upTo(int n) => {
    for (final (_, l) in planFeatureGroups.take(n))
      for (final f in l) f.key,
    if (n > 1) 'settings_tools',
  };
  Plan p(
    String id,
    String name,
    String desc,
    List<double> m,
    List<int?> l,
    int n,
  ) => Plan(
    id: id,
    name: name,
    desc: desc,
    monthBase: m[0],
    month: m[1],
    lifeBase: m[2],
    life: m[3],
    limits: {
      for (var i = 0; i < l.length; i++)
        if (l[i] != null) planLimits[i].$1: l[i]!,
    },
    features: upTo(n),
    market: 'SA',
  );
  return [
    p(
      'basic',
      'الأساسية',
      'الحسبة الكاملة والفواتير والعملاء',
      [199, 149, 8900, 7120],
      [1, 2, 1000, 5, 2, 5],
      1,
    ),
    p(
      'pro',
      'الاحترافية',
      'تضيف المخزون بالقطعة والصندوق اليومي',
      [299, 249, 12900, 10320],
      [3, 6, 2000, 10, 5, 12],
      2,
    ),
    p(
      'complete',
      'الشاملة',
      'تضيف الفروع ولوحة المالك والمصروفات',
      [399, 349, 18900, 15120],
      [5, 12, 5000, 20, null, 20],
      3,
    ),
    p(
      'diamond',
      'الماسية',
      'كل المزايا مع ثماني مزايا حصرية',
      [499, 449, 21900, 17520],
      [10, 25, 10000, 50, null, 40],
      4,
    ),
  ];
}();

/// Two sample Syrian packages (previews and tests only; not real prices).
final previewSyrianPlans = [
  for (final (i, id, name, month, life) in [
    (0, 'sy_basic', 'الأساسية', 15.0, 500.0),
    (1, 'sy_pro', 'الاحترافية', 25.0, 900.0),
  ])
    Plan(
      id: id,
      name: name,
      desc: 'مثال للمعاينة',
      currency: 'USD',
      market: 'SY',
      month: month,
      life: life,
      limits: previewPlans[i].limits,
      features: previewPlans[i].features,
    ),
];

// ------------------------------------------------------------------ widgets

Widget _value(String t) => EndNote(t, color: HubColors.text);

/// A value that opens its own small form.
DRow editRow(String key, String title, String value, VoidCallback? onTap) =>
    DRow(key: ValueKey(key), title: title, onTap: onTap, end: [_value(value)]);

/// Every feature as a switch, by package. [valueOf] is what shows now.
/// [shopPage]: on a shop's page a switch stands only where it really opens or
/// closes something in that shop's app (2026-12-26); the catalog keeps them
/// all, since a package also says what is sold.
List<Widget> featureSections({
  required bool Function(PlanFeature f) valueOf,
  required void Function(PlanFeature f, bool on)? onChanged,
  bool shopPage = false,
  String? Function(PlanFeature f)? noteOf,
}) => [
  for (final (title, list) in planFeatureGroups)
    Sec(
      title: title,
      children: [
        for (final f in list)
          DRow(
            key: ValueKey('feature_${f.key}'),
            title: f.title,
            sub: shopPage && (!f.built || f.server == null)
                ? null
                : !f.built
                ? 'قيد الإنشاء'
                : f.server == null && !f.always
                ? 'القفل قيد الإنشاء'
                : noteOf?.call(f),
            end: [
              if (shopPage && f.always)
                PillTag('مفتوحة دائماً', color: HubColors.sage)
              else if (shopPage && (!f.built || f.server == null))
                PillTag('قريباً', color: HubColors.sand)
              else
              MiniSwitch(
                key: ValueKey('featureSwitch_${f.key}'),
                label: f.title,
                value: valueOf(f),
                onChanged: onChanged == null ? null : (v) => onChanged(f, v),
              ),
            ],
          ),
      ],
    ),
];

void _say(BuildContext c, String m) {
  if (c.mounted) {
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
  }
}

/// «الباقات»: the catalog.
class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key, this.hub});
  final SupabaseClient? hub;
  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  late final _store = PlanStore(widget.hub);
  List<Plan>? _plans;
  bool _failed = false, _markets = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await _store.load();
      final m = p.isEmpty
          ? await _store.hasMarkets()
          : p.any((x) => x.market != null);
      if (mounted)
        setState(() {
          _plans = p;
          _markets = m;
          _failed = false;
        });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _add(String market) async {
    if (blockedByReadOnly(context)) return;
    final v = await askForm(
      context,
      market == 'SY' ? 'باقة جديدة للسوق السوري' : 'باقة جديدة',
      ['الاسم'],
    );
    if (v == null || v[0].isEmpty) return;
    try {
      await _store.add(v[0], _markets ? market : null);
      await _load();
    } catch (e) {
      if (mounted) _say(context, 'تعذّر: $e');
    }
  }

  @override
  Widget build(BuildContext context) => ToolFrame2('الباقات', [
    if (_failed)
      Panel(child: muted('تعذّر التحميل'))
    else if (_plans == null)
      Center(child: CircularProgressIndicator())
    else
      LayoutBuilder(
        builder: (context, box) {
          final cards = [for (final (m, title) in planMarkets) _market(m, title)];
          // Side by side on a tablet, one under the other on a phone.
          return box.maxWidth < 760
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: cards,
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: cards[0]),
                    SizedBox(width: 14),
                    Expanded(child: cards[1]),
                  ],
                );
        },
      ),
  ]);

  Widget _market(String market, String title) {
    // Without the server file every package is a Saudi one, as before.
    final ready = _markets || market == 'SA';
    final list = [
      for (final p in _plans!)
        if ((p.market ?? 'SA') == market) p,
    ];
    return Sec(
      key: ValueKey('plans_$market'),
      title: title,
      end: !ready
          ? null
          : ActText(
              '+ باقة',
              key: ValueKey(market == 'SA' ? 'addPlan' : 'addPlan_$market'),
              onTap: () => _add(market),
            ),
      children: [
        if (!ready)
          DRow(
            title: 'هذا القسم يحتاج إلى ملف السيرفر',
            sub: 'طبّق ملف v026 على سيرفر القاعدة، ثم أضف باقات السوق السوري هنا. '
                'حتى ذلك الحين تبقى الباقات كما هي لكل المحلات.',
          )
        else if (list.isEmpty)
          DRow(
            title: 'لا توجد باقات بعد',
            titleStyle: mutedStyle.copyWith(fontSize: 13),
            sub: market == 'SY'
                ? 'أضف باقة لتظهر في صفحات محلات سوريا (بالدولار، ويمكن تغيير العملة)'
                : null,
          ),
        for (final p in list)
          DRow(
            key: ValueKey('plan_${p.id}'),
            title: p.name,
            sub: p.desc.isEmpty ? null : p.desc,
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PlanEditScreen(hub: widget.hub, plan: p),
                ),
              );
              _load();
            },
            end: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _value(
                    '${planNumber(p.month)} ${currencyAr(p.currency)} شهرياً',
                  ),
                  EndNote(
                    '${planNumber(p.life)} ${currencyAr(p.currency)} دائم',
                  ),
                ],
              ),
            ],
          ),
      ],
    );
  }
}

/// One package: every value opens its own small form.
class PlanEditScreen extends StatefulWidget {
  const PlanEditScreen({super.key, this.hub, required this.plan});
  final SupabaseClient? hub;
  final Plan plan;
  @override
  State<PlanEditScreen> createState() => _PlanEditScreenState();
}

class _PlanEditScreenState extends State<PlanEditScreen> {
  late final _store = PlanStore(widget.hub);
  late Plan _p = widget.plan;
  bool _busy = false;

  Future<void> _save(Map<String, dynamic> values) async {
    if (_busy || blockedByReadOnly(context)) return;
    if (widget.hub == null) return _say(context, 'هذه معاينة، لا يوجد خادم');
    setState(() => _busy = true);
    try {
      await _store.update(_p.id, values);
      final all = await _store.load();
      _p = all.firstWhere((x) => x.id == _p.id, orElse: () => _p);
    } catch (e) {
      if (mounted) _say(context, 'تعذّر: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _text(String column, String title, String now) async {
    final v = await askForm(
      context,
      title,
      [column == 'description' ? 'نص: $title' : title],
      initial: [now],
    );
    if (v == null || (column == 'name' && v[0].isEmpty)) return;
    await _save({column: v[0]});
  }

  Future<void> _price(String column, String title, double? now) async {
    final v = await askForm(
      context,
      title,
      ['المبلغ'],
      initial: [now == null ? '' : planNumber(now)],
    );
    if (v == null || !mounted) return;
    final t = v[0].replaceAll(',', '');
    final n = double.tryParse(t);
    if (t.isNotEmpty && (n == null || n < 0)) {
      return _say(context, 'اكتب المبلغ رقماً');
    }
    await _save({column: n});
  }

  /// Syrian packages only: dollars or pounds. The numbers stay as written.
  Future<void> _currency() async {
    final c = await pickSheet(
      context,
      title: 'عملة الباقة',
      sub: 'تتغيّر العملة فقط، والأرقام تبقى كما هي',
      options: const [('USD', 'دولار أمريكي', r'$'), ('SYP', 'ليرة سورية', 'ل.س')],
    );
    if (c == null || c == _p.currency || !mounted) return;
    await _save({'currency': c});
  }

  Future<void> _limit(String key, String title) async {
    final r = await askLimit(
      context,
      title,
      _p.limits[key],
      min: limitMin(key),
    );
    if (r == null) return;
    await _save({
      'limits': {..._p.limits, key: r.$1}..removeWhere((_, v) => v == null),
    });
  }

  Future<void> _remove() async {
    if (blockedByReadOnly(context)) return;
    if (!await confirmDialog(context, 'حذف الباقة', 'تُحذف «${_p.name}».')) {
      return;
    }
    if (!mounted) return;
    if (widget.hub == null) return _say(context, 'هذه معاينة، لا يوجد خادم');
    try {
      await _store.remove(_p);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      final used = e is PostgrestException && e.code == '23503';
      _say(context, used ? 'لا تُحذف: توجد محلات على هذه الباقة' : 'تعذّر: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    VoidCallback? on(VoidCallback f) => _busy ? null : f;
    return ToolFrame2('الباقة ${_p.name}', [
      Sec(
        title: 'التعريف',
        children: [
          editRow(
            'planName',
            'الاسم',
            _p.name,
            on(() => _text('name', 'الاسم', _p.name)),
          ),
          DRow(
            key: ValueKey('planDesc'),
            title: 'الوصف',
            sub: _p.desc.isEmpty ? '—' : _p.desc,
            onTap: on(() => _text('description', 'الوصف', _p.desc)),
          ),
        ],
      ),
      Sec(
        title: 'السعر (${currencyAr(_p.currency)})',
        children: [
          if (_p.market == 'SY')
            editRow(
              'planCurrency',
              'العملة',
              _p.currency == 'SYP' ? 'ليرة سورية' : 'دولار أمريكي',
              on(_currency),
            ),
          for (final (col, title, v) in [
            ('month_base', 'شهري: السعر الأساسي', _p.monthBase),
            ('month_price', 'شهري: بعد الخصم', _p.month),
            ('life_base', 'دائم: السعر الأساسي', _p.lifeBase),
            ('life_price', 'دائم: بعد الخصم', _p.life),
          ])
            editRow(col, title, planNumber(v), on(() => _price(col, title, v))),
        ],
      ),
      Sec(
        title: 'الحدود',
        children: [
          for (final (k, title) in planLimits)
            editRow(
              'limit_$k',
              title,
              limitText(k, _p.limits[k]),
              on(() => _limit(k, title)),
            ),
        ],
      ),
      ...featureSections(
        valueOf: (f) => _p.features.contains(f.key),
        onChanged: _busy
            ? null
            : (f, v) => _save({
                'features':
                    ({..._p.features}
                          ..remove(f.key)
                          ..addAll([if (v) f.key]))
                        .toList(),
              }),
      ),
      Sec(
        children: [
          DRow(
            title: 'حذف الباقة',
            end: [
              ActText(
                'حذف',
                key: ValueKey('deletePlan'),
                color: HubColors.danger,
                onTap: on(_remove),
              ),
            ],
          ),
        ],
      ),
    ]);
  }
}

/// The shop's server refuses 0, except for staff (the owner alone).
int limitMin(String key) => key == 'users' ? 0 : 1;

/// Asks a limit; the record holds null for «بلا حد». Null = cancelled.
Future<(int?,)?> askLimit(
  BuildContext context,
  String title,
  int? now, {
  int min = 0,
}) async {
  final v = await askForm(
    context,
    title,
    ['العدد (فارغ = بلا حد)'],
    initial: [now == null ? '' : '$now'],
  );
  if (v == null) return null;
  final n = parseLimit(v[0]);
  if (n == null && context.mounted) _say(context, 'اكتب العدد رقماً');
  if (n?.$1 case final v? when v < min || v > 999999) {
    if (context.mounted) _say(context, 'اكتب عدداً من $min إلى 999999');
    return null;
  }
  return n;
}

/// «الباقة» in the shop page: the packages and «مخصص», with this shop's
/// price and limits.
class ShopPlanCard extends StatelessWidget {
  const ShopPlanCard({
    super.key,
    required this.plans,
    required this.current,
    required this.busy,
    required this.pending,
    required this.onPick,
    required this.onCustom,
    required this.onApply,
    required this.onTrial,
    this.onEndTrial,
    required this.onPrice,
    required this.onLimit,
    this.serverPlan,
    this.country = '',
  });

  /// The packages of this shop's market.
  final List<Plan> plans;
  final ShopPlan? current;

  /// The shop's country: a package of the other market is pointed out.
  final String country;
  final bool busy;

  /// Name of the older plan on the shop's server, shown without a package.
  final String? serverPlan;

  /// The shop's server does not match the package yet.
  final bool pending;
  final void Function(Plan p) onPick;
  final VoidCallback onCustom, onApply;

  /// Null: not this person's to do.
  final VoidCallback? onTrial;

  /// Set while the shop's plan is «تجربة»: «أنهِ التجربة» in place of «تجربة».
  final VoidCallback? onEndTrial;
  final void Function(bool monthly)? onPrice;
  final void Function(String key, String title) onLimit;

  @override
  Widget build(BuildContext context) {
    final c = current;
    VoidCallback? on(VoidCallback f) => busy ? null : f;
    final cur = currencyAr(c?.plan.currency ?? 'SAR');
    return Sec(
      key: ValueKey('shopPlanCard'),
      title: 'الباقة',
      note: c == null ? serverPlan : null,
      end: Padding(
        padding: EdgeInsetsDirectional.only(start: 8),
        child: onEndTrial != null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PillTag('تجربة', color: HubColors.sand),
                  SizedBox(width: 8),
                  ActText(
                    'أنهِ التجربة',
                    key: ValueKey('planEndTrial'),
                    onTap: on(onEndTrial!),
                  ),
                ],
              )
            : onTrial == null
            ? SizedBox()
            : ActText('تجربة', key: ValueKey('planTrial'), onTap: on(onTrial!)),
      ),
      children: [
        if (plans.isEmpty)
          DRow(
            key: ValueKey('noMarketPlans'),
            title: 'لا توجد باقات لهذا السوق بعد',
            sub: 'أضفها من الإعدادات ← الباقات ← '
                '${planMarkets.firstWhere((m) => m.$1 == planMarket(country)).$2}',
          ),
        if (c != null && !c.plan.fits(country))
          DRow(
            key: ValueKey('otherMarket'),
            title: 'الباقة الحالية (${c.plan.name}) من السوق الآخر',
            titleStyle: TextStyle(fontSize: 13.5, color: HubColors.warn),
            sub: 'اختر باقة من باقات سوق هذا المحل',
          ),
        if (plans.isNotEmpty)
        Padding(
          padding: EdgeInsets.all(10),
          child: SegBar(
            keyPrefix: 'package',
            options: [
              for (final p in plans.take(4)) (p.id, p.name),
              ('custom', 'مخصص'),
            ],
            selected: c == null
                ? ''
                : c.custom
                ? 'custom'
                : c.plan.id,
            enabled: !busy,
            onTap: (id) => id == 'custom'
                ? onCustom()
                : onPick(plans.firstWhere((p) => p.id == id)),
          ),
        ),
        for (final p in plans.skip(4))
          DRow(
            title: p.name,
            onTap: on(() => onPick(p)),
            end: [if (c != null && !c.custom && c.plan.id == p.id) _value('✓')],
          ),
        if (c != null) ...[
          if (pending)
            DRow(
              key: ValueKey('planPending'),
              title: 'لم تُطبَّق على المحل بعد',
              titleStyle: TextStyle(fontSize: 13.5, color: HubColors.warn),
              end: [
                ActText(
                  'تطبيق',
                  key: ValueKey('planApply'),
                  onTap: on(onApply),
                ),
              ],
            ),
          if (c.custom) DRow(title: 'تبدأ من', end: [_value(c.plan.name)]),
          editRow(
            'shopMonth',
            'السعر الشهري',
            '${planNumber(c.month)} $cur',
            onPrice == null ? null : on(() => onPrice!(true)),
          ),
          editRow(
            'shopLife',
            'السعر الدائم',
            '${planNumber(c.life)} $cur',
            onPrice == null ? null : on(() => onPrice!(false)),
          ),
          for (final (k, title) in planLimits)
            editRow(
              'shopLimit_$k',
              title,
              limitText(k, c.limits[k]),
              on(() => onLimit(k, title)),
            ),
        ],
      ],
    );
  }
}

/// Fields of «بيانات المحل»: (key, title). name/city live in `shops`,
/// owner_* in `billing`, the rest in `shop_profiles`.
const shopDataFields = <(String, String)>[
  ('name', 'اسم المحل'),
  ('owner_name', 'اسم صاحب المحل'),
  ('owner_phone', 'رقم الجوال'),
  ('email', 'البريد الإلكتروني'),
  ('cr_number', 'رقم السجل التجاري'),
  ('vat_number', 'الرقم الضريبي'),
  ('city', 'المدينة'),
  ('hours', 'ساعات العمل'),
  ('address', 'العنوان'),
  ('description', 'الوصف'),
  ('map_url', 'الموقع'),
];

/// Sections of «المحلات» a shop can be moved to (`shops.country`).
const shopCountries = [('SA', 'السعودية'), ('SY', 'سوريا')];

String countryName(String code) =>
    shopCountries.where((c) => c.$1 == code).map((c) => c.$2).firstOrNull ??
    code;

/// Hub table that holds a field of [shopDataFields].
String shopDataTable(String key) => switch (key) {
  'name' || 'city' => 'shops',
  'owner_name' || 'owner_phone' => 'billing',
  _ => 'shop_profiles',
};

class ShopDataCard extends StatelessWidget {
  const ShopDataCard({
    super.key,
    required this.data,
    required this.onEdit,
    required this.onOpenMap,
    this.country,
    this.onMoveCountry,
    this.dates = const [],
  });
  final Map<String, dynamic> data;

  /// (title, day) read only: when the shop was made and when it joined.
  final List<(String, DateTime)> dates;

  /// The shop's section in «المحلات» (`shops.country`); null hides the row.
  final String? country;

  /// «نقل للقسم» (the admin's alone); null = no button.
  final VoidCallback? onMoveCountry;

  /// Null while busy.
  final void Function(String key, String title)? onEdit;
  final void Function(String url) onOpenMap;

  @override
  Widget build(BuildContext context) => Sec(
    key: ValueKey('shopDataCard'),
    title: 'بيانات المحل',
    children: [
      if (country != null)
        DRow(
          key: ValueKey('data_country'),
          title: 'القسم',
          end: [
            _value(countryName(country!)),
            if (onMoveCountry != null) ...[
              SizedBox(width: 10),
              ActText(
                'نقل للقسم',
                key: ValueKey('moveCountry'),
                onTap: onMoveCountry,
              ),
            ],
          ],
        ),
      for (final (k, title) in shopDataFields)
        () {
          final v = '${data[k] ?? ''}'.trim();
          final tap = onEdit == null ? null : () => onEdit!(k, title);
          final long = k == 'address' || k == 'description';
          return DRow(
            key: ValueKey('data_$k'),
            title: title,
            sub: long && v.isNotEmpty ? v : null,
            onTap: tap,
            end: [
              if (v.isEmpty)
                ActText('إضافة', onTap: tap)
              else if (k == 'map_url')
                ActText(
                  'فتح',
                  key: ValueKey('openMap'),
                  onTap: () => onOpenMap(v),
                )
              else if (!long)
                Directionality(
                  textDirection:
                      const {
                        'owner_phone',
                        'email',
                        'cr_number',
                        'vat_number',
                      }.contains(k)
                      ? TextDirection.ltr
                      : TextDirection.rtl,
                  child: _value(v),
                ),
            ],
          );
        }(),
      if ('${data['shop_info'] ?? ''}'.trim().isNotEmpty)
        DRow(
          title: 'معلومات إضافية',
          sub: '${data['shop_info']}',
          onTap: onEdit == null
              ? null
              : () => onEdit!('shop_info', 'معلومات إضافية'),
        ),
      for (final (i, (title, day)) in dates.indexed)
        DRow(
          key: ValueKey('shopDate_$i'),
          title: title,
          end: [_value(dmy(day.toLocal().toIso8601String()))],
        ),
    ],
  );
}
