import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_program.dart';

/// Section 02 item 04 (البرامج): caps, rounding and boundary rules checked by hand.
void main() {
  test(
      'instructors keep at most ten unique names and drop blanks, duplicates and long names',
      () {
    final many = [for (var i = 1; i <= 12; i++) 'م$i'];
    final kept = AcademyProgram.cleanInstructors(many);
    expect(kept.length, 10);
    expect(kept.last, 'م10');

    expect(
        AcademyProgram.cleanInstructors(['أ', 'أ', ' ب ', '', 5]), ['أ', 'ب']);
    expect(AcademyProgram.cleanInstructors(['x' * 81]), isEmpty);
    expect(AcademyProgram.cleanInstructors(['x' * 80]), ['x' * 80]);
  });

  test(
      'progress rounds down, ignores archived lessons, and a program with no lessons shows zero',
      () {
    final nodes = <Map<String, dynamic>>[
      {'id': 'p1', 'type': 'program', 'parentId': null, 'archived': false},
      {'id': 'l1', 'type': 'lesson', 'parentId': 'p1', 'archived': false},
      {'id': 'l2', 'type': 'lesson', 'parentId': 'p1', 'archived': false},
      {'id': 'l3', 'type': 'lesson', 'parentId': 'p1', 'archived': false},
      {'id': 'l4', 'type': 'lesson', 'parentId': 'p1', 'archived': true},
    ];
    final progressRows = <Map<String, dynamic>>[
      {'id': 'l1', 'status': 2},
      {'id': 'l2', 'status': 1},
      {'id': 'l4', 'status': 2},
    ];
    expect(AcademyProgram.progress('p1', nodes, progressRows),
        {'lessons': 3, 'completed': 1, 'percent': 33});

    expect(AcademyProgram.progress('p1', [nodes.first], const []),
        {'lessons': 0, 'completed': 0, 'percent': 0});
  });

  test(
      'reaching the threshold exactly qualifies, and a blank title is reported first',
      () {
    final qualified = AcademyProgram.certificateStatus(
        progress: {'percent': 80}, threshold: 80, certificateTitle: 'شهادة');
    expect(qualified, 'مؤهل للشهادة: 80%');

    final noTitle = AcademyProgram.certificateStatus(
        progress: {'percent': 100}, threshold: 80, certificateTitle: '   ');
    expect(noTitle, 'لم يُحدد عنوان الشهادة');
  });

  test(
      'a certificate title is limited to 120 characters and equal start and end dates are allowed',
      () {
    expect(
        AcademyProgram.fieldIssues(
            {'id': 'p1', 'type': 'program', 'certificateTitle': 'x' * 121}),
        ['عنوان الشهادة غير صالح: p1']);
    expect(
        AcademyProgram.fieldIssues(
            {'id': 'p1', 'type': 'program', 'certificateTitle': 'x' * 120}),
        isEmpty);

    final issues = AcademyProgram.publishIssues({
      'id': 'p1',
      'type': 'program',
      'instructors': ['م'],
      'completionPercent': 80,
      'startDate': '2026-11-10',
      'endDate': '2026-11-10',
    }, [
      {'id': 'c1', 'type': 'course', 'parentId': 'p1', 'archived': false},
    ]);
    expect(issues, isEmpty);
  });
}
