import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_program.dart';

Map<String, dynamic> node(String id, String type, String title,
        {String? parentId, bool archived = false}) =>
    {
      ...AcademyCurriculum.create(
          id: id,
          type: type,
          title: title,
          parentId: parentId,
          now: DateTime.utc(2026, 11, 1)),
      'archived': archived
    };

void main() {
  test('instructors are trimmed, unique and at most 80 characters', () {
    expect(
        AcademyProgram.cleanInstructors(['  أحمد ', 'أحمد', '', 5, 'س' * 81]),
        ['أحمد']);
    expect(AcademyProgram.cleanInstructors('not a list'), isEmpty);
  });

  test('dates must be YYYY-MM-DD and real calendar days', () {
    expect(AcademyProgram.validDate('2026-11-16'), isTrue);
    expect(AcademyProgram.validDate(null), isTrue);
    expect(AcademyProgram.validDate(''), isTrue);
    expect(AcademyProgram.validDate('2026-13-01'), isFalse);
    expect(AcademyProgram.validDate('16/11/2026'), isFalse);
  });

  test('completion threshold accepts whole numbers from 1 to 100 only', () {
    expect(AcademyProgram.completionPercent(80), 80);
    expect(AcademyProgram.completionPercent(0), isNull);
    expect(AcademyProgram.completionPercent(101), isNull);
    expect(AcademyProgram.completionPercent('80'), isNull);
  });

  test(
      'progress counts completed lessons under the program, ignoring archived ones',
      () {
    final nodes = [
      node('P', 'program', 'برنامج'),
      node('C', 'course', 'دورة', parentId: 'P'),
      node('U', 'unit', 'وحدة', parentId: 'C'),
      node('L1', 'lesson', 'درس أ', parentId: 'U'),
      node('L2', 'lesson', 'درس ب', parentId: 'U'),
      node('L3', 'lesson', 'درس مؤرشف', parentId: 'U', archived: true),
    ];
    final rows = [
      {'id': 'L1', 'status': 2},
      {'id': 'L3', 'status': 2},
    ];
    expect(AcademyProgram.progress('P', nodes, rows),
        {'lessons': 2, 'completed': 1, 'percent': 50});
  });

  test('certificate status explains what is still missing', () {
    expect(
        AcademyProgram.certificateStatus(
            progress: {'percent': 50},
            threshold: 80,
            certificateTitle: 'شهادة'),
        'لم يصل إلى نسبة الإتمام بعد: 50% من 80%');
    expect(
        AcademyProgram.certificateStatus(
            progress: {'percent': 90},
            threshold: null,
            certificateTitle: 'شهادة'),
        'حدد نسبة الإتمام أولاً');
    expect(
        AcademyProgram.certificateStatus(
            progress: {'percent': 90}, threshold: 80, certificateTitle: ' '),
        'لم يُحدد عنوان الشهادة');
    expect(
        AcademyProgram.certificateStatus(
            progress: {'percent': 90},
            threshold: 80,
            certificateTitle: 'شهادة'),
        'مؤهل للشهادة: 90%');
  });

  test(
      'publishing a program needs instructors, a threshold and at least one course',
      () {
    final program = node('P', 'program', 'برنامج');
    expect(AcademyProgram.publishIssues(program, [program]), [
      'حدد مدرّساً واحداً على الأقل قبل نشر البرنامج',
      'حدد نسبة إتمام صحيحة من 1 إلى 100 قبل النشر',
      'أضف دورة واحدة على الأقل قبل نشر البرنامج',
    ]);
  });

  test('a start date after the end date is reported when publishing', () {
    final program = {
      ...node('P', 'program', 'برنامج'),
      'instructors': ['أحمد'],
      'completionPercent': 80,
      'startDate': '2026-12-01',
      'endDate': '2026-11-01'
    };
    final nodes = [program, node('C', 'course', 'دورة', parentId: 'P')];
    expect(AcademyProgram.publishIssues(program, nodes),
        ['تاريخ بداية البرنامج يجب ألا يكون بعد تاريخ نهايته']);
  });

  test('an invalid date is reported by the shared validation', () {
    final bad = {...node('P', 'program', 'برنامج'), 'startDate': '2026-13-01'};
    expect(AcademyCurriculum.validateNodes([bad]),
        contains('تاريخ البرنامج غير صالح (YYYY-MM-DD): P'));
  });

  test('strict calendar rejects normalized invalid days and accepts leap day',
      () {
    expect(AcademyProgram.validDate('2028-02-29'), isTrue);
    expect(AcademyProgram.validDate('2026-02-29'), isFalse);
    expect(AcademyProgram.validDate('2026-04-31'), isFalse);
    expect(AcademyProgram.validDate('2026-00-10'), isFalse);
    expect(AcademyProgram.validDate('2026-12-01T00:00:00'), isFalse);
    expect(AcademyProgram.validDate('0000-01-01'), isFalse);
  });

  test('delivery modes and optional seat capacity reject bad metadata', () {
    final program = {
      ...node('P', 'program', 'برنامج'),
      'deliveryMode': 'teleportation',
      'seatCapacity': 0
    };
    expect(
        AcademyCurriculum.validateNodes([program]),
        containsAll([
          'نمط تقديم البرنامج غير مدعوم: P',
          'سعة البرنامج غير صالحة (1–100000): P'
        ]));
    expect(AcademyProgram.validCapacity(null), isTrue);
    expect(AcademyProgram.validCapacity(100000), isTrue);
    expect(AcademyProgram.validCapacity(100001), isFalse);
    expect(AcademyProgram.validCapacity('25'), isFalse);
    expect(AcademyProgram.deliveryModes.keys, contains('blended'));
  });

  test('enrollment deadline cannot be later than end date', () {
    final program = {
      ...node('P', 'program', 'برنامج'),
      'startDate': '2026-11-01',
      'endDate': '2026-11-30',
      'enrollmentDeadline': '2026-12-01'
    };
    expect(AcademyCurriculum.validateNodes([program]),
        contains('آخر موعد للالتحاق بعد نهاية البرنامج: P'));
  });

  test('draft date ordering is validated before publication', () {
    final program = {
      ...node('P', 'program', 'برنامج'),
      'startDate': '2026-12-01',
      'endDate': '2026-11-30'
    };
    expect(AcademyCurriculum.validateNodes([program]),
        contains('تاريخ بداية البرنامج بعد نهايته: P'));
  });

  test(
      'program outline aggregates multiple courses while omitting archived branches',
      () {
    final nodes = [
      node('P', 'program', 'برنامج'),
      node('C1', 'course', 'دورة 1', parentId: 'P'),
      node('U1', 'unit', 'وحدة 1', parentId: 'C1'),
      {...node('L1', 'lesson', 'درس 1', parentId: 'U1'), 'durationSeconds': 75},
      node('C2', 'course', 'دورة 2', parentId: 'P'),
      node('U2', 'unit', 'وحدة 2', parentId: 'C2'),
      {
        ...node('L2', 'lesson', 'درس 2', parentId: 'U2'),
        'durationSeconds': 125
      },
      node('C3', 'course', 'دورة مؤرشفة', parentId: 'P', archived: true),
      node('U3', 'unit', 'وحدة مؤرشفة ضمن الدورة', parentId: 'C3'),
      node('L3', 'lesson', 'درس مؤرشف ضمن الدورة', parentId: 'U3'),
    ];
    expect(AcademyProgram.outline('P', nodes),
        {'courses': 2, 'units': 2, 'lessons': 2, 'seconds': 200});
    expect(
        AcademyProgram.progress('P', nodes, [
          {'id': 'L1', 'status': 2},
          {'id': 'L3', 'status': 2}
        ]),
        {'lessons': 2, 'completed': 1, 'percent': 50});
  });

  test('program outline and progress stop at cyclic data', () {
    final nodes = <Map<String, dynamic>>[
      {'id': 'P', 'type': 'program', 'parentId': 'C'},
      {'id': 'C', 'type': 'course', 'parentId': 'P'},
    ];
    expect(AcademyProgram.outline('P', nodes)['courses'], 1);
    expect(AcademyProgram.progress('P', nodes, []),
        {'lessons': 0, 'completed': 0, 'percent': 0});
  });

  test('legacy program metadata stays readable with new optional fields', () {
    final program = node('P', 'program', 'قديم');
    expect(AcademyProgram.fieldIssues(program), isEmpty);
    expect(AcademyProgram.validDeliveryMode(null), isTrue);
  });
}
