import 'package:material_ui/material_ui.dart';

import 'shell/ui.dart';
import 'theme.dart';
import 'tool_screens_2.dart';

/// PREVIEW ONLY: package catalog and shop data (nothing is saved yet).
class Plan {
  const Plan(
    this.name,
    this.desc,
    this.base,
    this.month,
    this.lifeBase,
    this.life,
  );
  final String name, desc, base, month, lifeBase, life;
}

const plans = [
  Plan(
    'الأساسية',
    'الحسبة الكاملة والفواتير والعملاء',
    '199',
    '149',
    '8,900',
    '7,120',
  ),
  Plan(
    'الاحترافية',
    'تضيف المخزون بالقطعة والصندوق اليومي',
    '299',
    '249',
    '12,900',
    '10,320',
  ),
  Plan(
    'الشاملة',
    'تضيف الفروع ولوحة المالك والمصروفات',
    '399',
    '349',
    '18,900',
    '15,120',
  ),
  Plan(
    'الماسية',
    'كل المزايا مع ثماني مزايا حصرية',
    '499',
    '449',
    '21,900',
    '17,520',
  ),
];

Widget _edit() => ActText('تعديل', onTap: () {});
Widget _val(String t) => EndNote(t, color: HubColors.text);
DRow _row(String t, String v) => DRow(title: t, end: [_val(v)], onTap: () {});

class PlansScreen extends StatelessWidget {
  const PlansScreen({super.key});
  @override
  Widget build(BuildContext context) => ToolFrame2('الباقات', [
    Sec(
      end: ActText('+ باقة', onTap: () {}),
      title: 'باقات السوق السعودي',
      children: [
        for (final p in plans)
          DRow(
            title: p.name,
            sub: p.desc,
            onTap: () {},
            end: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _val('${p.month} ر.س شهرياً'),
                  EndNote('${p.life} ر.س دائم'),
                ],
              ),
            ],
          ),
      ],
    ),
  ]);
}

class PlanEditScreen extends StatelessWidget {
  const PlanEditScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = plans[1];
    return ToolFrame2('الباقة ${p.name}', [
      Sec(
        title: 'التعريف',
        end: _edit(),
        children: [
          _row('الاسم', p.name),
          DRow(title: 'الوصف', sub: p.desc),
        ],
      ),
      Sec(
        title: 'السعر (ر.س)',
        end: _edit(),
        children: [
          _row('شهري: السعر الأساسي', p.base),
          _row('شهري: بعد الخصم', p.month),
          _row('دائم: السعر الأساسي', p.lifeBase),
          _row('دائم: بعد الخصم', p.life),
        ],
      ),
      Sec(
        title: 'الحدود',
        end: _edit(),
        children: [
          _row('الفروع', '3'),
          _row('المستخدمون', 'المالك + 6'),
          _row('القطع', '2,000'),
          _row('المجموعات', '10'),
          _row('العيارات', '5'),
          _row('الورشات', '12'),
        ],
      ),
      ...featureSecs(1),
    ]);
  }
}

const tierFeatures = [
  (
    'الأساسية',
    [
      'الحسبة الكاملة: بيع وشراء وتبديل',
      'المسودات والأسعار اليومية',
      'حاسبة زكاة الذهب',
      'باركود ورمز QR لكل قطعة',
      'التقارير بالغرام',
      'سجل العملاء والديون',
      'الفواتير عبر واتساب',
      'الفوترة الإلكترونية ZATCA',
      'الصلاحيات والنسخ الاحتياطي',
      'الدعم الفني',
    ],
  ),
  (
    'الاحترافية',
    [
      'المخزون بالقطعة',
      'طباعة الملصقات',
      'حساب الكسر',
      'إدارة الصندوق اليومي',
      'مقارنة أداء الفروع والموظفين',
    ],
  ),
  (
    'الشاملة',
    [
      'المصروفات ودراسات الجدوى',
      'نقل البضاعة بين الفروع',
      'لوحة تحكم المالك',
      'دعم أولوية',
    ],
  ),
  (
    'الماسية',
    [
      'الدرع الذهبي',
      'المعرض الحي',
      'الألبوم الخاص',
      'كبار العملاء',
      'عين الخبير',
      'بوصلة المواسم',
      'صائد الفرص',
      'ميزان الثروة',
    ],
  ),
  (
    'أدوات إضافية',
    [
      'تحديث الأسعار التلقائي',
      'الورشة',
      'طلبات التفصيل',
      'التصليح',
      'تنبيه حركة السعر',
    ],
  ),
];

/// Every feature as a switch; tiers up to [level] are on.
List<Widget> featureSecs(int level) => [
  for (var t = 0; t < tierFeatures.length; t++)
    Sec(
      title: t < 4 ? 'مزايا ${tierFeatures[t].$1}' : tierFeatures[t].$1,
      children: [
        for (final name in tierFeatures[t].$2)
          DRow(
            title: name,
            onTap: () {},
            end: [
              SizedBox(
                height: 26,
                child: FittedBox(
                  child: Switch(value: t <= level, onChanged: (_) {}),
                ),
              ),
            ],
          ),
      ],
    ),
];

/// In the shop page, instead of «الخطة».
class ShopPlanCard extends StatelessWidget {
  const ShopPlanCard({super.key});
  @override
  Widget build(BuildContext context) => Sec(
    title: 'الباقة',
    children: [
      Padding(
        padding: EdgeInsets.all(10),
        child: SegBar(
          options: [
            for (final p in plans) (p.name, p.name),
            ('custom', 'مخصص'),
          ],
          selected: 'custom',
          onTap: (_) {},
        ),
      ),
      _row('تبدأ من', 'الاحترافية'),
      _row('السعر الشهري لهذا المحل', '220 ر.س'),
      _row('الفروع', '4'),
      _row('المستخدمون', 'المالك + 8'),
      DRow(title: 'كل الحدود والمزايا', onTap: () {}, end: [_edit()]),
    ],
  );
}

class ShopDataCard extends StatelessWidget {
  const ShopDataCard({super.key});
  @override
  Widget build(BuildContext context) => Sec(
    title: 'بيانات المحل',
    end: _edit(),
    children: [
      _row('اسم المحل', 'مجوهرات المثال'),
      _row('اسم صاحب المحل', 'صاحب المحل (مثال)'),
      _row('رقم الجوال', '05x xxx xxxx'),
      _row('البريد الإلكتروني', 'shop@example.com'),
      _row('رقم السجل التجاري', '10xxxxxxxx'),
      _row('الرقم الضريبي', '3xxxxxxxxxxxxxx'),
      _row('المدينة', 'الرياض'),
      _row('ساعات العمل', '10 ص – 11 م'),
      DRow(title: 'العنوان', sub: 'حي العليا، شارع العليا العام'),
      DRow(title: 'الوصف', sub: 'مجوهرات ذهب عيار 18 و21، تصاميم عرائس وهدايا'),
      DRow(
        title: 'الشعار',
        onTap: () {},
        end: [ActText('رفع', onTap: () {})],
      ),
      DRow(
        title: 'الموقع',
        sub: 'رابط خرائط Google',
        onTap: () {},
        end: [ActText('فتح', onTap: () {})],
      ),
    ],
  );
}
