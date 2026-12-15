import 'package:material_ui/material_ui.dart';

/// One pill sub-tab of a section: [tool] is the hub tool (its name in
/// `hubToolGroups`) shown in place; null = a page of the shell itself.
class SectionTab {
  const SectionTab(this.label, this.tool);
  final String label;
  final String? tool;
}

/// One entry of the side bar (the approved preview of the new panel).
class HubSection {
  const HubSection(
    this.title,
    this.icon, {
    this.sub = '',
    this.tabs = const [],
  });
  final String title;
  final IconData icon;
  final String sub;
  final List<SectionTab> tabs;
}

const secHome = 0;
const secShops = 1;
const secPlans = 2;
const secMessages = 3;
const secReleases = 4;
const secPayments = 5;
const secSupport = 6;
const secLog = 7;
const secBackup = 8;
const secSecurity = 9;

/// The 10 sections, in the preview's order. Every hub tool lives in one tab.
const hubSections = <HubSection>[
  HubSection('الرئيسية', Icons.home_outlined),
  HubSection('المحلات', Icons.storefront_outlined),
  HubSection(
    'الخطط والحدود',
    Icons.tune,
    sub: 'حدود كل محل وأدواتو، وتجربة الميزات على محل قبل الكل',
    tabs: [
      SectionTab('الحدود والأدوات', null),
      SectionTab('تجربة ميزة على محل', 'تجربة ميزة على محل'),
    ],
  ),
  HubSection(
    'الرسائل والإشعارات',
    Icons.chat_bubble_outline,
    sub: 'رسائل للمحلات، إشعارات الموبايل، والتنبيهات',
    tabs: [
      SectionTab('رسائل للمحلات', 'رسائل وثيمات وإقفال'),
      SectionTab('إشعارات الموبايل', 'إشعارات الموبايل'),
      SectionTab('قوالب الرسائل', 'قوالب الرسائل'),
      SectionTab('التنبيهات', 'التنبيهات'),
    ],
  ),
  HubSection(
    'الإصدارات',
    Icons.system_update_alt,
    sub: 'النسخ عند المحلات، شو تغيّر، والأعطال',
    tabs: [
      SectionTab('نسخ التطبيق', 'نسخ التطبيق'),
      SectionTab('سجل التغييرات', 'سجل تغييرات النسخ'),
      SectionTab('الأعطال', 'تقارير الأعطال'),
      SectionTab('تجربة على محل', 'تجربة ميزة على محل'),
      SectionTab('دقايق البناء', 'دقايق البناء'),
    ],
  ),
  HubSection(
    'المدفوعات',
    Icons.credit_card,
    sub: 'الدفعات والتذكير، العقود، والعملات',
    tabs: [
      SectionTab('الدفعات', 'الدفعات والتذكير'),
      SectionTab('العقود', 'عقود المحلات'),
      SectionTab('العملات', 'تعدد العملات'),
    ],
  ),
  HubSection(
    'رسائل الدعم',
    Icons.support_agent_outlined,
    sub: 'رسائل أصحاب المحلات، وملاحظاتك عن كل محل',
    tabs: [
      SectionTab('المحادثات', 'رسائل الدعم'),
      SectionTab('ملاحظات وتواصل', 'ملاحظات وتواصل'),
    ],
  ),
  HubSection(
    'السجل والتقارير',
    Icons.receipt_long_outlined,
    sub: 'كل حركة باللوحة، والتقارير والإحصائيات',
    tabs: [
      SectionTab('السجل', 'السجل والتصدير'),
      SectionTab('تقرير أسبوعي', 'تقرير أسبوعي'),
      SectionTab('الاستعمال', 'إحصائيات الاستعمال'),
      SectionTab('المقارنة', 'مقارنة المحلات'),
      SectionTab('صحة المحلات', 'تقييم صحة المحل'),
      SectionTab('الخريطة', 'خريطة المحلات'),
      SectionTab('أسعار الدهب', 'أسعار الدهب'),
      SectionTab('تصدير القاعدة', 'تصدير القاعدة'),
      SectionTab('بحث عام', 'بحث عام'),
    ],
  ),
  HubSection(
    'النسخ الاحتياطي',
    Icons.settings_backup_restore,
    sub: 'نسخ إعدادات المحلات، بترجع أي وحدة بكبسة',
    tabs: [SectionTab('النسخ', 'نسخ احتياطي')],
  ),
  HubSection(
    'الأمان',
    Icons.shield_outlined,
    sub: 'الأجهزة والفريق والصيانة وإعدادات اللوحة',
    tabs: [
      SectionTab('حظر الأجهزة', 'حظر الأجهزة'),
      SectionTab('موظفي الدعم', 'موظفي الدعم'),
      SectionTab('وضع الصيانة', 'وضع الصيانة'),
      SectionTab('صحة السيرفرات', 'صحة السيرفرات'),
      SectionTab('إعدادات اللوحة', 'وضع ليلي'),
    ],
  ),
];

/// Tools that open the same screen as another tool's tab.
const _sameScreen = {
  'قفل تلقائي': 'وضع ليلي',
  'وضع قراءة بس': 'وضع ليلي',
  'تأكيد بالبصمة': 'وضع ليلي',
  'بصمة و PIN': 'وضع ليلي',
  'شاشة الدخول': 'وضع ليلي',
};

/// Where a hub tool lives: (section, tab), or null (opened another way).
(int, int)? toolLocation(String tool) {
  final key = _sameScreen[tool] ?? tool;
  for (var s = 0; s < hubSections.length; s++) {
    final tabs = hubSections[s].tabs;
    for (var t = 0; t < tabs.length; t++) {
      if (tabs[t].tool == key) return (s, t);
    }
  }
  return null;
}
