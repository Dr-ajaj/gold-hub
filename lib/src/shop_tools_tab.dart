import 'package:material_ui/material_ui.dart';

import 'shell/ui.dart';
import 'theme.dart';

/// Plan, tools and update type of one shop (decision 2026-12-14, dense look
/// 2026-12-15): the plan as three segments, every extra tool as a row with
/// a small switch, and the update type of its app.
///
/// A closed tool still shows in the shop app with a small lock. The switch
/// overrides the plan for this shop (on / off); «رجّعها للخطة» goes back
/// to the plan (auto).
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
  });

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

  @override
  Widget build(BuildContext context) {
    final children = [
      if (parts.contains(ShopToolsPart.plan)) _planPanel(),
      if (parts.contains(ShopToolsPart.tools)) _toolsPanel(),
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

  Widget _toolsPanel() {
    final list = [
      for (final f in (features?['features'] as List? ?? const []))
        (f as Map).cast<String, dynamic>(),
    ];
    final open = list.where(_effective).length;
    return Sec(
      key: ValueKey('toolsPanel'),
      title: 'الأدوات',
      note: features == null ? null : '$open من ${list.length} مفتوحة',
      children: [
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
        else
          for (final f in list) _toolRow(f),
      ],
    );
  }

  /// What the switch shows: the override, else the plan.
  bool _effective(Map<String, dynamic> f) =>
      switch ((f['state'] as String?) ?? 'auto') {
        'on' => true,
        'off' => false,
        _ => _byPlan(f),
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
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      state == 'auto'
                          ? 'حسب الخطة'
                          : state == 'on'
                          ? 'مفتوحة يدوياً · '
                          : 'مقفولة يدوياً · ',
                      style: mutedStyle,
                    ),
                    if (state != 'auto')
                      InkWell(
                        key: ValueKey('reset_$key'),
                        onTap: busy ? null : () => onSetFeature(key, 'auto'),
                        child: Text(
                          'رجّعها للخطة',
                          style: mutedStyle.copyWith(
                            color: HubColors.sand,
                            decoration: TextDecoration.underline,
                            decorationColor: HubColors.sand,
                          ),
                        ),
                      ),
                    if (!released) Text(' · لسا عم تنبنى', style: mutedStyle),
                  ],
                ),
              ],
            ),
          ),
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
      note: features == null
          ? null
          : plan == 'full'
          ? 'كل الأدوات مفتوحة'
          : 'الأدوات مقفولة إلا يلي بتفتحها',
      children: [
        Padding(
          padding: EdgeInsets.all(12),
          child: SegBar(
            keyPrefix: 'plan',
            options: plans,
            selected: plan ?? '',
            enabled: !busy && features != null,
            onTap: (p) => onSetPlan(p),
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
                'صغير: بيطلعلهم تنبيه وبيكمّلوا شغلهم. '
                'كبير: النسخ الأقدم بتتسكّر لحد ما تحدّث.',
                style: mutedStyle.copyWith(height: 1.5),
              ),
              SizedBox(height: 10),
              if (minBuild == null || latestBuild == 0)
                Text(
                  minBuild == null
                      ? 'ما قدرت إقرا إعداد التحديث من السيرفر.'
                      : 'ما قدرت إقرا آخر نسخة منشورة.',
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
