import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/core/home/home_theme_backup.dart';

void main() {
  test('named themes keep valid color roles and discard malformed presets', () {
    final names = Appearance.normalizeSavedThemes({
      'جميل': {
        'seed': 0xFF7952E8,
        'accent': 0xFF20B9B1,
        'mode': 'light',
        'motion': true,
        'glass': false,
        'radius': 18,
        'fontScale': 1.0
      },
      'فاسد': {'seed': 'not-a-color', 'mode': 'dark'},
    });
    expect(names.containsKey('جميل'), isTrue);
    expect(names.containsKey('فاسد'), isFalse);
    expect(names['جميل']!['seed'], 0xFF7952E8);
    final record = <String, dynamic>{
      'id': 'appearance',
      'title': 'المظهر',
      'seed': 0xFF7952E8,
      'mode': 'light',
      'fontScale': 1.0,
      'radius': 18,
      'savedThemes': names
    };
    expect(HomeThemeBackup.validate([record]), isEmpty);
    expect(
        HomeThemeBackup.validate([
          {
            ...record,
            'savedThemes': {
              'خطأ': {'seed': 'text'}
            }
          }
        ]),
        isNotEmpty);
  });
}
