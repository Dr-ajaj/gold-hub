import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/github_usage.dart';

void main() {
  test('actions minutes with multipliers, other products ignored', () {
    final u = parseActionsUsage({
      'usageItems': [
        {
          'product': 'actions',
          'sku': 'actions_linux',
          'unitType': 'Minutes',
          'grossQuantity': 1000,
          'netAmount': 0,
        },
        {
          'product': 'actions',
          'sku': 'actions_windows',
          'unitType': 'Minutes',
          'grossQuantity': 200,
          'netAmount': 0,
        },
        {
          'product': 'actions',
          'sku': 'actions_macos',
          'unitType': 'minutes',
          'quantity': 30,
          'netAmount': 1.5,
        },
        {
          'product': 'actions',
          'sku': 'actions_storage',
          'unitType': 'GigabyteHours',
          'grossQuantity': 99,
        },
        {
          'product': 'packages',
          'sku': 'x',
          'unitType': 'Minutes',
          'grossQuantity': 500,
        },
      ],
    });
    expect(u.byOs, {'linux': 1000, 'windows': 200, 'macos': 30});
    expect(u.counted, 1700);
    expect(u.left, 300);
    expect(u.paid, 1.5);
  });
}
