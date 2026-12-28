import 'discard_guard.dart';

import 'package:material_ui/material_ui.dart';

import 'plans.dart' show packageServerKeys;
import 'shell/ui.dart';
import 'shop/tool_limits.dart';
import 'shop_link.dart';
import 'theme.dart';
import 'widgets.dart' show PillTag;

/// Plan, tools and update type of one shop (decision 2026-12-14, dense look
/// 2026-12-15): the plan as three segments, every extra tool as a row with
/// a small switch, and the update type of its app.
///
/// A closed tool still shows in the shop app with a small lock. The switch
/// overrides the plan for this shop (on / off) and the row shows «مخصّص»;
/// tapping it goes back to the plan (auto). The switches come in two
/// groups, «الأدوات» and «الأسعار والإعدادات» (with «عدد الموظفين»).
class ShopToolsTab extends StatelessWidget {
  const ShopToolsTab({
    super.key,
    required this.features,
    required this.featuresError,
    required this.minBuild,
    required this.latestBuild,
    required this.busy,
    required this.onSetFeature,
    required this.onSetPlan,
    required this.onSetUpdate,
    this.parts = const {
      ShopToolsPart.plan,
      ShopToolsPart.tools,
      ShopToolsPart.update,
    },
    this.embedded = false,
    this.staffLimit,
    this.onSetStaffLimit,
    this.country,
    this.onSetLimits,
    this.outsidePackages = false,
  });

  /// Only the tools no package decides: open unless closed here (2026-12-26).
  final bool outsidePackages;

  /// Country of the shop (`SA`, `SY`): Saudi shops get their own group.
  final String? country;

  /// Saves the limits of a tool (shop servers from v162).
  final void Function(String key, ToolLimits limits)? onSetLimits;

  /// admin_features: {plan, full, features:[{key,title_ar,released,full_plan,state,open}]}.
  final Map<String, dynamic>? features;
  final String? featuresError;

  /// Server min_build (null = unknown) and the newest published build (0 = unknown).
  final int? minBuild;
  final int latestBuild;
  final bool busy;
  final void Function(String key, String state) onSetFeature;
  final void Function(String? plan) onSetPlan;

  /// true = big (locks older builds), false = small (update dot only).
  final void Function(bool big) onSetUpdate;

  /// The plans the developer can pick (v146).
  static const plans = [
    ('trial', 'تجربة'),
    ('basic', 'عادية'),
    ('full', 'كاملة'),
  ];

  /// Older saved values still shown with their tier (v145).
  static const legacyPlans = {
    'monthly': 'basic',
    'annual': 'full',
    'permanent': 'full',
  };

  /// Arabic name of a saved plan value, old values included.
  static String? planName(String? plan) {
    final p = legacyPlans[plan] ?? plan;
    return plans.where((e) => e.$1 == p).map((e) => e.$2).firstOrNull;
  }

  /// Which parts to show (the shop page puts the plan and the tools in
  /// «الاشتراك» and the update type in «أكتر»).
  final Set<ShopToolsPart> parts;

  /// True: a plain column for a page that already scrolls.
  final bool embedded;

  /// «عدد الموظفين» (admin_staff_limit); null = not loaded, row hidden.
  final StaffLimit? staffLimit;

  /// Saves the staff limit (null = no limit).
  final void Function(int? limit)? onSetStaffLimit;

  /// Keys of the «الأسعار والإعدادات» group, in order; every other key
  /// (unknown future ones too) goes under «الأدوات».
  static const settingsKeys = [
    'auto_prices',
    'pma_prices',
    'settings_tools',
    'cashbox',
    'expenses',
  ];

  /// Only carries limits (v172): not a tool to open or close.
  static const limitsOnlyKeys = ['shop_limits'];

  /// Keys of the «أدوات السعودية» group (shop server v160): shown for Saudi
  /// shops, and elsewhere only when the developer already changed them.
  static const saudiKeys = [
    'app_language',
    'day_summary',
    'chat_translate',
    'display_pieces',
    'entry_guard',
    'phone_landscape',
    'piece_barcode',
    'price_screen',
    'sale_drafts',
    'staff_chat',
    'support_staff',
    'zatca',
  ];

  /// Keys that mean nothing in Saudi Arabia (prices of the Syrian pound).
  static const syrianKeys = ['pma_prices'];

  /// Reads the staff limit without throwing: an older shop server without
  /// the function gives [StaffLimit.missing], any other failure null.
  static Future<StaffLimit?> loadStaffLimit(ShopLink l, String shopId) async {
    try {
      return StaffLimit.value(await l.staffLimit(shopId));
    } catch (e) {
      return isMissingRpc(e) ? const StaffLimit.missing() : null;
    }
  }

