import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  test('context rules persist for recognized cards and allowed modes', () {
    final prefs = HomeHub.normalizeSettings({
      'cardContextRules': {
        'today': 'tasks',
        'progress': 'assessments',
        'welcome': 'invalid',
        'unknown_card': 'tasks'
      },
    });
    final rules = prefs['cardContextRules'] as Map;
    expect(rules['today'], 'tasks');
    expect(rules['progress'], 'assessments');
    expect(rules.containsKey('welcome'), false);
    expect(rules.containsKey('unknown_card'), false);
  });
}
