import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/insights.dart';
import 'package:gold_hub/src/tool_screens_3.dart';

void main() {
  test('package line: package, way of paying, price', () {
    expect(
      contractPackageLine('الاحترافية', 'monthly', 249.0, 'SAR'),
      'الاحترافية · اشتراك شهري · 249 ر.س',
    );
    expect(contractPackageLine(null, 'once', null, null), 'دفعة واحدة');
  });

  test('a permanent contract has no end date', () {
    expect(
      contractDatesLine({'permanent': true, 'starts_on': '2026-12-26'}),
      'من 2026-12-26 · بلا تاريخ نهاية',
    );
  });

  test('a self-filled monthly contract leaves the alert to the payment', () {
    final now = DateTime(2026, 12, 26);
    Map<String, dynamic> c(bool auto) => {
      'shop_id': 'a',
      'auto': auto,
      'ends_on': '2026-12-28',
      'remind_days': 7,
    };
    expect(contractAlerts([c(true)], {}, now), isEmpty);
    expect(contractAlerts([c(false)], {}, now), hasLength(1));
  });
}
