import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'widgets.dart';

/// «الأدوات» of one shop (decision 2026-12-14): every extra tool with its
/// state for this shop, the shop's plan, and the update type of its app.
///
/// A closed tool still shows in the shop app with a small lock; «افتحها» /
/// «اقفلها» override the plan, «حسب الخطة» goes back to the plan.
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

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.all(20),
      children: [
        _toolsPanel(),
        SizedBox(height: 16),
        _planPanel(),
        SizedBox(height: 16),
        _updatePanel(),
      ],
    );
  }

  Widget _title(String t, {Widget? trailing}) => Row(
    children: [
      Expanded(child: Text(t, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
      if (trailing != null) ...[SizedBox(width: 8), trailing],
    ],
  );

  Widget _muted(String t) => Padding(
    padding: EdgeInsets.only(top: 6),
    child: Text(t, style: TextStyle(color: HubColors.label, fontSize: 13, height: 1.6)),
  );

  Widget _toolsPanel() {
    final list = [
      for (final f in (features?['features'] as List? ?? const []))
        (f as Map).cast<String, dynamic>(),
    ];
    return Panel(
      key: ValueKey('toolsPanel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title('الأدوات'),
          _muted('المقفولة بتبيّن بالتطبيق بقفل صغير. «حسب الخطة» بيمشي على خطة المحل.'),
          if (featuresError != null) ...[
            SizedBox(height: 12),
            Text(featuresError!, style: TextStyle(color: HubColors.danger)),
          ] else if (features == null) ...[
            SizedBox(height: 12),
            Center(child: CircularProgressIndicator()),
          ] else
            for (final f in list) _toolRow(f),
        ],
      ),
    );
  }

  Widget _toolRow(Map<String, dynamic> f) {
    final key = f['key'] as String;
    final state = (f['state'] as String?) ?? 'auto';
    final open = f['open'] == true;
    final released = f['released'] != false;
    final byPlan = features?['full'] == true && f['full_plan'] != false;
    return Padding(
      key: ValueKey('tool_$key'),
      padding: EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  (f['title_ar'] as String?) ?? key,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              if (!released)
                PillTag('لسا عم تنبنى')
              else
                PillTag(
                  open ? 'مفتوحة' : 'مقفولة',
                  filled: true,
                  color: open ? HubColors.sage : HubColors.outline,
                ),
            ],
          ),
          SizedBox(height: 8),
          _Seg(
            options: [
              ('auto', 'حسب الخطة · ${byPlan ? 'مفتوحة' : 'مقفولة'}'),
              ('on', 'افتحها'),
              ('off', 'اقفلها'),
            ],
            selected: state,
            enabled: !busy,
            onTap: (s) => onSetFeature(key, s),
          ),
          if (!released) _muted('بتشتغل عالمحل أول ما تنزل بتحديث.'),
        ],
      ),
    );
  }

  Widget _planPanel() {
    final saved = features?['plan'] as String?;
    final plan = legacyPlans[saved] ?? saved;
    return Panel(
      key: ValueKey('planPanel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title('الخطة'),
          _muted('الكاملة: كل الأدوات بتنفتح لحالها، مع ويندوز ودعم أسرع. '
              'العادية والتجربة: الأدوات مقفولة لحد ما تفتحها إنت لهالمحل.'),
          SizedBox(height: 12),
          _Seg(
            options: plans,
            selected: plan ?? '',
            enabled: !busy && features != null,
            onTap: (p) => onSetPlan(p),
          ),
        ],
      ),
    );
  }

  Widget _updatePanel() {
    final big = minBuild != null && latestBuild > 0 && minBuild! >= latestBuild;
    return Panel(
      key: ValueKey('updatePanel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(
            'نوع التحديث لهالتطبيق',
            trailing: latestBuild > 0 ? PillTag('آخر نسخة: $latestBuild') : null,
          ),
          _muted(
            'كبير: النسخ الأقدم بتتسكّر لحد ما تحدّث. '
            'صغير: بيطلعلهم تنبيه وبيكمّلوا شغلهم.',
          ),
          SizedBox(height: 12),
          if (minBuild == null || latestBuild == 0)
            Text(
              minBuild == null ? 'ما قدرت إقرا إعداد التحديث من السيرفر.' : 'ما قدرت إقرا آخر نسخة منشورة.',
              style: TextStyle(color: HubColors.label),
            )
          else
            _Seg(
              options: const [('big', 'كبير'), ('small', 'صغير')],
              selected: big ? 'big' : 'small',
              enabled: !busy,
              onTap: (s) => onSetUpdate(s == 'big'),
            ),
        ],
      ),
    );
  }
}

/// Compact oval segmented row (wraps on narrow screens).
class _Seg extends StatelessWidget {
  const _Seg({required this.options, required this.selected, required this.onTap, this.enabled = true});
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String> onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (v, label) in options)
        InkWell(
          key: ValueKey('seg_$v'),
          borderRadius: BorderRadius.circular(999),
          onTap: enabled && v != selected ? () => onTap(v) : null,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: v == selected ? HubColors.line : null,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: v == selected ? HubColors.line : HubColors.outline, width: 1.4),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: v == selected ? HubColors.onSand : HubColors.text,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
    ],
  );
}
