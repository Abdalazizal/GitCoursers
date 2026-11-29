import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_department_operations.dart';
import 'package:smart_horizons_academy/core/academy/academy_departments.dart';

void main() {
  final now = DateTime.utc(2026, 11, 19);

  Map<String, dynamic> node(String id, String type,
          {String? parentId, String? departmentId, int seconds = 1800}) =>
      {
        ...AcademyCurriculum.create(
            id: id,
            type: type,
            title: 'العنصر $id',
            parentId: parentId,
            durationSeconds: seconds,
            now: now),
        if (departmentId != null) 'departmentId': departmentId,
      };

  List<Map<String, dynamic>> nodes() => [
        node('field_a', 'field'),
        node('dept_a', 'department', parentId: 'field_a'),
        node('dept_b', 'department', parentId: 'field_a'),
        node('spec_a', 'discipline',
            parentId: 'field_a', departmentId: 'dept_a'),
        node('spec_b', 'discipline',
            parentId: 'field_a', departmentId: 'dept_b'),
      ];

  Map<String, dynamic> staff([String id = 'staff_a', String dept = 'dept_a']) =>
      AcademyDepartmentOperations.create(
          id: id,
          type: 'staff',
          departmentId: dept,
          title: 'مدرس $id',
          now: now)
        ..['weeklyCapacityHours'] = 3;

  Map<String, dynamic> room([String id = 'room_a', String dept = 'dept_a']) =>
      AcademyDepartmentOperations.create(
          id: id,
          type: 'resource',
          departmentId: dept,
          title: 'قاعة $id',
          now: now)
        ..['capacityStudents'] = 20;

  Map<String, dynamic> session(String id,
          {String staffId = 'staff_a',
          String resourceId = 'room_a',
          String specializationId = 'spec_a',
          int day = 1,
          int start = 480,
          int end = 540,
          String dept = 'dept_a',
          int students = 12}) =>
      AcademyDepartmentOperations.create(
          id: id,
          type: 'session',
          departmentId: dept,
          title: 'جلسة $id',
          now: now)
        ..addAll({
          'staffId': staffId,
          'resourceId': resourceId,
          'specializationId': specializationId,
          'weekday': day,
          'startMinute': start,
          'endMinute': end,
          'plannedStudents': students
        });

  test(
      'Five enterprise local planning modules have valid typed records and KPIs',
      () {
    final plan = AcademyDepartmentOperations.create(
        id: 'plan_a',
        type: 'plan',
        title: 'الخطة السنوية',
        departmentId: 'dept_a',
        now: now)
      ..['ownerStaffId'] = 'staff_a';
    final review = AcademyDepartmentOperations.create(
        id: 'review_a',
        type: 'review',
        title: 'تدقيق الجودة',
        departmentId: 'dept_a',
        now: now)
      ..['ownerStaffId'] = 'staff_a';
    final records = [staff(), room(), plan, review, session('session_a')];
    expect(AcademyDepartmentOperations.validate(records, nodes()), isEmpty);
    final overview = AcademyDepartmentOperations.summary(
        records, nodes(), 'dept_a',
        today: now);
    expect(overview['staff'], 1);
    expect(overview['resources'], 1);
    expect(overview['plans'], 1);
    expect(overview['reviews'], 1);
    expect(overview['sessions'], 1);
    expect(overview['weeklyScheduledMinutes'], 60);
    expect(overview['plannedStudentSeats'], 12);
    expect(overview['plannedBudgetByCurrency'], {'YER': 0});
    expect(overview['verifiedInstitutionally'], false);
    expect(overview['scope'], 'local_planning_only');
    expect(
        jsonDecode(AcademyDepartmentOperations.jsonReport(
            records, nodes(), 'dept_a'))['records'],
        hasLength(5));
  });

  test(
      'rejects orphan departments, cross department owners, wrong schema and unknown fields',
      () {
    final person = staff();
    person['departmentId'] = 'unknown';
    expect(AcademyDepartmentOperations.validate([person], nodes()).join(' '),
        contains('قسم تعليمي'));
    person['departmentId'] = 'dept_a';
    person['institutionalVerified'] = true;
    expect(AcademyDepartmentOperations.validate([person], nodes()).join(' '),
        contains('حقل تشغيلي'));
    person.remove('institutionalVerified');
    final plan = AcademyDepartmentOperations.create(
        id: 'plan',
        type: 'plan',
        departmentId: 'dept_a',
        title: 'خطة',
        now: now)
      ..['ownerStaffId'] = 'staff_b';
    expect(
        AcademyDepartmentOperations.validate(
                [person, staff('staff_b', 'dept_b'), plan], nodes())
            .join(' '),
        contains('مسؤول'));
  });

  test(
      'closing review needs corrective action; completing plan needs deliverables',
      () {
    final plan = AcademyDepartmentOperations.create(
        id: 'plan',
        type: 'plan',
        departmentId: 'dept_a',
        title: 'خطة',
        now: now)
      ..['status'] = 'completed';
    expect(AcademyDepartmentOperations.validate([plan], nodes()), isNotEmpty);
    plan['deliverables'] = 'جدول إنجاز محلي';
    final review = AcademyDepartmentOperations.create(
        id: 'review',
        type: 'review',
        departmentId: 'dept_a',
        title: 'مراجعة',
        now: now)
      ..['status'] = 'closed';
    expect(AcademyDepartmentOperations.validate([plan, review], nodes()),
        isNotEmpty);
    review['correctiveAction'] = 'معالجة فجوة المراجعة';
    expect(
        AcademyDepartmentOperations.validate([plan, review], nodes()), isEmpty);
    plan['currency'] = 'EUR';
    expect(
        AcademyDepartmentOperations.validate([plan, review], nodes()), isEmpty);
    plan['currency'] = 'EURO';
    expect(
        AcademyDepartmentOperations.validate([plan, review], nodes()).join(' '),
        contains('الخطة'));
    plan['currency'] = 'EUR';
    plan['endDate'] = '2026-02-30';
    expect(
        AcademyDepartmentOperations.validate([plan, review], nodes()).join(' '),
        contains('الخطة'));
  });

  test('resource quantity, room capacity and unavailable staff are enforced',
      () {
    final person = staff(), r = room();
    r['availableUnits'] = 2;
    expect(
        AcademyDepartmentOperations.validate([person, r], nodes()), isNotEmpty);
    r['availableUnits'] = 1;
    expect(
        AcademyDepartmentOperations.validate(
                [person, r, session('one', students: 21)], nodes())
            .join(' '),
        contains('غير متاح'));
    person['status'] = 'inactive';
    expect(
        AcademyDepartmentOperations.validate(
                [person, r, session('one')], nodes())
            .join(' '),
        contains('غير متاح'));
    final cancelled = session('one')..['status'] = 'cancelled';
    expect(
        AcademyDepartmentOperations.validate([person, r, cancelled], nodes()),
        isEmpty);
    person['status'] = 'active';
    person['role'] = 'advisor';
    expect(
        AcademyDepartmentOperations.validate(
            [person, r, session('one')], nodes()),
        isNotEmpty);
  });

  test('teacher overlapping sessions are blocked even in different rooms', () {
    final records = [
      staff(),
      room(),
      room('room_b'),
      session('morning'),
      session('overlap', resourceId: 'room_b', start: 520, end: 560)
    ];
    expect(AcademyDepartmentOperations.validate(records, nodes()).join(' '),
        contains('تعارض جلسات الكادر'));
    (records.last)['startMinute'] = 540;
    expect(AcademyDepartmentOperations.validate(records, nodes()), isEmpty);
  });

  test('same room cannot be double-booked with different staff', () {
    final records = [
      staff(),
      staff('staff_b'),
      room(),
      session('morning'),
      session('overlap', staffId: 'staff_b', start: 510, end: 570)
    ];
    expect(AcademyDepartmentOperations.validate(records, nodes()).join(' '),
        contains('تعارض قاعات'));
    records.last['weekday'] = 2;
    expect(AcademyDepartmentOperations.validate(records, nodes()), isEmpty);
  });

  test('staff planned weekly hours prevent overload across weekdays', () {
    final records = [
      staff(),
      room(),
      session('one', day: 1, start: 480, end: 600),
      session('two', day: 2, start: 480, end: 600)
    ];
    expect(AcademyDepartmentOperations.validate(records, nodes()).join(' '),
        contains('تجاوز العبء'));
    (records.first)['weeklyCapacityHours'] = 4;
    expect(AcademyDepartmentOperations.validate(records, nodes()), isEmpty);
  });

  test(
      'archive fails with active staffing, succeeds when all operations resolved',
      () {
    final catalog = nodes();
    catalog[1]['archived'] = true;
    final person = staff();
    expect(AcademyDepartmentOperations.validate([person], catalog).join(' '),
        contains('قسم مؤرشف'));
    person['status'] = 'inactive';
    expect(AcademyDepartmentOperations.validate([person], catalog), isEmpty);
  });

  test('local revisions restore one department and preserve another department',
      () {
    final first = staff(), second = staff('staff_b', 'dept_b');
    final before = [first, second];
    final snapshot = AcademyDepartmentOperations.snapshot(
        before, 'قبل التغيير', 'dept_a',
        now: now);
    final current = <Map<String, dynamic>>[
      {...first, 'title': 'تغيير'},
      second
    ];
    final restored = AcademyDepartmentOperations.restoreDepartment(
        snapshot, current, nodes());
    expect(restored.firstWhere((r) => r['id'] == 'staff_a')['title'],
        first['title']);
    expect(restored.firstWhere((r) => r['id'] == 'staff_b'), second);
    expect(snapshot['departmentId'], 'dept_a');
    expect(jsonDecode(snapshot['bundle'] as String), hasLength(1));
    AcademyDepartmentOperations.validateRevisions([snapshot]);
  });

  test('forged cross-department revisions and duplicate IDs are rejected', () {
    final forged = AcademyDepartmentOperations.snapshot(
        [staff()], 'مراجعة', 'dept_a',
        now: now);
    forged['bundle'] = jsonEncode([staff('staff_b', 'dept_b')]);
    expect(() => AcademyDepartmentOperations.restoreBundle(forged, nodes()),
        throwsFormatException);
    final clean = AcademyDepartmentOperations.snapshot(
        [staff()], 'مراجعة', 'dept_a',
        now: now);
    expect(() => AcademyDepartmentOperations.validateRevisions([clean, clean]),
        throwsFormatException);
    expect(AcademyDepartmentOperations.validate([staff(), staff()], nodes()),
        isNotEmpty);
  });

  test('CSV neutralizes formulas; JSON explicitly excludes institutional proof',
      () {
    final person = staff()..['title'] = '=HYPERLINK("bad")';
    final csv = AcademyDepartmentOperations.csvReport([person], 'dept_a');
    expect(csv, contains("'=HYPERLINK"));
    expect(csv, contains('plannedStudents'));
    final summary =
        AcademyDepartmentOperations.summary([person], nodes(), 'dept_a');
    expect(summary.containsKey('officialCompletion'), false);
    expect(summary['verifiedInstitutionally'], false);
  });

  test(
      'full department curriculum footprint counts children and lesson time once',
      () {
    final curriculum = [
      ...nodes(),
      node('track_a', 'track', parentId: 'spec_a'),
      node('program_a', 'program', parentId: 'track_a'),
      node('course_a', 'course', parentId: 'program_a'),
      node('unit_a', 'unit', parentId: 'course_a'),
      node('week_a', 'week', parentId: 'unit_a'),
      node('lesson_a', 'lesson', parentId: 'week_a', seconds: 1200),
      node('lesson_b', 'lesson', parentId: 'unit_a', seconds: 2400),
      node('skill_a', 'skill', parentId: 'lesson_a'),
      node('track_b', 'track', parentId: 'spec_b'),
    ];
    expect(AcademyCurriculum.validateNodes(curriculum), isEmpty);
    final stats = AcademyDepartments.portfolio(curriculum)
        .firstWhere((r) => r['id'] == 'dept_a');
    expect(stats['programs'], 1);
    expect(stats['courses'], 1);
    expect(stats['units'], 1);
    expect(stats['weeks'], 1);
    expect(stats['lessons'], 2);
    expect(stats['skills'], 1);
    expect(stats['plannedLessonSeconds'], 3600);
    expect(AcademyDepartments.csvExport(curriculum),
        contains('plannedLessonSeconds'));
  });
}
