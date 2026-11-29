import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_department_operations.dart';

void main() {
  Map<String, dynamic> staff(String id, String title, int? capacity,
          {String dept = 'd1'}) =>
      {
        'id': id,
        'type': 'staff',
        'departmentId': dept,
        'title': title,
        'role': 'teacher',
        'status': 'active',
        if (capacity != null) 'weeklyCapacityHours': capacity,
      };
  Map<String, dynamic> session(
          String id, String staffId, int day, int start, int end,
          {String status = 'scheduled', String dept = 'd1'}) =>
      {
        'id': id,
        'type': 'session',
        'departmentId': dept,
        'staffId': staffId,
        'weekday': day,
        'startMinute': start,
        'endMinute': end,
        'status': status,
      };

  test('planned minutes, sessions and days per staff, highest load first', () {
    final rows = AcademyDepartmentOperations.staffWorkload([
      staff('s1', 'أحمد', 4),
      staff('s2', 'منى', 10),
      staff('s3', 'خالد', null),
      session('a', 's1', 1, 480, 600), // 2h
      session('b', 's1', 3, 480, 660), // 3h -> 5h > 4h capacity
      session('c', 's2', 2, 600, 660), // 1h
      session('x', 's2', 2, 700, 900, status: 'cancelled'),
      session('o', 's9', 1, 0, 60), // unknown staff ignored
      staff('t1', 'قسم آخر', 1, dept: 'd2'),
      session('y', 't1', 1, 0, 600, dept: 'd2'),
    ], 'd1');
    expect(rows.map((r) => r['staffId']), ['s1', 's2', 's3']);
    final ahmad = rows.first;
    expect(ahmad['plannedMinutes'], 300);
    expect(ahmad['capacityMinutes'], 240);
    expect(ahmad['utilization'], 125);
    expect(ahmad['overCapacity'], isTrue);
    expect(ahmad['sessions'], 2);
    expect(ahmad['weekdays'], [1, 3]);
    expect(rows[1]['utilization'], 10, reason: 'cancelled session excluded');
    expect(rows[2]['utilization'], isNull, reason: 'no capacity set');
    expect(rows[2]['plannedMinutes'], 0);
  });
}
