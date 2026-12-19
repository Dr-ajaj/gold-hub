import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/shop_themes.dart';
import 'package:gold_hub/src/theme.dart';

void main() {
  test('every shop theme has all its colours', () {
    expect(shopThemes.map((t) => t.id), contains('dar_dahab'));
    for (final t in shopThemes) {
      expect(t.colors.length, 11, reason: t.id);
    }
  });

  test('Dar Dahab light = its own palette; dark keeps hub surfaces', () {
    final dd = shopThemes.firstWhere((t) => t.id == 'dar_dahab');
    HubColors.apply(false, dd);
    expect(HubColors.bg.toARGB32(), 0xFFF7F3ED);
    expect(HubColors.sand.toARGB32(), 0xFFC9A44A);
    HubColors.apply(true, dd);
    expect(HubColors.bg.toARGB32(), 0xFF121417);
    expect(HubColors.sand.toARGB32(), 0xFFC9A44A);
    HubColors.apply(true);
    expect(HubColors.sand.toARGB32(), 0xFFD4C4A8);
  });
}
