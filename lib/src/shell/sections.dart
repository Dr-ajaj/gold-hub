import 'package:material_ui/material_ui.dart';

/// One of the 4 pages of the hub (approved dense preview, 2026-12-15).
class HubPage {
  const HubPage(this.title, this.icon);
  final String title;
  final IconData icon;
}

const pageHome = 0;
const pageShops = 1;
const pageMessages = 2;
const pageSettings = 3;

/// The 4 pages, in the bar's order.
const hubPages = <HubPage>[
  HubPage('الرئيسية', Icons.home_outlined),
  HubPage('المحلات', Icons.storefront_outlined),
  HubPage('الرسائل', Icons.chat_bubble_outline),
  HubPage('الإعدادات', Icons.settings_outlined),
];

/// Where a hub tool can be reached now.
enum ToolPlace {
  /// «بدها إجراء» on the home page.
  home,

  /// The shops page (list, «محل جديد»).
  shops,

  /// Inside one shop's page.
  shopPage,

  /// The messages page.
  messages,

  /// The settings page.
  settings,

  /// «أدوات متقدمة» in the settings page.
  advanced,

  /// Kept in the code, no entry point (owner's decision 2026-12-15).
  hidden,
}

/// Every hub tool (names of `hubToolGroups`) and where it lives now.
const toolPlaces = <String, ToolPlace>{
  'التنبيهات': ToolPlace.home,
  'صحة السيرفرات': ToolPlace.advanced,
  'نسخ التطبيق': ToolPlace.settings,
  'تقرير أسبوعي': ToolPlace.hidden,
  'أسعار الدهب': ToolPlace.advanced,
  'تقييم صحة المحل': ToolPlace.hidden,
  'إشعارات الموبايل': ToolPlace.messages,
  'دقايق البناء': ToolPlace.hidden,
  'تقارير الأعطال': ToolPlace.settings,
  'رسائل وثيمات وإقفال': ToolPlace.messages,
  'تجربة ميزة على محل': ToolPlace.hidden,
  'وضع القراءة فقط': ToolPlace.settings,
  'تأكيد بالبصمة': ToolPlace.settings,
  'وضع الصيانة': ToolPlace.advanced,
  'قوالب الرسائل': ToolPlace.hidden,
  'لوحة مطوّر المحل': ToolPlace.shopPage,
  'محل جديد بضغطة': ToolPlace.shops,
  'ملف تسليم محل': ToolPlace.shops,
  'ملاحظات وتواصل': ToolPlace.shopPage,
  'نسخ احتياطي': ToolPlace.advanced,
  'سجل تغييرات النسخ': ToolPlace.hidden,
  'عقود المحلات': ToolPlace.advanced,
  'رسائل الدعم': ToolPlace.messages,
  'خريطة المحلات': ToolPlace.hidden,
  'مقارنة المحلات': ToolPlace.hidden,
  'الدفعات والتذكير': ToolPlace.advanced,
  'السجل والتصدير': ToolPlace.advanced,
  'تعدد العملات': ToolPlace.hidden,
  'إحصائيات الاستعمال': ToolPlace.hidden,
  'بحث عام': ToolPlace.hidden,
  'موظفي الدعم': ToolPlace.advanced,
  'شاشة الدخول': ToolPlace.settings,
  'بصمة و PIN': ToolPlace.settings,
  'قفل تلقائي': ToolPlace.settings,
  'حظر الأجهزة': ToolPlace.advanced,
  'تصدير القاعدة': ToolPlace.advanced,
  'وضع ليلي': ToolPlace.settings,
};

/// «أدوات متقدمة» rows, in order: (row title, tool name).
const advancedTools = <(String, String)>[
  ('السجل الكامل والتصدير', 'السجل والتصدير'),
  ('صحة السيرفرات', 'صحة السيرفرات'),
  ('أسعار الدهب', 'أسعار الدهب'),
  ('الأجهزة', 'حظر الأجهزة'),
  ('صيانة لكل المحلات', 'وضع الصيانة'),
  ('تصدير القاعدة', 'تصدير القاعدة'),
  ('الدفعات ومواعيدها', 'الدفعات والتذكير'),
  ('عقود المحلات', 'عقود المحلات'),
  ('النسخ الاحتياطي لكل المحلات', 'نسخ احتياطي'),
  ('الموظفون وصلاحياتهم', 'موظفي الدعم'),
];
