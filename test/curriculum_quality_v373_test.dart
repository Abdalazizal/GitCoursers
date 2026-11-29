import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_quality.dart';

void main() {
  final at = DateTime.utc(2026, 11, 15);
  Map<String, dynamic> node(String id, String type, String? parentId) =>
      AcademyCurriculum.create(
          id: id,
          title: id,
          type: type,
          parentId: parentId,
          body: type == 'lesson' ? 'نص الدرس' : '',
          outcome: 'الهدف',
          sourceRef: 'مصدر',
          now: at);
  test('نسبة إنجاز الدراسة صفر عندما لا توجد دروس منشورة', () {
    final rows = [node('f', 'field', null), node('d', 'discipline', 'f')];
    final fraction = CurriculumQuality.coverage('f', rows, []);
    expect(fraction.total, 0);
    expect(fraction.fraction, 0);
    expect(CurriculumQuality.statusCounts(rows)['draft'], 2);
  });
  test('تغطي الدروس المنشورة في الفرع ولا تحسب المحتوى في فرع آخر', () {
    final chain = [
      'field',
      'discipline',
      'track',
      'program',
      'course',
      'unit',
      'week',
      'lesson'
    ];
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < chain.length; i++) {
      rows.add({
        ...node('r$i', chain[i], i == 0 ? null : 'r${i - 1}'),
        'status': 'published'
      });
    }
    rows.add({...node('elsewhere', 'field', null), 'status': 'published'});
    final coverage = CurriculumQuality.coverage('r0', rows, [
      {'id': 'r7', 'status': 2},
      {'id': 'elsewhere', 'status': 2}
    ]);
    expect(coverage.total, 1);
    expect(coverage.completed, 1);
    expect(coverage.fraction, 1);
    expect(CurriculumQuality.coverage('r4', rows, []).completed, 0);
    expect(CurriculumQuality.coverage('elsewhere', rows, []).total, 0);
  });
  test('تظهر مشاكل جودة المحتوى ولا تحول الفحص إلى إقرار اعتماد', () {
    final course = node('course', 'course', 'parent');
    final issue = CurriculumQuality.nodeIssues(course, [course], []);
    expect(issue.any((x) => x.contains('عناصر تعليمية فرعية')), isTrue);
    expect(issue.any((x) => x.contains('غير منشور')), isTrue);
  });
}
