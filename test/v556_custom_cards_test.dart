import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_layout.dart';

void main() {
  test(
      'new custom cards do not unexpectedly appear in existing default layouts',
      () {
    expect(
        HomeLayout.normalize(null).any(HomeLayout.customIds.contains), isFalse);
  });
  test('custom cards can be added once and hidden without deleting definitions',
      () {
    final cards =
        HomeLayout.setVisible(HomeLayout.normalize(null), 'custom_1', true);
    expect(cards.where((id) => id == 'custom_1').length, 1);
    expect(HomeLayout.setVisible(cards, 'custom_1', false),
        isNot(contains('custom_1')));
  });
  test('unknown card identifiers are rejected', () {
    expect(() => HomeLayout.setVisible([], 'custom_99', true),
        throwsFormatException);
  });
}
