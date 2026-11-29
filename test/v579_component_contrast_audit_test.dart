import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/studio_accessibility_audit.dart';

void main() {
  test('flags unreadable custom component accent', () {
    final cards = [
      {
        'id': 'dc_1',
        'title': 'Contrast',
        'body': '',
        'kind': 'note',
        'backgroundColor': '#FFFFFF',
        'foregroundColor': '#000000',
        'autoContrast': false,
        'gradientStrength': 0,
        'components': [
          {
            'type': 'text',
            'content': 'Unreadable',
            'customAccent': true,
            'accentColor': '#FFFFFF'
          }
        ]
      },
    ];
    final findings = StudioAccessibilityAudit.inspect(cards);
    expect(findings.any((f) => f.code == 'COMPONENT_ACCENT_CONTRAST_AA'), true);
  });
  test('does not flag high-contrast custom component accent', () {
    final cards = [
      {
        'id': 'dc_1',
        'title': 'Contrast',
        'body': '',
        'kind': 'note',
        'backgroundColor': '#FFFFFF',
        'foregroundColor': '#000000',
        'autoContrast': false,
        'gradientStrength': 0,
        'components': [
          {
            'type': 'text',
            'content': 'Readable',
            'customAccent': true,
            'accentColor': '#000000'
          }
        ]
      },
    ];
    final findings = StudioAccessibilityAudit.inspect(cards);
    expect(
        findings.any((f) => f.code == 'COMPONENT_ACCENT_CONTRAST_AA'), false);
  });
}
