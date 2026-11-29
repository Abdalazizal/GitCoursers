import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_course.dart';
import 'package:smart_horizons_academy/core/academy/academy_program_seed.dart';

/// Section 02 item 05 (الدورات): copy scope and title rules, using the sample curriculum.
/// Subtree of one sample course: course + 2 units + 6 lessons = 9 nodes; 5 internal links.
void main() {
  final now = DateTime.utc(2026, 11, 16);
  final nodes = AcademyProgramSeed.nodes(now: now);
  final links = AcademyProgramSeed.links();

  test(
      'a copy adds the whole course subtree as drafts with the root title changed',
      () {
    final result = AcademyCourse.copyCourse(
        nodes: nodes,
        links: links,
        courseId: 'seed_program_basics_course',
        idPrefix: 'copy1',
        now: now);

    expect(result.nodes.length, nodes.length + 9);
    final root = result.nodes
        .firstWhere((n) => n['id'] == 'copy1-seed_program_basics_course');
    expect(root['title'], 'نسخة من دورة تمهيدية');
    expect(root['parentId'], 'seed_program_basics');
    expect(root['status'], 'draft');
    expect(result.links.length, links.length + 5);
  });

  test(
      'an archived lesson is not copied, and the links through it are not carried over',
      () {
    final archived = [
      for (final n in nodes)
        n['id'] == 'seed_program_basics_lesson_3'
            ? {...n, 'archived': true}
            : n,
    ];
    final result = AcademyCourse.copyCourse(
        nodes: archived,
        links: links,
        courseId: 'seed_program_basics_course',
        idPrefix: 'copy2',
        now: now);

    expect(result.nodes.length, archived.length + 8);
    expect(
        result.nodes
            .any((n) => n['id'] == 'copy2-seed_program_basics_lesson_3'),
        isFalse);
    expect(result.links.length, links.length + 3);
  });

  test('copying something that is not a course is refused', () {
    expect(
        () => AcademyCourse.copyCourse(
            nodes: nodes,
            links: links,
            courseId: 'seed_program_basics_lesson_1',
            idPrefix: 'copy3',
            now: now),
        throwsFormatException);
  });
}
