import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/learning/recent_activity.dart';

void main() {
  test('rescheduleTask moves only the matching task to the chosen date', () {
    final plan = [
      {'id': 'a', 'title': 'أ', 'date': '2026-11-10', 'done': false},
      {'id': 'b', 'title': 'ب', 'date': '2026-11-11', 'done': false},
    ];
    final next = HomeHub.rescheduleTask(plan, 'a', DateTime(2026, 11, 17, 15));
    expect(next[0]['date'], '2026-11-17');
    expect(next[1]['date'], '2026-11-11');
    expect(plan[0]['date'], '2026-11-10');
    expect(
        () => HomeHub.rescheduleTask(plan, 'missing', DateTime(2026, 11, 17)),
        throwsA(isA<FormatException>()));
  });

  test('activity filter keeps one kind, and all keeps every row', () {
    final rows = <Map<String, String>>[
      {'kind': 'task', 'title': 'مهمة'},
      {'kind': 'lesson', 'title': 'درس'},
      {'kind': 'assessment', 'title': 'تقييم'},
    ];
    expect(RecentActivity.filter(rows, 'all').length, 3);
    expect(RecentActivity.filter(rows, 'lesson').single['title'], 'درس');
    expect(RecentActivity.filter(rows, 'task').length, 1);
    expect(RecentActivity.filter(const [], 'task'), isEmpty);
  });
}
