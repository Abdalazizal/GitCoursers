import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_profiles.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  final known = HomeHub.shortcutIds.toSet();
  test('removes unknown and repeated destinations', () {
    expect(
        HomeShortcutProfiles.cleanIds(
            ['learning', 'bad', 'learning', 'focus'], known),
        ['learning', 'focus']);
  });
  test('profiles persist through settings normalization', () {
    final profiles = HomeShortcutProfiles.save(
        null,
        'الدراسة',
        ['focus', 'learning'],
        {
          'focus': {'color': 'purple'}
        },
        known);
    final normalized =
        HomeHub.normalizeSettings({'shortcutProfiles': profiles});
    final saved = (normalized['shortcutProfiles'] as Map)['الدراسة'] as Map;
    expect(saved['shortcuts'], ['focus', 'learning']);
    expect((saved['styles'] as Map)['focus']['color'], 'purple');
  });
  test('saved profile does not alias original input list', () {
    final ids = <String>['focus'];
    final profiles = HomeShortcutProfiles.save(null, 'one', ids, {}, known);
    ids.add('books');
    expect(profiles['one']!['shortcuts'], ['focus']);
  });
  test('invalid names rejected', () {
    expect(() => HomeShortcutProfiles.save(null, ' ', [], {}, known),
        throwsFormatException);
  });
}
