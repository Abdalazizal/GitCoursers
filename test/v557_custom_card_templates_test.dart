import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_layout.dart';

void main() {
  test('four safe template kinds are retained', () {
    final settings = HomeHub.normalizeSettings({
      'customCardKinds': {
        'custom_1': 'note',
        'custom_2': 'checklist',
        'custom_3': 'metric',
        'custom_4': 'quote',
      },
    });
    expect((settings['customCardKinds'] as Map).length, 4);
  });

  test('unknown template kinds and non-custom keys are rejected', () {
    final settings = HomeHub.normalizeSettings({
      'customCardKinds': {'custom_1': 'remote_script', 'welcome': 'note'},
    });
    expect(settings['customCardKinds'], isEmpty);
  });

  test('custom card order stays stable after normalization', () {
    expect(HomeLayout.normalize(['custom_2', 'custom_1', 'custom_2']),
        ['custom_2', 'custom_1']);
  });
}
