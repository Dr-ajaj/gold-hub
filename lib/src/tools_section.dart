import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'widgets.dart';

class HubTool {
  const HubTool(this.label, this.icon, {this.ready = false, this.waiting});
  final String label;
  final IconData icon;
  final bool ready;

  /// Not built yet because it needs a decision or a setup from the owner.
  final String? waiting;
}

/// All approved hub tools (REFERENCE.md §15; 34 + «دقايق البناء» 2026-12-10), grouped.
const hubToolGroups = <(String, List<HubTool>)>[
  (
    'المراقبة',
    [
      HubTool('التنبيهات', Icons.notifications_none, ready: true),
      HubTool('صحة السيرفرات', Icons.dns_outlined, ready: true),
      HubTool('نسخ التطبيق', Icons.system_update_alt, ready: true),
      HubTool('تقرير أسبوعي', Icons.event_note_outlined, ready: true),
      HubTool('أسعار الدهب', Icons.show_chart, ready: true),
      HubTool('تقييم صحة المحل', Icons.health_and_safety_outlined, ready: true),
      HubTool(
        'إشعارات الموبايل',
        Icons.notifications_active_outlined,
        ready: true,
      ),
      HubTool('دقايق البناء', Icons.timer_outlined, ready: true),
      HubTool('تقارير الأعطال', Icons.bug_report_outlined, ready: true),
    ],
  ),
  (
    'التحكم بكل المحلات',
    [
      HubTool('رسائل وثيمات وإقفال', Icons.campaign_outlined, ready: true),
      HubTool('تجربة ميزة على محل', Icons.science_outlined, ready: true),
      HubTool('وضع القراءة فقط', Icons.visibility_outlined, ready: true),
      HubTool('تأكيد بالبصمة', Icons.fingerprint, ready: true),
      HubTool('وضع الصيانة', Icons.construction_outlined, ready: true),
      HubTool('قوالب الرسائل', Icons.mark_email_read_outlined, ready: true),
    ],
  ),
  (
    'المحلات',
    [
      HubTool(
        'لوحة مطوّر المحل',
        Icons.admin_panel_settings_outlined,
        ready: true,
      ),
      HubTool('محل جديد بضغطة', Icons.add_business_outlined, ready: true),
      HubTool('ملف تسليم محل', Icons.fact_check_outlined, ready: true),
      HubTool('ملاحظات وتواصل', Icons.contact_phone_outlined, ready: true),
      HubTool('نسخ احتياطي', Icons.backup_outlined, ready: true),
      HubTool('سجل تغييرات النسخ', Icons.history_edu_outlined, ready: true),
      HubTool('عقود المحلات', Icons.description_outlined, ready: true),
      HubTool('رسائل الدعم', Icons.forum_outlined, ready: true),
      HubTool('خريطة المحلات', Icons.map_outlined, ready: true),
      HubTool('مقارنة المحلات', Icons.compare_arrows, ready: true),
    ],
  ),
  (
    'المال والتقارير',
    [
      HubTool('الدفعات والتذكير', Icons.payments_outlined, ready: true),
      HubTool('السجل والتصدير', Icons.receipt_long_outlined, ready: true),
      HubTool('تعدد العملات', Icons.currency_exchange, ready: true),
      HubTool('إحصائيات الاستعمال', Icons.insights_outlined, ready: true),
    ],
  ),
  (
    'الحساب والأمان',
    [
      HubTool('بحث عام', Icons.search, ready: true),
      HubTool('موظفي الدعم', Icons.support_agent_outlined, ready: true),
      HubTool('شاشة الدخول', Icons.login, ready: true),
      HubTool('بصمة و PIN', Icons.pin_outlined, ready: true),
      HubTool('قفل تلقائي', Icons.lock_clock_outlined, ready: true),
      HubTool('حظر الأجهزة', Icons.phonelink_lock_outlined, ready: true),
      HubTool('تصدير القاعدة', Icons.archive_outlined, ready: true),
      HubTool('وضع ليلي', Icons.dark_mode_outlined, ready: true),
    ],
  ),
];

/// Short names for the side bar / category pills.
const hubGroupIcons = <IconData>[
  Icons.monitor_heart_outlined,
  Icons.tune,
  Icons.storefront_outlined,
  Icons.account_balance_wallet_outlined,
  Icons.shield_outlined,
];

/// Round icon capsule used by every row (filled when the tool is ready).
class IconCapsule extends StatelessWidget {
  IconCapsule(this.icon, {super.key, this.filled = true, this.size = 40});
  final IconData icon;
  final bool filled;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: filled ? HubColors.line : null,
      border: Border.all(
        color: filled ? HubColors.line : HubColors.outline,
        width: 1.4,
      ),
    ),
    child: Icon(
      icon,
      size: size * 0.5,
      color: filled ? HubColors.onSand : HubColors.line,
    ),
  );
}

/// Wide oval button for one tools category (home screen, design «ب»).
class CategoryPill extends StatelessWidget {
  CategoryPill(this.index, {super.key, required this.onTap});
  final int index;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final (title, tools) = hubToolGroups[index];
    return Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: Material(
        color: HubColors.card,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: ValueKey('cat_$index'),
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(8, 8, 18, 8),
            child: Row(
              children: [
                IconCapsule(hubGroupIcons[index], size: 44),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${tools.length} أدوات',
                  style: TextStyle(color: HubColors.label, fontSize: 13),
                ),
                SizedBox(width: 6),
                Icon(Icons.chevron_right, color: HubColors.outline),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One panel listing [tools] as rows (icon capsule, name, chevron).
class ToolList extends StatelessWidget {
  ToolList(this.tools, {super.key, required this.onOpen});
  final List<HubTool> tools;
  final void Function(HubTool) onOpen;

  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    child: Column(
      children: [
        for (var i = 0; i < tools.length; i++) ...[
          if (i > 0)
            Divider(
              height: 1,
              color: HubColors.outline.withValues(alpha: 0.35),
            ),
          InkWell(
            onTap: () => onOpen(tools[i]),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  IconCapsule(tools[i].icon, filled: tools[i].ready),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(tools[i].label, style: TextStyle(fontSize: 15)),
                  ),
                  if (!tools[i].ready) ...[
                    PillTag('تحتاج إلى قرار'),
                    SizedBox(width: 6),
                  ],
                  Icon(Icons.chevron_right, color: HubColors.outline),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// All tools whose name contains [q] (home search).
List<HubTool> searchTools(String q) => [
  for (final (_, tools) in hubToolGroups)
    for (final t in tools)
      if (t.label.contains(q.trim())) t,
];
