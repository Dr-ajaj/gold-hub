/// The buttons an employee of the hub can be given (approved list,
/// 2026-12-26). The keys are the ones the servers check: hub v023, shop v186.
library;

typedef Perm = ({String key, String title, String sub});

Perm _p(String key, String title, [String sub = '']) =>
    (key: key, title: title, sub: sub);

final staffGroups = <(String, List<Perm>)>[
  (
    'رسائل الدعم',
    [
      _p('chat.read', 'قراءة المحادثات'),
      _p('chat.reply', 'الرد بالكتابة والصورة والصوت'),
      _p('chat.staff', 'مراسلة موظفي المحل', 'يقرأ محادثاتهم أيضاً'),
      _p('chat.close', 'إغلاق المحادثة', 'تُحذف من خادم المحل'),
    ],
  ),
  (
    'المحل',
    [
      _p(
        'shop.status',
        'حالة المحل وأجهزته',
        'مع سجل نشاطه، بلا أرقام المحل',
      ),
      _p('shop.notes', 'الملاحظات والزيارات'),
      _p('shop.info', 'بيانات المحل', 'رقم صاحبه وعنوانه ودوامه'),
      _p('shop.message', 'رسالة لصاحب المحل'),
      _p('shop.theme', 'الثيم وشاشة الأسعار'),
    ],
  ),
  (
    'موظفو المحل',
    [
      _p('members.requests', 'قبول الطلبات ورفضها', 'مع تأكيد البريد'),
      _p('members.edit', 'إضافة موظف وتعديله وتعطيله'),
      _p('members.block', 'حظر موظف وإزالته من المحل'),
    ],
  ),
  (
    'الأجهزة',
    [
      _p('devices.decide', 'الموافقة على جهاز وحظره'),
      _p('devices.rules', 'عدد الأجهزة المسموح'),
    ],
  ),
  (
    'الأدوات والباقة',
    [
      _p('tools.switches', 'فتح الأدوات وإقفالها وحدودها'),
      _p('tools.package', 'باقة المحل'),
      _p('tools.news', 'صفحة «ما الجديد»'),
    ],
  ),
  (
    'الترخيص والدفع',
    [
      _p('license.extend', 'التمديد والمهلة', 'سنة على الأكثر كل مرة'),
      _p('money.view', 'رؤية الدفعات والأسعار والعقود'),
      _p('money.pay', 'تسجيل دفعة وموعدها'),
      _p('money.edit', 'تعديل السعر والعقد'),
    ],
  ),
  (
    'الأعطال والصيانة',
    [
      _p('care.crashes', 'الأعطال وتعليمها محلولة'),
      _p('care.servers', 'صحة السيرفرات'),
      _p('care.backup', 'أخذ نسخة من إعدادات المحل'),
      _p('care.push', 'تجربة إشعارات الموبايل'),
    ],
  ),
  (
    'أعمال القاعدة',
    [
      _p('office.leads', 'الزبائن المحتملون والتذكيرات'),
      _p('office.templates', 'قوالب الرسائل وسجل النسخ'),
    ],
  ),
];

final staffKeys = {
  for (final (_, list) in staffGroups)
    for (final p in list) p.key,
};

const _support = {'chat.read', 'chat.reply', 'shop.status', 'shop.notes'};

/// Ready sets: (kind, title, buttons). «أختار بنفسي» starts with nothing on.
const staffKinds = <(String, String, Set<String>)>[
  ('support', 'دعم فقط', _support),
  (
    'tech',
    'دعم فني',
    {
      ..._support,
      'members.requests',
      'devices.decide',
      'care.crashes',
      'care.servers',
      'care.backup',
    },
  ),
  (
    'accounts',
    'محاسبة',
    {'money.view', 'money.pay', 'money.edit', 'license.extend'},
  ),
  ('custom', 'أختار بنفسي', {}),
];

/// A button that shows nothing without another one.
const staffNeeds = <String, String>{
  'chat.reply': 'chat.read',
  'chat.staff': 'chat.read',
  'chat.close': 'chat.read',
  'money.pay': 'money.view',
  'money.edit': 'money.view',
};

/// [on] with [key] switched, together with what it needs or what needs it.
Set<String> staffToggle(Set<String> on, String key, bool value) => value
    ? {...on, key, ?staffNeeds[key]}
    : ({...on}
        ..remove(key)
        ..removeWhere((k) => staffNeeds[k] == key));

/// Which ready set [perms] is now ('custom' = none of them).
String staffKindOf(Set<String> perms) => staffKinds
    .firstWhere(
      (k) => k.$3.length == perms.length && k.$3.containsAll(perms),
      orElse: () => staffKinds.last,
    )
    .$1;

String staffKindAr(String? kind) => staffKinds
    .firstWhere((k) => k.$1 == kind, orElse: () => staffKinds.last)
    .$2;

/// A row of «آخر ما فعله الموظفون» (the last five names are written by the
/// hub's server itself, see `staff_log` in v023).
String staffActionAr(Object? a) => switch (a) {
  'support_reply' => 'ردّ على رسالة',
  'support_close' => 'أغلق محادثة',
  'support_accept' => 'قبل طلب محادثة',
  'support_open' => 'فتح جلسة دعم',
  'support_end' => 'أنهى جلسة دعم',
  'payment' => 'سجّل دفعة',
  'set_license' => 'مدّد الترخيص',
  'set_lock_grace' => 'غيّر المهلة قبل القفل',
  'set_owner_message' => 'كتب رسالة لصاحب المحل',
  'set_theme' => 'غيّر الثيم',
  'set_screen_theme' => 'غيّر ثيم شاشة الأسعار',
  'set_block' => 'حظر موظفاً أو رفع حظره',
  'add_member' => 'أضاف موظفاً للمحل',
  'save_member' => 'عدّل موظفاً في المحل',
  'remove_member' => 'أزال موظفاً من المحل',
  'delete_account' => 'حذف حساب موظف نهائياً',
  'create_account' => 'أنشأ حساب دخول لموظف بكلمة سر',
  'shop_reset' => 'صفّر بيانات المحل كاملة',
  'approve_user' => 'قبل طلب دخول',
  'reject_user' => 'رفض طلب دخول',
  'confirm_email' => 'أكّد بريداً',
  'device_block' => 'حظر جهازاً أو سمح به',
  'device_rules' => 'غيّر عدد الأجهزة',
  'device_delete' => 'حذف جهازاً من القائمة',
  'set_feature' || 'set_feature_limits' => 'غيّر أداة في المحل',
  'set_staff_limit' => 'غيّر عدد الموظفين المسموح',
  'set_package' || 'set_plan' => 'غيّر الباقة',
  'set_karats' => 'غيّر عيارات المحل',
  'upsert_whats_new' ||
  'set_whats_new_show' ||
  'set_shop_whats_new' => 'عدّل «ما الجديد»',
  'backup' => 'أخذ نسخة احتياطية',
  'set_contract' || 'staff_contracts' => 'عدّل عقداً',
  'staff_shop_notes' => 'كتب ملاحظة',
  'staff_shop_visits' => 'سجّل زيارة',
  'staff_shop_profiles' => 'عدّل بيانات المحل',
  'staff_billing' => 'عدّل السعر أو الموعد أو بيانات المالك',
  'staff_crash_reports' => 'علّم عطلاً محلولاً',
  'staff_leads' => 'عدّل الزبائن المحتملين',
  'staff_reminders' => 'عدّل التذكيرات',
  'staff_message_templates' => 'عدّل قوالب الرسائل',
  'staff_changelog' => 'كتب في سجل النسخ',
  _ => '$a',
};
