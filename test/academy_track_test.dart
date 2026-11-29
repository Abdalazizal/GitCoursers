import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_track.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_publication.dart';

Map<String, dynamic> node(String id, String type, String title,
        {String? parentId,
        int minutes = 30,
        bool archived = false,
        String status = 'draft',
        String outcome = ''}) =>
    {
      ...AcademyCurriculum.create(
          id: id,
          type: type,
          title: title,
          parentId: parentId,
          outcome: outcome,
          durationMinutes: minutes,
          now: DateTime.utc(2026, 11, 1)),
      'status': status,
      'archived': archived
    };

void main() {
  final tree = [
    node('T', 'track', 'مسار الشبكات', outcome: 'يصمم الطالب شبكة صغيرة'),
    node('U1', 'unit', 'وحدة', parentId: 'T'),
    node('L1', 'lesson', 'درس أ', parentId: 'U1', minutes: 30),
    node('L2', 'lesson', 'درس ب', parentId: 'U1', minutes: 45),
    node('L3', 'lesson', 'درس مؤرشف',
        parentId: 'U1', minutes: 60, archived: true),
    node('S1', 'skill', 'مهارة',
        parentId: 'L1', outcome: 'يشرح الطالب بروتوكول IP'),
  ];

  test(
      'summary counts active units, lessons and skills and sums lesson minutes only',
      () {
    expect(AcademyTrack.summary('T', tree), {
      'units': 1,
      'lessons': 2,
      'skills': 1,
      'minutes': 75,
      'seconds': 4500
    });
  });

  test(
      'a track needs entry requirements and at least one lesson before publishing',
      () {
    expect(AcademyTrack.publishIssues(tree.first, tree),
        ['حدد متطلبات الدخول للمسار قبل النشر']);
    final withEntry = {
      ...tree.first,
      'entryRequirements': 'معرفة أساسية بالحاسوب'
    };
    expect(AcademyTrack.publishIssues(withEntry, tree), isEmpty);
    final empty = [
      node('T2', 'track', 'مسار فارغ', outcome: 'x'),
    ];
    final emptyWithEntry = {...empty.first, 'entryRequirements': 'شرط'};
    expect(AcademyTrack.publishIssues(emptyWithEntry, empty),
        ['أضف درساً واحداً على الأقل قبل نشر المسار']);
  });

  test('publication of a track reports the missing entry requirements', () {
    final track = {...tree.first, 'status': 'approved'};
    final nodes = [track, ...tree.skip(1)];
    expect(CurriculumPublication.issues(node: track, nodes: nodes, links: []),
        contains('حدد متطلبات الدخول للمسار قبل النشر'));
    final ready = [
      {...track, 'entryRequirements': 'معرفة أساسية'},
      ...tree.skip(1)
    ];
    expect(
        CurriculumPublication.issues(
            node: ready.first, nodes: ready, links: []),
        isNot(contains('حدد متطلبات الدخول للمسار قبل النشر')));
  });

  test('entry requirements longer than 2000 characters fail validation', () {
    final bad = {...tree.first, 'entryRequirements': 'س' * 2001};
    expect(AcademyCurriculum.validateNodes([bad]),
        contains('متطلبات الدخول غير صالحة: T'));
  });
}
