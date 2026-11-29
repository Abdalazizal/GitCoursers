import '../export/safe_csv.dart';
import 'dart:convert';

/// Educational departments in the offline curriculum. An institutional
/// approval is a separate server-only workflow, never inferred from this file.
class AcademyDepartments {
  static const type = 'department';
  static const languages = ['ar', 'en', 'bilingual'];
  static const maxObjectives = 12;

  static List<String> fieldIssues(Map<String, dynamic> row) {
    if (row['type'] != type) return [];
    final id = row['id'];
    final code = row['departmentCode'];
    final owner = row['academicOwner'];
    final mission = row['mission'];
    final objectives = row['learningObjectives'];
    final capacity = row['studentCapacity'];
    final interval = row['reviewCycleMonths'];
    final language = row['language'];
    final color = row['departmentColor'];
    final keywords = row['departmentKeywords'];
    final issues = <String>[];
    if (code != null &&
        (code is! String ||
            (code.isNotEmpty &&
                !RegExp(r'^[A-Za-z0-9_-]{2,32}$').hasMatch(code)))) {
      issues.add('رمز القسم التعليمي غير صالح: $id');
    }
    if (owner != null && (owner is! String || owner.length > 180)) {
      issues.add('المسؤول الأكاديمي غير صالح: $id');
    }
    if (mission != null && (mission is! String || mission.length > 2000)) {
      issues.add('رسالة القسم غير صالحة: $id');
    }
    if (objectives != null &&
        (objectives is! List ||
            objectives.length > maxObjectives ||
            objectives.any(
                (o) => o is! String || o.trim().isEmpty || o.length > 300))) {
      issues.add('أهداف القسم غير صالحة: $id');
    }
    if (capacity != null &&
        (capacity is! int || capacity < 0 || capacity > 1000000)) {
      issues.add('الطاقة الاستيعابية غير صالحة: $id');
    }
    if (interval != null &&
        (interval is! int || interval < 1 || interval > 36)) {
      issues.add('دورة المراجعة غير صالحة: $id');
    }
    if (language != null && !languages.contains(language)) {
      issues.add('لغة القسم غير صالحة: $id');
    }
    if (color != null &&
        (color is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color))) {
      issues.add('لون القسم غير صالح: $id');
    }
    if (keywords != null &&
        (keywords is! List ||
            keywords.length > 20 ||
            keywords.any(
                (o) => o is! String || o.trim().isEmpty || o.length > 80))) {
      issues.add('وسوم القسم غير صالحة: $id');
    }
    return issues;
  }

  static List<String> publishIssues(Map<String, dynamic> row) {
    final result = <String>[];
    if (row['departmentCode']?.toString().trim().isEmpty ?? true) {
      result.add('رمز القسم مطلوب');
    }
    if (row['academicOwner']?.toString().trim().isEmpty ?? true) {
      result.add('المسؤول الأكاديمي مطلوب');
    }
    if (row['mission']?.toString().trim().isEmpty ?? true) {
      result.add('رسالة القسم مطلوبة');
    }
    if (row['learningObjectives'] is! List ||
        (row['learningObjectives'] as List).isEmpty) {
      result.add('أهداف التعلم مطلوبة');
    }
    result.addAll(fieldIssues(row));
    return result;
  }

  static List<String> relationshipIssues(List<Map<String, dynamic>> nodes) {
    final byId = {for (final n in nodes) n['id']: n};
    final titles = <String>{};
    final codes = <String>{};
    final issues = <String>[];
    for (final dept in nodes.where((n) => n['type'] == type)) {
      final id = dept['id'];
      if (dept['archived'] != true) {
        final title = '${dept['parentId']}|${_normalized(dept['title'])}';
        if (!titles.add(title)) issues.add('اسم قسم مكرر داخل المجال: $id');
        final code =
            dept['departmentCode']?.toString().trim().toLowerCase() ?? '';
        if (code.isNotEmpty && !codes.add('${dept['parentId']}|$code')) {
          issues.add('رمز قسم مكرر داخل المجال: $id');
        }
      }
      if (dept['status'] == 'published' && dept['archived'] != true) {
        issues.addAll(publishIssues(dept).map((issue) => '$id: $issue'));
      }
    }
    for (final spec in nodes.where((n) => n['type'] == 'discipline')) {
      final deptId = spec['departmentId'];
      if (deptId == null) {
        continue; // Legacy field -> specialization stays valid.
      }
      final dept = byId[deptId];
      if (deptId is! String ||
          dept == null ||
          dept['type'] != type ||
          dept['parentId'] != spec['parentId'] ||
          (spec['archived'] != true && dept['archived'] == true)) {
        issues.add('ربط القسم بالتخصص غير صالح: ${spec['id']}');
      } else if (spec['status'] == 'published' &&
          spec['archived'] != true &&
          dept['status'] != 'published') {
        issues.add('لا ينشر تخصص تحت قسم غير منشور: ${spec['id']}');
      }
    }
    for (final dept
        in nodes.where((n) => n['type'] == type && n['archived'] == true)) {
      if (nodes.any((n) =>
          n['type'] == 'discipline' &&
          n['departmentId'] == dept['id'] &&
          n['archived'] != true)) {
        issues.add('قسم مؤرشف مرتبط بتخصص نشط: ${dept['id']}');
      }
    }
    return issues;
  }

  static String _normalized(Object? value) => (value?.toString() ?? '')
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'\s+'), ' ');

  static List<Map<String, dynamic>> portfolio(
      List<Map<String, dynamic>> nodes) {
    final result = <Map<String, dynamic>>[];
    final specializations =
        nodes.where((n) => n['type'] == 'discipline').toList();
    for (final dept in nodes.where((n) => n['type'] == type)) {
      final id = dept['id'];
      final specs =
          specializations.where((n) => n['departmentId'] == id).toList();
      final specIds = specs.map((n) => n['id']).toSet();
      final tracks = nodes
          .where((n) => n['type'] == 'track' && specIds.contains(n['parentId']))
          .toList();
      final trackIds = tracks.map((n) => n['id']).toSet();
      final programs = nodes
          .where(
              (n) => n['type'] == 'program' && trackIds.contains(n['parentId']))
          .toList();
      final programIds = programs.map((n) => n['id']).toSet();
      final courses = nodes
          .where((n) =>
              n['type'] == 'course' && programIds.contains(n['parentId']))
          .toList();
      final courseIds = courses.map((n) => n['id']).toSet();
      final units = nodes
          .where(
              (n) => n['type'] == 'unit' && courseIds.contains(n['parentId']))
          .toList();
      final unitIds = units.map((n) => n['id']).toSet();
      final weeks = nodes
          .where((n) => n['type'] == 'week' && unitIds.contains(n['parentId']))
          .toList();
      final weekIds = weeks.map((n) => n['id']).toSet();
      final lessons = nodes
          .where((n) =>
              n['type'] == 'lesson' &&
              (weekIds.contains(n['parentId']) ||
                  unitIds.contains(n['parentId'])))
          .toList();
      final lessonIds = lessons.map((n) => n['id']).toSet();
      final skills = nodes
          .where(
              (n) => n['type'] == 'skill' && lessonIds.contains(n['parentId']))
          .toList();
      final plannedLessonSeconds = lessons.fold<int>(
          0,
          (total, lesson) =>
              total +
              (lesson['durationSeconds'] is int
                  ? lesson['durationSeconds'] as int
                  : (lesson['durationMinutes'] is int
                      ? (lesson['durationMinutes'] as int) * 60
                      : 0)));
      final warnings = <String>[
        if (dept['archived'] != true) ...publishIssues(dept),
        if (dept['archived'] != true &&
            !specs.any((n) => n['archived'] != true))
          'القسم لا يضم تخصصًا نشطًا بعد',
        if (dept['archived'] != true &&
            dept['status'] == 'published' &&
            !tracks.any((n) => n['archived'] != true))
          'القسم المنشور لا يضم مسارًا نشطًا',
        if (specs.any((n) => n['archived'] != true && dept['archived'] == true))
          'قسم مؤرشف له تخصصات نشطة',
      ];
      result.add({
        'id': id,
        'title': dept['title'],
        'fieldId': dept['parentId'],
        'code': dept['departmentCode'] ?? '',
        'status': dept['status'],
        'archived': dept['archived'] == true,
        'specializations': specs.length,
        'publishedSpecializations': specs
            .where((n) => n['status'] == 'published' && n['archived'] != true)
            .length,
        'tracks': tracks.length,
        'publishedTracks': tracks
            .where((n) => n['status'] == 'published' && n['archived'] != true)
            .length,
        'programs': programs.length,
        'courses': courses.length,
        'units': units.length,
        'weeks': weeks.length,
        'lessons': lessons.length,
        'skills': skills.length,
        'plannedLessonSeconds': plannedLessonSeconds,
        'warnings': warnings,
      });
    }
    result.sort((a, b) => '${a['title']}'.compareTo('${b['title']}'));
    return result;
  }

  static Map<String, dynamic> summary(List<Map<String, dynamic>> nodes) {
    final departments = portfolio(nodes);
    return {
      'schema': 'academy-departments-local-v1',
      'scope': 'local_profile',
      'verifiedExternally': false,
      'total': departments.length,
      'requiringAttention':
          departments.where((n) => (n['warnings'] as List).isNotEmpty).length,
      'unassignedSpecializations': nodes
          .where((n) =>
              n['type'] == 'discipline' &&
              n['archived'] != true &&
              n['departmentId'] == null)
          .length,
      'departments': departments,
    };
  }

  static String jsonExport(List<Map<String, dynamic>> nodes) =>
      const JsonEncoder.withIndent('  ').convert(summary(nodes));

  static String csvExport(List<Map<String, dynamic>> nodes) {
    String safe(Object? value) => SafeCsv.cell(value);
    const keys = [
      'id',
      'title',
      'fieldId',
      'code',
      'status',
      'specializations',
      'publishedSpecializations',
      'tracks',
      'publishedTracks',
      'programs',
      'courses',
      'units',
      'weeks',
      'lessons',
      'skills',
      'plannedLessonSeconds',
      'archived'
    ];
    return [
      keys.join(','),
      for (final row in portfolio(nodes))
        keys.map((key) => safe(row[key])).join(',')
    ].join('\r\n');
  }
}
