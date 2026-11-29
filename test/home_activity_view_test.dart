import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_view.dart';

Map<String, dynamic> event(String id, String type, DateTime at) => {
      'id': id,
      'type': type,
      'title': 'عنصر $id',
      'detail': 'نتيجة $id',
      'timestamp': at.toUtc().toIso8601String(),
      'entityId': 'src-$id',
    };

void main() {
  // Noon UTC keeps the local calendar day the same in every time zone used by the app.
  final now = DateTime.utc(2026, 11, 16, 12);
  final events = [
    event('today', 'task', DateTime.utc(2026, 11, 16, 12)),
    event('six', 'lesson', DateTime.utc(2026, 11, 10, 12)),
    event('seven', 'focus', DateTime.utc(2026, 11, 9, 12)),
    event('thirty', 'assessment', DateTime.utc(2026, 10, 18, 12)),
    event('old', 'assessment', DateTime.utc(2026, 9, 1, 12)),
  ];

  test('periods select today, last seven days and last thirty days', () {
    expect(HomeActivityView.inPeriod(events, 'all', now).length, 5);
    expect(HomeActivityView.inPeriod(events, 'today', now).map((e) => e['id']),
        ['today']);
    expect(HomeActivityView.inPeriod(events, 'week', now).map((e) => e['id']),
        ['today', 'six']);
    expect(HomeActivityView.inPeriod(events, 'month', now).map((e) => e['id']),
        ['today', 'six', 'seven', 'thirty']);
    expect(() => HomeActivityView.inPeriod(events, 'year', now),
        throwsArgumentError);
  });

  test('hiding assessments replaces only assessment text and keeps identifiers',
      () {
    final shown = HomeActivityView.privacy(events, hideAssessments: true);
    final hidden = shown.firstWhere((e) => e['id'] == 'thirty');
    expect(hidden['title'], 'تقييم مخفي');
    expect(hidden['detail'], HomeActivityView.hiddenDetail);
    expect(hidden['entityId'], 'src-thirty');
    final task = shown.firstWhere((e) => e['id'] == 'today');
    expect(task['detail'], 'نتيجة today');
    expect(
        events.firstWhere((e) => e['id'] == 'thirty')['title'], 'عنصر thirty');
  });

  test('source labels cover each activity type', () {
    expect(HomeActivityView.sourceLabel({'type': 'action'}), 'خطة الدراسة');
    expect(HomeActivityView.sourceLabel({'type': 'lesson'}), 'عنصر تعليمي');
    expect(HomeActivityView.sourceLabel({'type': 'assessment'}), 'تقييم');
    expect(HomeActivityView.sourceLabel({'type': 'focus'}), 'جلسة تركيز');
    expect(HomeActivityView.sourceLabel({'type': 'x'}), 'مصدر غير معروف');
  });
}