  /// Usual length of «تجربة» (decision 2026-12-19); the developer picks
  /// the length each time from [trialChoices] or a date (2026-12-28).
  static const trialDays = 7;
  static const trialChoices = [3, 7, 14, 30];

  /// What each plan gives (trial keeps the older line).
  static String planSummary(String? plan) => switch (plan) {
    'basic' => 'بيع وشراء، أسعار يدوية، موظف واحد، الأدوات مقفلة',
    'full' => 'كل شيء مفتوح، أسعار تلقائية، موظفين بلا حد',
    'trial' => 'كل شيء مفتوح للمدة التي تختارها، وبعدها يُقفل الحفظ حتى يدفع',
    _ => 'الأدوات مقفلة إلا ما تفتحه',
  };

  @override
  Widget build(BuildContext context) {
    final children = [
      if (parts.contains(ShopToolsPart.plan)) _planPanel(),
      if (parts.contains(ShopToolsPart.tools)) Builder(builder: _toolsPanel),
      if (parts.contains(ShopToolsPart.update)) _updatePanel(),
    ];
    return embedded
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          )
        : ListView(padding: EdgeInsets.all(16), children: children);
  }

  /// Tool open for this shop by its plan alone (server's `full` flag).
  bool _byPlan(Map<String, dynamic> f) =>
      features?['full'] == true && f['full_plan'] != false;

  /// Whether a tool is listed for this shop's country.
  bool _shown(Map<String, dynamic> f) {
    if (limitsOnlyKeys.contains(f['key'])) return false;
    if (outsidePackages) {
      return !packageServerKeys.contains(f['key']) &&
          !(country == 'SA' && syrianKeys.contains(f['key']));
    }
    if (((f['state'] as String?) ?? 'auto') != 'auto') return true;
    return !(country == 'SA' ? syrianKeys : saudiKeys).contains(f['key']);
  }

  Widget _toolsPanel(BuildContext context) {
    final list = [
      for (final f in (features?['features'] as List? ?? const []))
        if (_shown((f as Map).cast<String, dynamic>()))
          f.cast<String, dynamic>(),
    ];
    final open = list.where(_effective).length;
    final custom = [
      for (final f in list)
        if (((f['state'] as String?) ?? 'auto') != 'auto') f['key'] as String,
    ];
    final tools = list
        .where(
          (f) =>
              !settingsKeys.contains(f['key']) && !saudiKeys.contains(f['key']),
        )
        .toList();
    final saudi = list.where((f) => saudiKeys.contains(f['key'])).toList();
    final settings = [
      for (final k in settingsKeys) ...list.where((f) => f['key'] == k),
    ];
    final staff = staffLimit == null ? null : _staffRow(context, staffLimit!);
    return Sec(
      key: ValueKey('toolsPanel'),
      title: outsidePackages ? 'أدوات خارج الباقات' : 'الأدوات',
      note: features == null ? null : '$open من ${list.length} مفتوحة',
      end: features == null || custom.isEmpty
          ? null
          : Padding(
              padding: EdgeInsetsDirectional.only(start: 8),
              child: ActText(
                outsidePackages
                    ? 'إعادتها كما كانت'
                    : 'إعادة كل شيء إلى الخطة',
                key: ValueKey('resetAll'),
                onTap: busy
                    ? null
                    : () {
                        for (final k in custom) {
                          onSetFeature(k, 'auto');
                        }
                      },
              ),
            ),
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Text('البيع والشراء مفعّلان دائماً', style: mutedStyle),
        ),
        if (featuresError != null)
          DRow(
            title: featuresError!,
            titleStyle: TextStyle(color: HubColors.danger, fontSize: 13),
          )
        else if (features == null)
          Padding(
            padding: EdgeInsets.all(14),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (tools.isNotEmpty) ...[
          _groupHead('group_tools', 'الأدوات'),
          for (final f in tools) _toolRow(f),
        ],
        if (featuresError == null && saudi.isNotEmpty) ...[
          _groupHead('group_saudi', 'أدوات السعودية'),
          for (final f in saudi) ...[_toolRow(f), ?_limitsRow(context, f)],
        ],
        if (features != null && featuresError == null && settings.isNotEmpty ||
            staff != null) ...[
          _groupHead('group_settings', 'الأسعار والإعدادات'),
          if (features != null && featuresError == null)
            for (final f in settings) _toolRow(f),
          ?staff,
        ],
      ],
    );
  }

  /// Small heading of a group of switches.
  Widget _groupHead(String key, String title) => Padding(
    key: ValueKey(key),
    padding: EdgeInsets.fromLTRB(13, 8, 13, 6),
    child: Text(title, style: mutedStyle.copyWith(fontWeight: FontWeight.w600)),
  );

  /// «عدد الموظفين»: the limit and a sheet to change it, or a muted line
  /// when the shop server has no admin_staff_limit yet.
  Widget _staffRow(BuildContext context, StaffLimit s) {
    if (s.missing) {
      return DRow(
        key: ValueKey('staffLimit'),
        title: 'عدد الموظفين',
        titleStyle: TextStyle(fontSize: 13.5, color: HubColors.label),
        sub: 'تحتاج إلى تحديث خادم المحل',
      );
    }
    final set = onSetStaffLimit;
    return DRow(
      key: ValueKey('staffLimit'),
      title: 'عدد الموظفين',
      end: [EndNote(staffLimitText(s.limit))],
      onTap: busy || set == null
          ? null
          : () async {
              final r = await staffLimitSheet(context, s.limit);
              if (r != null && r.$1 != s.limit) set(r.$1);
            },
    );
  }

  /// The numbers of an open tool that has limits; a tap changes them.
  Widget? _limitsRow(BuildContext context, Map<String, dynamic> f) {
    final key = f['key'] as String;
    final l = ToolLimits.of(f);
    final set = onSetLimits;
    if (l == null || !_effective(f)) {
      return null;
    }
    Future<void> open() async {
      final r = await toolLimitsSheet(
        context,
        key,
        'حدود ${f['title_ar'] ?? key}',
        l,
      );
      if (r != null) set!(key, r);
    }

    final tap = busy || set == null ? null : open;
    return DRow(
      key: ValueKey('limits_$key'),
      title: 'حدود النسخة',
      titleStyle: TextStyle(fontSize: 13),
      sub: l.line(key),
      onTap: tap,
      end: [ActText('تعديل', onTap: tap)],
    );
  }

  /// What the switch shows: the override, else the plan.
  bool _effective(Map<String, dynamic> f) =>
      switch ((f['state'] as String?) ?? 'auto') {
        'on' => true,
        'off' => false,
        // The shop's server knows what is really open; an older one doesn't say.
        _ => f['open'] is bool ? f['open'] == true : _byPlan(f),
      };

  Widget _toolRow(Map<String, dynamic> f) {
    final key = f['key'] as String;
    final state = (f['state'] as String?) ?? 'auto';
    final released = f['released'] != false;
    final on = _effective(f);
    final title = (f['title_ar'] as String?) ?? key;
    return Padding(
      key: ValueKey('tool_$key'),
      padding: EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 13.5)),
                if (state == 'auto' || !released)
                  Text(
                    [
                      if (state == 'auto')
                        outsidePackages ? 'لكل الباقات' : 'حسب الخطة',
                      if (state == 'on' && f['open'] == false)
                        'لم تُفتح في التطبيق بعد'
                      else if (!released && state != 'on')
                        'قيد الإنشاء',
                    ].join(' · '),
                    style: mutedStyle,
                  ),
              ],
            ),
          ),
          if (state != 'auto') ...[
            SizedBox(width: 8),
            InkWell(
              key: ValueKey('reset_$key'),
              borderRadius: BorderRadius.circular(999),
              onTap: busy ? null : () => onSetFeature(key, 'auto'),
              child: Tooltip(
                message: 'أعدها إلى الخطة',
                child: PillTag('مخصّص', color: HubColors.sand),
              ),
            ),
          ],
          SizedBox(width: 10),
          MiniSwitch(
            key: ValueKey('switch_$key'),
            label: title,
            value: on,
            onChanged: busy || features == null
                ? null
                : (v) => onSetFeature(key, v ? 'on' : 'off'),
          ),
        ],
      ),
    );
  }

  Widget _planPanel() {
    final saved = features?['plan'] as String?;
    final plan = legacyPlans[saved] ?? saved;
    return Sec(
      key: ValueKey('planPanel'),
      title: 'الخطة',
      children: [
        Padding(
          padding: EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegBar(
                keyPrefix: 'plan',
                options: plans,
                selected: plan ?? '',
                enabled: !busy && features != null,
                onTap: (p) => onSetPlan(p),
              ),
              if (features != null) ...[
                SizedBox(height: 8),
                Text(
                  planSummary(plan),
                  key: ValueKey('planSummary'),
                  style: mutedStyle.copyWith(height: 1.5),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _updatePanel() {
    final big = minBuild != null && latestBuild > 0 && minBuild! >= latestBuild;
    return Sec(
      key: ValueKey('updatePanel'),
      title: 'نوع التحديث',
      note: latestBuild > 0 ? 'آخر نسخة $latestBuild' : null,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(13, 10, 13, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'صغير: يظهر لهم تنبيه ويتابعون عملهم. '
                'كبير: تُقفل الإصدارات الأقدم حتى تُحدَّث.',
                style: mutedStyle.copyWith(height: 1.5),
              ),
              SizedBox(height: 10),
              if (minBuild == null || latestBuild == 0)
                Text(
                  minBuild == null
                      ? 'تعذّرت قراءة إعداد التحديث من الخادم.'
                      : 'تعذّرت قراءة آخر إصدار منشور.',
                  style: TextStyle(color: HubColors.label, fontSize: 13),
                )
              else
                SegBar(
                  keyPrefix: 'update',
                  options: const [('small', 'صغير'), ('big', 'كبير')],
                  selected: big ? 'big' : 'small',
                  enabled: !busy,
                  onTap: (s) => onSetUpdate(s == 'big'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Parts of [ShopToolsTab].
enum ShopToolsPart { plan, tools, update }

/// «عدد الموظفين» of a shop as read from its server.
class StaffLimit {
  /// [limit] null = no limit.
  const StaffLimit.value(this.limit) : missing = false;

  /// The shop server has no admin_staff_limit yet.
  const StaffLimit.missing() : limit = null, missing = true;

  final int? limit;
  final bool missing;
}

/// «بلا حد» or «N موظف».
String staffLimitText(int? limit) => limit == null ? 'بلا حد' : '$limit موظف';

/// Tiny sheet: a number stepper and «بلا حد». Returns the new limit as a
/// record (null inside = no limit), or null when cancelled.
Future<(int?,)?> staffLimitSheet(
  BuildContext context,
  int? current, {
  String title = 'عدد الموظفين',
}) => showModalBottomSheet<(int?,)>(
  // A drag would skip the «تجاهل التغييرات؟» question.
  enableDrag: false,
  context: context,
  backgroundColor: HubColors.card,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    side: BorderSide(color: HubColors.edge),
  ),
  builder: (_) => DiscardGuard(child: _StaffLimitSheet(current, title)),
);

class _StaffLimitSheet extends StatefulWidget {
  const _StaffLimitSheet(this.current, this.title);
  final int? current;
  final String title;
  @override
  State<_StaffLimitSheet> createState() => _StaffLimitSheetState();
}

class _StaffLimitSheetState extends State<_StaffLimitSheet> {
  late int _n = widget.current ?? 1;
  late bool _none = widget.current == null;

  Widget _step(String key, IconData icon, VoidCallback? onTap) => Material(
    color: Colors.transparent,
    shape: CircleBorder(side: BorderSide(color: HubColors.edge)),
    child: InkWell(
      key: ValueKey(key),
      customBorder: CircleBorder(),
      onTap: onTap,
      child: SizedBox(
        width: 38,
        height: 38,
        child: Icon(
          icon,
          size: 18,
          color: onTap == null ? HubColors.label : HubColors.text,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520),
        child: Column(
          key: ValueKey('staffLimitSheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            SizedBox(height: 10),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                border: Border.all(color: HubColors.edge),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'الحد',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: _none ? HubColors.label : null,
                            ),
                          ),
                        ),
                        _step(
                          'staffMinus',
                          Icons.remove,
                          _none || _n <= 1 ? null : () => setState(() => _n--),
                        ),
                        SizedBox(
                          width: 44,
                          child: Text(
                            '$_n',
                            key: ValueKey('staffCount'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              fontFeatures: tabular,
                              color: _none ? HubColors.label : null,
                            ),
                          ),
                        ),
                        _step(
                          'staffPlus',
                          Icons.add,
                          _none ? null : () => setState(() => _n++),
                        ),
                      ],
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: HubColors.edge)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'بلا حد',
                              style: TextStyle(fontSize: 13.5),
                            ),
                          ),
                          MiniSwitch(
                            key: ValueKey('staffNoLimit'),
                            label: 'بلا حد',
                            value: _none,
                            onChanged: (v) => setState(() => _none = v),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12),
            FilledButton(
              key: ValueKey('staffSave'),
              onPressed: () => Navigator.pop(context, (_none ? null : _n,)),
              child: Text('حفظ'),
            ),
            SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: Text('إلغاء'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// «3 أيام» / «14 يوماً» / «يوم واحد» (Arabic count of days).
String daysAr(int n) => switch (n) {
  1 => 'يوم واحد',
  2 => 'يومان',
  >= 3 && <= 10 => '$n أيام',
  _ => '$n يوماً',
};
