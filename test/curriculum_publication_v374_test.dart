import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_publication.dart';

void main() {
  final time = DateTime.utc(2026, 11, 15);
  Map<String, dynamic> item(String id, String type, String? parent,
          {String status = 'published',
          String body = '',
          String outcome = '',
          String source = ''}) =>
      <String, dynamic>{
        ...AcademyCurriculum.create(
            id: id,
            type: type,
            title: id,
            parentId: parent,
            body: body,
            outcome: outcome,
            sourceRef: source,
            now: time),
        'status': status,
      };

  List<Map<String, dynamic>> hierarchy() => [
        item('f', 'field', null),
        item('d', 'discipline', 'f'),
        item('t', 'track', 'd', outcome: 'فهم المبادئ'),
        item('p', 'program', 't', outcome: 'تطبيق المبادئ'),
        item('c', 'course', 'p', outcome: 'تعلم أساسيات الدرس'),
        item('u', 'unit', 'c'),
        // V6.23+: a lesson needs a mastery mark (1–100) before publishing.
        {
          ...item('lesson', 'lesson', 'u',
              status: 'approved',
              outcome: 'شرح المفهوم',
              body: 'محتوى دراسي',
              source: 'ترخيص داخلي'),
          'masteryPercent': 70
        },
      ];

  test('publishes an approved lesson with parent, source and outcome', () {
    final rows = hierarchy();
    final errors = CurriculumPublication.issues(
        node: rows.last, nodes: rows, links: const []);
    expect(errors, isEmpty);
    final changed = [
      for (final row in rows)
        if (row['id'] == 'lesson') {...row, 'status': 'published'} else row
    ];
    expect(AcademyCurriculum.validateAll(changed, const []), isEmpty);
  });

  test('prevents publishing without provenance or learning outcome', () {
    final rows = hierarchy();
    final incomplete = {...rows.last, 'sourceRef': '', 'outcome': ''};
    expect(
        CurriculumPublication.issues(
            node: incomplete,
            nodes: [...rows.take(6), incomplete],
            links: const []),
        isNotEmpty);
    final issues = CurriculumPublication.issues(
        node: incomplete,
        nodes: [...rows.take(6), incomplete],
        links: const []);
    expect(issues.any((e) => e.contains('مخرجات')), isTrue);
    expect(issues.any((e) => e.contains('مرجع')), isTrue);
  });

  test('requires a published, unarchived parent and actual review', () {
    final rows = hierarchy();
    final draft = {...rows.last, 'status': 'draft'};
    final archivedParent = {...rows[5], 'archived': true};
    final modified = [...rows.take(5), archivedParent, draft];
    final problems = CurriculumPublication.issues(
        node: draft, nodes: modified, links: const []);
    expect(problems.any((e) => e.contains('الاعتماد المحلي')), isTrue);
    expect(problems.any((e) => e.contains('المستوى الأب')), isTrue);
  });

  test('requires prerequisite published before the dependent lesson', () {
    final rows = hierarchy();
    final prior = item('prior', 'lesson', 'u',
        status: 'draft', body: 'مقدمة', outcome: 'مفهوم', source: 'مرجع');
    final link = <String, dynamic>{
      'id': 'before_lesson',
      'beforeId': 'prior',
      'afterId': 'lesson'
    };
    final issues = CurriculumPublication.issues(
        node: rows.last, nodes: [...rows, prior], links: [link]);
    expect(issues.any((e) => e.contains('prior')), isTrue);
  });
}
