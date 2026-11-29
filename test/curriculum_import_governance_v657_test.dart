import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_import_governance.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_import_cloud_bridge.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);
  Map<String, dynamic> field(String id, String title) =>
      AcademyCurriculum.create(id: id, type: 'field', title: title, now: now);
  test('incoming published states cannot become trusted', () {
    final source = field('field_1', 'العلوم')..['status'] = 'published';
    final q = CurriculumImportGovernance.quarantine(
        AcademyImport(nodes: [source], links: []),
        now: now);
    expect(q.nodes.single['status'], 'draft');
    expect(q.nodes.single['archived'], false);
  });
  test('add-only never overwrites existing ID', () {
    final current = AcademyImport(nodes: [field('field_1', 'قديم')], links: []);
    final incoming = AcademyImport(
        nodes: [field('field_1', 'جديد'), field('field_2', 'آخر')], links: []);
    final plan =
        CurriculumImportGovernance.plan(current: current, incoming: incoming);
    expect(plan.ready, true);
    expect(plan.newNodes, 1);
    expect(plan.result.nodes.first['title'], 'قديم');
  });
  test('duplicate names under same parent are blocked before merge', () {
    final preview = CurriculumImportGovernance.plan(
        current: AcademyImport(nodes: [field('field_1', 'العلوم')], links: []),
        incoming:
            AcademyImport(nodes: [field('field_2', 'العلوم')], links: []));
    expect(preview.ready, false);
    expect(preview.blockers.join(' '), contains('عنوان متكرر'));
  });
  test('strict mode blocks conflicting IDs', () {
    final plan = CurriculumImportGovernance.plan(
        current: AcademyImport(nodes: [field('field_1', 'قديم')], links: []),
        incoming: AcademyImport(nodes: [field('field_1', 'جديد')], links: []),
        policy: CurriculumImportPolicy.failOnConflict);
    expect(plan.ready, false);
  });
  test('draft-only update preserves original identity', () {
    final before = field('field_1', 'قديم');
    final result = CurriculumImportGovernance.plan(
        current: AcademyImport(nodes: [before], links: []),
        incoming: AcademyImport(nodes: [field('field_1', 'جديد')], links: []),
        policy: CurriculumImportPolicy.updateDrafts);
    expect(result.ready, true);
    expect(result.updatedDrafts, 1);
    expect(result.result.nodes.single['createdAt'], before['createdAt']);
  });
  test('published node cannot be overwritten in draft-only policy', () {
    final before = field('field_1', 'قديم')..['status'] = 'published';
    final result = CurriculumImportGovernance.plan(
        current: AcademyImport(nodes: [before], links: []),
        incoming: AcademyImport(nodes: [field('field_1', 'جديد')], links: []),
        policy: CurriculumImportPolicy.updateDrafts);
    expect(result.ready, false);
  });
  test('cloud lesson cannot claim unapproved local unit in server catalog', () {
    final course = AcademyCurriculum.create(
        id: 'course_1',
        type: 'course',
        title: 'دورة',
        parentId: 'program_1',
        now: now);
    final unit = AcademyCurriculum.create(
        id: 'unit_1',
        type: 'unit',
        title: 'الوحدة',
        parentId: 'course_1',
        now: now);
    final lesson = AcademyCurriculum.create(
        id: 'lesson_1',
        type: 'lesson',
        title: 'درس',
        parentId: 'unit_1',
        now: now);
    final r = CurriculumImportCloudBridge.prepare(
        AcademyImport(nodes: [lesson], links: []),
        context: [course, unit]);
    expect(r.records.single['unitId'], '');
    expect(r.excluded.join(' '), contains('ارتباط درس'));
  });
  test('cloud bridge routes units through governed proposal records', () {
    final bundle = AcademyImport(nodes: [
      field('field_1', 'العلوم'),
      AcademyCurriculum.create(
          id: 'unit_1',
          type: 'unit',
          title: 'وحدة',
          parentId: 'course_1',
          now: now)
    ], links: []);
    final bridge = CurriculumImportCloudBridge.prepare(bundle);
    expect(bridge.records.length, 1);
    expect(
        bridge.issues, contains('المستوى الأب/الدورة غير معروف: unit unit_1'));
  });
}
