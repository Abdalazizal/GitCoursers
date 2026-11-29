import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_export.dart';
import 'package:smart_horizons_academy/core/home/home_activity_view.dart';

void main() {
  test('CSV quotes commas and spreadsheet-dangerous text as data', () {
    final csv = HomeActivityExport.csv([
      {
        'timestamp': '2026-11-19T12:00:00',
        'type': 'task',
        'title': 'مهمة, "مهمة"',
        'detail': 'سطر\nثاني'
      }
    ]);
    expect(csv, contains('"مهمة, ""مهمة"""'));
    expect(csv, contains('"سطر ثاني"'));
  });

  test('export respects privacy-masked assessment records', () {
    final masked = HomeActivityView.privacy([
      {
        'timestamp': '2026-11-19T12:00:00',
        'type': 'assessment',
        'title': 'سري للغاية',
        'detail': 'درجة 25'
      }
    ], hideAssessments: true);
    final csv = HomeActivityExport.csv(masked);
    expect(csv, isNot(contains('سري للغاية')));
    expect(csv, isNot(contains('درجة 25')));
    expect(csv, contains('تقييم مخفي'));
  });

  test('invalid timestamps are not counted as activity days', () {
    final result = HomeActivityExport.perDay([
      {'timestamp': 'invalid', 'type': 'task'},
      {'timestamp': '2026-11-19T12:00:00', 'type': 'task'},
      {'timestamp': '2026-11-19T13:00:00', 'type': 'lesson'},
    ]);
    expect(result.values.single, 2);
    expect(
        HomeActivityExport.counts([
          {'type': 'task'},
          {'type': 'task'}
        ])['task'],
        2);
  });
}
