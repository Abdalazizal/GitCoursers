import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_deep_link.dart';

void main() {
  test('only known section IDs are accepted', () {
    expect(HomeDeepLink.section({'section': 'section_01'}), 'section_01');
    expect(HomeDeepLink.section({'section': 'section_15'}), 'section_15');
    expect(HomeDeepLink.section({'section': 'section_16'}), isNull);
    expect(HomeDeepLink.section({'section': '../../settings'}), isNull);
  });
  test('deep link to first Home module uses stable catalog IDs', () {
    expect(
        HomeDeepLink.homeChild(
            {'section': 'section_01', 'child': 'section_01_item_08'}),
        'section_01_item_08');
    expect(
        HomeDeepLink.homeChild(
            {'section': 'section_01', 'child': 'section_01_item_09'}),
        isNull);
    expect(
        HomeDeepLink.homeChild(
            {'section': 'section_02', 'child': 'section_01_item_02'}),
        isNull);
  });
}
