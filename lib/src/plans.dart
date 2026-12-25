import 'package:material_ui/material_ui.dart';

import 'shell/ui.dart';
import 'theme.dart';
import 'tool_screens_2.dart';

/// PREVIEW ONLY: package catalog and shop data (nothing is saved yet).
class Plan {
  const Plan(this.name, this.desc, this.base, this.month, this.lifeBase, this.life);
  final String name, desc, base, month, lifeBase, life;
}

const plans = [
  Plan('الأساسية', 'الحسبة الكاملة والفواتير والعملاء', '199', '149', '8,900', '7,120'),
  Plan('الاحترافية', 'تضيف المخزون بالقطعة والصندوق اليومي', '299', '249', '12,900', '10,320'),
  Plan('الشاملة', 'تضيف الفروع ولوحة المالك والمصروفات', '399', '349', '18,900', '15,120'),
  Plan('الماسية', 'كل المزايا مع ثماني مزايا حصرية', '499', '449', '21,900', '17,520'),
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
            end: [_val('${p.month} ر.س شهرياً')],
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
      Sec(title: 'التعريف', end: _edit(), children: [
        _row('الاسم', p.name),
        DRow(title: 'الوصف', sub: p.desc),
      ]),
      Sec(title: 'السعر (ر.س)', end: _edit(), children: [
        _row('شهري: السعر الأساسي', p.base),
        _row('شهري: بعد الخصم', p.month),
        _row('دائم: السعر الأساسي', p.lifeBase),
        _row('دائم: بعد الخصم', p.life),
      ]),
      Sec(title: 'الحدود', end: _edit(), children: [
        _row('الفروع', '3'),
        _row('المستخدمون', 'المالك + 6'),
        _row('القطع', '2,000'),
        _row('الأشكال', '1,500'),
        _row('المجموعات', '10'),
        _row('العيارات', '5'),
        _row('الورشات', '12'),
      ]),
      Sec(title: 'المزايا', end: ActText('+ ميزة', onTap: () {}), children: [
        for (final (name, on) in const [
          ('المخزون بالقطعة', true),
          ('حساب الكسر', true),
          ('إدارة الصندوق اليومي', true),
          ('طباعة الملصقات', true),
          ('نقل البضاعة بين الفروع', false),
          ('المصروفات ودراسات الجدوى', false),
        ])
          DRow(title: name, onTap: () {}, end: [
            SizedBox(
              height: 26,
              child: FittedBox(child: Switch(value: on, onChanged: (_) {})),
            ),
          ]),
      ]),
    ]);
  }
}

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
      DRow(title: 'الوصف', sub: 'مجوهرات ذهب عيار 18 و21، تصاميم عرائس وهدايا'),
      DRow(title: 'العنوان', sub: 'الرياض، حي العليا، شارع العليا العام'),
      DRow(title: 'الموقع', sub: 'رابط خرائط Google', onTap: () {}, end: [
        ActText('فتح', onTap: () {}),
      ]),
    ],
  );
}
