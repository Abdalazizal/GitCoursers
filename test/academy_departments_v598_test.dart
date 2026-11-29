import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_department_transfer.dart';
import 'package:smart_horizons_academy/core/academy/academy_departments.dart';

void main() {
  final now = DateTime.utc(2026, 11, 19);
  Map<String, dynamic> field(String id) => {
        ...AcademyCurriculum.create(
            id: id, type: 'field', title: 'المجال $id', now: now),
        'status': 'published',
      };
  Map<String, dynamic> department(
          {String id = 'dept_cs',
          String parent = 'field_cs',
          String title = 'قسم الحاسوب',
          String code = 'CS01',
          String status = 'draft'}) =>
      {
        ...AcademyCurriculum.create(
            id: id,
            type: 'department',
            title: title,
            parentId: parent,
            now: now),
        'status': status,
        'departmentCode': code,
        'academicOwner': 'اللجنة العلمية',
        'mission': 'بناء مهارات الحوسبة',
        'learningObjectives': ['تحليل المشكلات', 'تطوير حلول عملية'],
        'studentCapacity': 120,
        'reviewCycleMonths': 12,
        'language': 'ar',
        'departmentColor': '#234E70',
        'departmentKeywords': ['تخصصات', 'تعليم'],
      };
  Map<String, dynamic> spec(
          {String id = 'spec_1',
          String parent = 'field_cs',
          String? departmentId,
          String status = 'draft'}) =>
      {
        ...AcademyCurriculum.create(
            id: id,
            type: 'discipline',
            title: 'تخصص $id',
            parentId: parent,
            now: now),
        'status': status,
        if (departmentId != null) 'departmentId': departmentId,
      };
  test(
      'old nine-level tab indices and legacy field-specialization link stay intact',
      () {
    expect(AcademyCurriculum.types.length, 9);
    expect(AcademyCurriculum.types[1], 'discipline');
    expect(AcademyCurriculum.types[2], 'track');
    expect(AcademyCurriculum.nodeTypes, contains('department'));
    expect(
        AcademyCurriculum.validateNodes([field('field_cs'), spec()]), isEmpty);
  });
  test(
      'department in a field is a valid local curriculum node and survives import',
      () {
    final nodes = [
      field('field_cs'),
      department(status: 'published'),
      spec(departmentId: 'dept_cs', status: 'published')
    ];
    expect(AcademyCurriculum.validateNodes(nodes), isEmpty);
    final exported = AcademyCurriculum.exportBundle(nodes, []);
    final restored = AcademyCurriculum.readBundle(exported);
    expect(restored.nodes.length, 3);
    expect(restored.nodes[1]['learningObjectives'],
        ['تحليل المشكلات', 'تطوير حلول عملية']);
  });
  test(
      'published department requires academic owner, mission, code and objectives',
      () {
    final nodes = [field('field_cs'), department(status: 'published')];
    expect(AcademyCurriculum.validateNodes(nodes), isEmpty);
    nodes.last['mission'] = '';
    expect(AcademyCurriculum.validateNodes(nodes).join(' '),
        contains('رسالة القسم مطلوبة'));
    nodes.last['mission'] = 'تعليم';
    nodes.last['academicOwner'] = '';
    expect(AcademyCurriculum.validateNodes(nodes).join(' '),
        contains('المسؤول الأكاديمي مطلوب'));
    nodes.last['status'] = 'draft';
    expect(AcademyCurriculum.validateNodes(nodes), isEmpty);
  });
  test(
      'department identity collisions under same field reject, not across fields',
      () {
    final list = [
      field('field_cs'),
      field('field_math'),
      department(),
      department(id: 'dept_2', title: '  قسم الحاسوب  ', code: 'OTHER')
    ];
    expect(AcademyCurriculum.validateNodes(list).join(' '),
        contains('اسم قسم مكرر'));
    list.last['title'] = 'قسم آخر';
    list.last['departmentCode'] = 'cs01';
    expect(AcademyCurriculum.validateNodes(list).join(' '),
        contains('رمز قسم مكرر'));
    list.last['parentId'] = 'field_math';
    expect(AcademyCurriculum.validateNodes(list), isEmpty);
  });
  test(
      'specialization department must be from same field and published for publish',
      () {
    final rows = [
      field('field_cs'),
      field('field_math'),
      department(),
      spec(departmentId: 'dept_cs')
    ];
    expect(AcademyCurriculum.validateNodes(rows), isEmpty);
    rows.last['parentId'] = 'field_math';
    expect(AcademyCurriculum.validateNodes(rows).join(' '),
        contains('ربط القسم بالتخصص غير صالح'));
    rows.last['parentId'] = 'field_cs';
    rows.last['status'] = 'published';
    expect(AcademyCurriculum.validateNodes(rows).join(' '),
        contains('قسم غير منشور'));
    rows[2]['status'] = 'published';
    expect(AcademyCurriculum.validateNodes(rows), isEmpty);
    rows[2]['archived'] = true;
    expect(AcademyCurriculum.validateNodes(rows), isNotEmpty);
  });
  test(
      'invalid department capacity, language, color, objectives and review interval fail',
      () {
    for (final change in <String, dynamic>{
      'studentCapacity': -1,
      'language': 'unknown',
      'departmentColor': 'red',
      'learningObjectives': [''],
      'reviewCycleMonths': 0,
    }.entries) {
      final d = department()..[change.key] = change.value;
      expect(AcademyDepartments.fieldIssues(d), isNotEmpty, reason: change.key);
    }
  });
  test('local portfolio counts linked specializations and tracks only', () {
    final nodes = [
      field('field_cs'),
      department(),
      spec(departmentId: 'dept_cs'),
      spec(id: 'legacy'),
      AcademyCurriculum.create(
          id: 'track_1',
          type: 'track',
          title: 'مسار الحوسبة',
          parentId: 'spec_1',
          now: now)
    ];
    expect(AcademyCurriculum.validateNodes(nodes), isEmpty);
    final overview = AcademyDepartments.summary(nodes);
    expect(overview['total'], 1);
    expect(overview['unassignedSpecializations'], 1);
    final row = (overview['departments'] as List).single;
    expect(row['specializations'], 1);
    expect(row['tracks'], 1);
    expect(overview['verifiedExternally'], false);
  });
  test('department quality report flags empty departments as a coverage gap',
      () {
    final summary =
        AcademyDepartments.summary([field('field_cs'), department()]);
    expect(summary['requiringAttention'], 1);
    final warnings =
        (summary['departments'] as List).single['warnings'] as List;
    expect(warnings.join(' '), contains('لا يضم تخصصًا'));
  });
  test('CSV report neutralizes spreadsheet injection in department title', () {
    final nodes = [field('field_cs'), department(title: '=HYPERLINK("bad")')];
    expect(AcademyDepartments.csvExport(nodes), contains("'=HYPERLINK"));
  });
  test(
      'import preview detects department objective changes and specialization reassignment',
      () {
    final original = [
      field('field_cs'),
      department(),
      spec(departmentId: 'dept_cs')
    ];
    final incoming = [
      for (final n in original) {...n}
    ];
    incoming[1]['learningObjectives'] = ['هدف جديد'];
    incoming[2]['departmentId'] = null;
    final preview = AcademyCurriculum.previewMerge(
        AcademyImport(nodes: original, links: const []),
        AcademyImport(nodes: incoming, links: const []));
    expect(preview.conflictingNodes, containsAll(['dept_cs', 'spec_1']));
    expect(preview.identicalNodes, 1);
  });
  test('department transfer round-trips a rich profile as a draft only', () {
    final existing = [field('field_cs')];
    final profile = department(status: 'published');
    final source = AcademyDepartmentTransfer.exportJson([profile]);
    final restored =
        AcademyDepartmentTransfer.prepare(source, existing, [], now: now);
    expect(restored.single['status'], 'draft');
    expect(restored.single['departmentCode'], 'CS01');
    expect(restored.single['learningObjectives'],
        ['تحليل المشكلات', 'تطوير حلول عملية']);
    expect(
        AcademyCurriculum.validateNodes([...existing, ...restored]), isEmpty);
    expect(jsonDecode(source)['scope'], 'local_drafts_only');
  });
  test(
      'untrusted transfer rejects publication state, duplicate ids and cross-field refs',
      () {
    final base = [field('field_cs')];
    final value =
        jsonDecode(AcademyDepartmentTransfer.exportJson([department()]))
            as Map<String, dynamic>;
    final records = value['departments'] as List;
    records.single['status'] = 'published';
    expect(() => AcademyDepartmentTransfer.prepare(jsonEncode(value), base, []),
        throwsFormatException);
    records.single.remove('status');
    expect(
        () => AcademyDepartmentTransfer.prepare(
            jsonEncode(value), [...base, department()], []),
        throwsFormatException);
    records.single['id'] = 'dept_other';
    records.single['fieldId'] = 'unknown_field';
    expect(() => AcademyDepartmentTransfer.prepare(jsonEncode(value), base, []),
        throwsFormatException);
  });
  test(
      'department transfer refuses forged scope, oversized payload and unknown fields',
      () {
    final base = [field('field_cs')];
    final value =
        jsonDecode(AcademyDepartmentTransfer.exportJson([department()]))
            as Map<String, dynamic>;
    value['scope'] = 'official_verified';
    expect(() => AcademyDepartmentTransfer.prepare(jsonEncode(value), base, []),
        throwsFormatException);
    value['scope'] = 'local_drafts_only';
    (value['departments'] as List).single['officialScore'] = 100;
    expect(() => AcademyDepartmentTransfer.prepare(jsonEncode(value), base, []),
        throwsFormatException);
    expect(
        () => AcademyDepartmentTransfer.prepare(
            List.filled(1024 * 1024 + 1, 'x').join(), base, []),
        throwsFormatException);
  });
  test('department transfer refuses duplicate codes within the same field', () {
    final base = [field('field_cs'), department()];
    final another = department(id: 'dept_two', title: 'قسم آخر');
    expect(
        () => AcademyDepartmentTransfer.prepare(
            AcademyDepartmentTransfer.exportJson([another]), base, []),
        throwsFormatException);
  });
  test('draft department code can be empty, but published department cannot',
      () {
    final d = department(code: '');
    expect(AcademyDepartments.fieldIssues(d), isEmpty);
    expect(AcademyDepartments.publishIssues(d), contains('رمز القسم مطلوب'));
  });
}
