import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';
import 'package:smart_horizons_academy/core/home/home_doctor.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    AcademyCurriculum.create(id: 'field', type: 'field', title: 'تقنية'),
    AcademyCurriculum.create(
        id: 'discipline',
        type: 'discipline',
        title: 'برمجة',
        parentId: 'field'),
    AcademyCurriculum.create(
        id: 'track', type: 'track', title: 'مسار', parentId: 'discipline'),
    AcademyCurriculum.create(
        id: 'program', type: 'program', title: 'برنامج', parentId: 'track'),
    AcademyCurriculum.create(
        id: 'course', type: 'course', title: 'دورة', parentId: 'program'),
  ];
  final journey = <String, dynamic>{
    'id': 'j',
    'title': 'يومي',
    'date': '2026-11-18',
    'createdAt': '2026-11-18T10:00:00Z',
    'minutes': 30,
    'durationSeconds': 1800,
    'steps': <Map<String, dynamic>>[],
  };
  test('academy curriculum links preserve sources and unlink safely', () {
    expect(AcademyCurriculum.validateNodes(nodes), isEmpty);
    final linked =
        HomeJourney.linkCurriculumNode([journey], 'j', 'program', nodes);
    expect(linked.single['curriculumNodeId'], 'program');
    expect(journey.containsKey('curriculumNodeId'), isFalse);
    expect(HomeJourney.validate(linked), isEmpty);
    final unlinked = HomeJourney.linkCurriculumNode(linked, 'j', null, nodes);
    expect(unlinked.single.containsKey('curriculumNodeId'), isFalse);
  });
  test('unsupported curriculum reference is rejected', () {
    expect(() => HomeJourney.linkCurriculumNode([journey], 'j', 'field', nodes),
        throwsFormatException);
    expect(
        () => HomeJourney.linkCurriculumNode([journey], 'j', 'missing', nodes),
        throwsFormatException);
  });
  test('doctor reports orphaned academy link without modifying journey', () {
    final orphan = {...journey, 'curriculumNodeId': 'missing'};
    final results = HomeDoctor.inspect({
      AcademyCurriculum.nodesKey: nodes,
      HomeJourney.key: [orphan],
    });
    expect(
        results.singleWhere(
            (r) => r['key'] == 'journey_curriculum_links')['severity'],
        'warning');
    expect(orphan['curriculumNodeId'], 'missing');
  });
}
