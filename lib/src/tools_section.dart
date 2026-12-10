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
      HubTool(
        'أسعار الدهب',
        Icons.show_chart,
        waiting: 'بدها قرار: مصدر الأسعار (سيرفر المحل ما بيسمح للمطوّر يقرأ الأسعار، فبدها تعديل صغير بالمحل أو مصدر عام)',
      ),
      HubTool('تقييم صحة المحل', Icons.health_and_safety_outlined, ready: true),
      HubTool(
        'إشعارات الموبايل',
        Icons.notifications_active_outlined,
        waiting: 'بدها إعداد منك: Firebase Cloud Messaging لإشعارات الموبايل',
      ),
      HubTool('دقايق البناء', Icons.timer_outlined, ready: true),
    ],
  ),
  (
    'التحكم بكل المحلات',
    [
      HubTool('رسائل وثيمات وإقفال', Icons.campaign_outlined, ready: true),
      HubTool('تجربة ميزة على محل', Icons.science_outlined, ready: true),
      HubTool('وضع قراءة بس', Icons.visibility_outlined, ready: true),
      HubTool(
        'تأكيد بالبصمة',
        Icons.fingerprint,
        waiting: 'بتنبنى مع «بصمة و PIN»',
      ),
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
      HubTool('محل جديد بكبسة', Icons.add_business_outlined, ready: true),
      HubTool('ملاحظات وتواصل', Icons.contact_phone_outlined, ready: true),
      HubTool('نسخ احتياطي', Icons.backup_outlined, ready: true),
      HubTool('سجل تغييرات النسخ', Icons.history_edu_outlined, ready: true),
      HubTool('عقود المحلات', Icons.description_outlined, ready: true),
      HubTool(
        'رسائل الدعم',
        Icons.forum_outlined,
        waiting:
            'بدها تعديل بتطبيق المحل (زر «راسل الدعم») بنسخة جاية من دار دهب',
      ),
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
      HubTool(
        'بصمة و PIN',
        Icons.pin_outlined,
        waiting: 'بدها قرار منك: شكل شاشة الـ PIN وإيمت تنطلب البصمة',
      ),
      HubTool('قفل تلقائي', Icons.lock_clock_outlined, ready: true),
      HubTool(
        'حظر الأجهزة',
        Icons.phonelink_lock_outlined,
        waiting: 'بدها تعديل بسيرفر المحل (ما في أمر لحظر جهاز هلق)',
      ),
      HubTool('تصدير القاعدة', Icons.archive_outlined, ready: true),
      HubTool('وضع ليلي', Icons.dark_mode_outlined, ready: true),
    ],
  ),
];

class ToolsSection extends StatelessWidget {
  ToolsSection({super.key, required this.onOpen});
  final void Function(HubTool) onOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > 700;
        final groups = [
          for (final (title, tools) in hubToolGroups)
            Panel(
              padding: EdgeInsets.fromLTRB(16, 18, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 4,
                        height: 18,
                        decoration: BoxDecoration(
                          color: HubColors.sage,
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 14),
                  GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 6,
                    childAspectRatio: 0.72,
                    children: [
                      for (final t in tools)
                        _ToolTile(t, onTap: () => onOpen(t)),
                    ],
                  ),
                ],
              ),
            ),
        ];
        if (!wide) {
          return Column(
            children: [
              for (final g in groups)
                Padding(padding: EdgeInsets.only(bottom: 12), child: g),
            ],
          );
        }
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final g in groups)
              SizedBox(width: (c.maxWidth - 12) / 2, child: g),
          ],
        );
      },
    );
  }
}

class _ToolTile extends StatelessWidget {
  _ToolTile(this.t, {required this.onTap});
  final HubTool t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: t.ready ? HubColors.line : null,
              border: Border.all(
                color: t.ready ? HubColors.line : HubColors.outline,
                width: 1.4,
              ),
            ),
            child: Icon(
              t.icon,
              color: t.ready ? HubColors.onSand : HubColors.line,
              size: 26,
            ),
          ),
          SizedBox(height: 8),
          Text(
            t.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.25,
              color: HubColors.text,
            ),
          ),
          if (!t.ready)
            Text(
              'بدها قرار',
              style: TextStyle(fontSize: 11, color: HubColors.label),
            ),
        ],
      ),
    );
  }
}
