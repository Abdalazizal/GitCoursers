import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_program_directory.dart';

void main() {
  final programs = <Map<String, dynamic>>[
    {
      'id': 'a',
      'title': 'البرمجة الذكية',
      'description': 'تطوير',
      'startDate': '2026-12-10',
      'deliveryMode': 'blended',
      'enrollmentState': 'open',
      'remainingSeats': 15
    },
    {
      'id': 'b',
      'title': 'إدارة المشاريع',
      'description': 'الأساسيات',
      'startDate': '2026-12-01',
      'deliveryMode': 'in_person',
      'enrollmentState': 'waitlist',
      'remainingSeats': 0
    },
    {
      'id': 'c',
      'title': 'تقنيات التعليم',
      'description': 'تعلّم',
      'startDate': '2026-12-02',
      'deliveryMode': 'blended',
      'enrollmentState': 'closed',
      'remainingSeats': 0
    },
  ];

  test('Arabic search normalizes spelling and respects word order', () {
    expect(
        AcademyProgramDirectory.visible(programs, query: 'البرمجه')
            .single['id'],
        'a');
    expect(
        AcademyProgramDirectory.visible(programs, query: 'التعليم تقنيات')
            .single['id'],
        'c');
    expect(AcademyProgramDirectory.visible(programs, query: 'كلمة غير موجودة'),
        isEmpty);
  });

  test('mode, server state and date sorting combine without modifying input',
      () {
    final rows = AcademyProgramDirectory.visible(programs,
        deliveryMode: 'blended', enrollmentState: 'open', sort: 'start');
    expect(rows.map((r) => r['id']), ['a']);
    expect(
        AcademyProgramDirectory.visible(programs, sort: 'start')
            .map((r) => r['id']),
        ['b', 'c', 'a']);
    expect(programs.first['id'], 'a');
  });

  test('admin roster filters only the server-provided rows', () {
    final sample = <Map<String, dynamic>>[
      {
        'studentUid': 'student_1',
        'status': 'admitted',
        'requestedOn': '2026-11-20'
      },
      {
        'studentUid': 'student_2',
        'status': 'waitlisted',
        'requestedOn': '2026-11-19'
      },
    ];
    expect(
        AcademyProgramDirectory.visibleApplications(sample,
                status: 'waitlisted')
            .single['studentUid'],
        'student_2');
    expect(
        AcademyProgramDirectory.visibleApplications(sample, query: 'student_1')
            .single['status'],
        'admitted');
    expect(
        AcademyProgramDirectory.visibleApplications(sample, query: '2026-11-19')
            .single['studentUid'],
        'student_2');
    expect(sample.length, 2);
  });

  test('metrics are only for loaded pages and labels distinguish waitlist', () {
    expect(AcademyProgramDirectory.loadedMetrics(programs),
        {'total': 3, 'open': 1, 'waitlist': 1, 'closed': 1});
    expect(
        AcademyProgramDirectory.stateLabel('waitlist'), 'التسجيل على الانتظار');
    expect(AcademyProgramDirectory.mayRequest('waitlist'), isTrue);
    expect(AcademyProgramDirectory.mayRequest('closed'), isFalse);
    // Older backends may omit the advisory field; apply remains server checked.
    expect(AcademyProgramDirectory.mayRequest(null), isTrue);
  });
}
