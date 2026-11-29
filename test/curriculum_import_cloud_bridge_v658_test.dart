import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_import_cloud_bridge.dart';

void main() {
  test(
      'unit/week/skill and lesson dependency are handed to separate reviewed engines',
      () {
    final course = AcademyCurriculum.create(
        id: 'course_1', type: 'course', title: 'الدورة', parentId: 'program_1');
    final unit = AcademyCurriculum.create(
        id: 'unit_1',
        type: 'unit',
        title: 'الوحدة',
        parentId: 'course_1',
        durationSeconds: 3600);
    final week = AcademyCurriculum.create(
        id: 'week_1', type: 'week', title: 'الأسبوع', parentId: 'unit_1');
    final first = AcademyCurriculum.create(
        id: 'lesson_1',
        type: 'lesson',
        title: 'الدرس الأول',
        parentId: 'week_1');
    final second = AcademyCurriculum.create(
        id: 'lesson_2',
        type: 'lesson',
        title: 'الدرس الثاني',
        parentId: 'week_1');
    final skill = AcademyCurriculum.create(
        id: 'skill_1', type: 'skill', title: 'مهارة', parentId: 'lesson_1');
    final result = CurriculumImportCloudBridge.prepare(
        AcademyImport(nodes: [
          unit,
          week,
          first,
          second,
          skill
        ], links: [
          {'id': 'link_1', 'beforeId': 'lesson_1', 'afterId': 'lesson_2'}
        ]),
        context: [course]);
    expect(result.issues, isEmpty);
    expect(result.records.map((e) => e['type']).toSet(),
        containsAll({'unit', 'week', 'lesson', 'skill', 'prerequisite'}));
    expect(
        result.records
            .firstWhere((e) => e['type'] == 'unit')['durationSeconds'],
        3600);
    final p = result.records.firstWhere((e) => e['type'] == 'prerequisite');
    expect((p['profile'] as Map)['targetId'], 'lesson_2');
  });
}
