import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'academy_curriculum.dart';

/// Server-bound migration map. All items remain unapproved until their OWN
/// course/unit/week/competency/prerequisite governance has approved them.
class CurriculumImportCloudBridge {
  static const supported = {
    'field',
    'department',
    'discipline',
    'track',
    'program',
    'course',
    'lesson',
    'unit',
    'week',
    'skill'
  };
  static ({
    List<Map<String, dynamic>> records,
    List<String> excluded,
    List<String> issues
  }) prepare(AcademyImport bundle,
      {List<Map<String, dynamic>> context = const []}) {
    final byId = {
      for (final r in context) r['id'].toString(): r,
      for (final r in bundle.nodes) r['id'].toString(): r
    };
    final records = <Map<String, dynamic>>[],
        excluded = <String>[],
        issues = <String>[];
    final weekOrders = <String, int>{};
    String? courseOf(Map<String, dynamic> row) {
      Map<String, dynamic>? current = row;
      final seen = <String>{};
      while (current != null && seen.add(current['id'].toString())) {
        if (current['type'] == 'course') return current['id'].toString();
        final parent = current['parentId'];
        current = parent == null ? null : byId[parent.toString()];
      }
      return null;
    }

    for (final row in bundle.nodes) {
      final id = row['id'].toString(), type = row['type'].toString();
      if (!supported.contains(type)) {
        excluded.add('$type: $id');
        continue;
      }
      final course = courseOf(row);
      if (const {'unit', 'week', 'skill'}.contains(type)) {
        if (course == null) {
          issues.add('المستوى الأب/الدورة غير معروف: $type $id');
          continue;
        }
        if (type == 'unit') {
          records.add({
            'type': 'unit',
            'recordId': id,
            'courseId': course,
            'title': row['title'],
            'outcome': (row['outcome'] ?? '').toString(),
            'durationSeconds':
                row['durationSeconds'] is int ? row['durationSeconds'] : 0
          });
        } else if (type == 'week') {
          final unitId = row['parentId']?.toString(), unit = byId[unitId];
          if (unit?['type'] != 'unit') {
            issues.add('الأسبوع $id لا يرتبط بوحدة صحيحة');
            continue;
          }
          weekOrders[course] = (weekOrders[course] ?? 0) + 1;
          records.add({
            'type': 'week',
            'recordId': id,
            'courseId': course,
            'week': {
              'weekId': id,
              'unitId': unitId,
              'order': weekOrders[course],
              'title': row['title'],
              'outcome': (row['outcome'] ?? '').toString(),
              'mode': 'draft',
              'startOn': '',
              'endOn': '',
              'targetSeconds':
                  row['durationSeconds'] is int ? row['durationSeconds'] : 0,
              'points': 0,
              'lessonIds': <String>[],
              'requiresPreviousWeek': false,
              'previousWeekId': ''
            }
          });
        } else {
          final lessonId = row['parentId']?.toString(), lesson = byId[lessonId];
          if (lesson?['type'] != 'lesson') {
            issues.add('المهارة $id ليس لها درس مرجعي صالح');
            continue;
          }
          // Imported skills are only skeletal DRAFTS; evidence/quiz/rubric must
          // be reviewed in Competency Studio before submission/publication.
          records.add({
            'type': 'skill',
            'recordId': id,
            'courseId': course,
            'profile': {
              'kind': 'skill',
              'domain': 'مهارات مناهج مستوردة',
              'title': row['title'],
              'description': (row['description'] ?? '').toString(),
              'outcomes': [
                (row['outcome']?.toString().trim().isNotEmpty == true)
                    ? row['outcome'].toString()
                    : row['title'].toString()
              ],
              'rubric': [
                {
                  'id': 'criterion_1',
                  'title': 'دليل تحقق التعلم',
                  'description': 'يحدد المراجع أدلة الإتقان قبل النشر',
                  'weight': 100
                }
              ],
              'levels': [
                {'title': 'مستوفى', 'threshold': 100}
              ],
              'lessonIds': [lessonId],
              'quizIds': <String>[],
              'prerequisiteIds': <String>[],
              'minimumEvidence': 1,
              'passingScore': 70,
            }
          });
        }
        continue;
      }
      final record = <String, dynamic>{
        'recordId': id,
        'type': type,
        'title': row['title'],
        'description': row['description'] ?? ''
      };
      if (type != 'field') {
        final parent = type == 'lesson' ? course : row['parentId']?.toString();
        if (parent == null || parent.isEmpty) {
          issues.add('تعذر إيجاد أب مؤسسي للعنصر $id');
          continue;
        }
        record['parentId'] = parent;
      }
      if (type == 'lesson') {
        final p = byId[row['parentId']?.toString()];
        Map<String, dynamic>? unit;
        if (p?['type'] == 'unit') unit = p;
        if (p?['type'] == 'week') unit = byId[p?['parentId']?.toString()];
        if (unit != null) {
          excluded.add(
              'ارتباط درس $id بالوحدة ${unit['id']} ينتظر اعتماد مخطط الدورة؛ لا يُمنح تلقائيًا');
        }
        record['unitId'] = '';
        record['sequence'] = row['sequence'] is int ? row['sequence'] : 0;
        record['durationSeconds'] =
            row['durationSeconds'] is int ? row['durationSeconds'] : 0;
        final body = (row['body'] ?? '').toString().trim();
        final blocks = <Map<String, dynamic>>[];
        for (var i = 0; i < body.length; i += 3000) {
          blocks.add({
            'kind': 'text',
            'title': 'محتوى الدرس ${blocks.length + 1}',
            'body': body.substring(
                i, i + 3000 > body.length ? body.length : i + 3000)
          });
        }
        if (blocks.length > 20) {
          issues.add('محتوى الدرس $id يتجاوز حدود المحرر الخادمي');
          continue;
        }
        record['contentBlocks'] = blocks;
        record['prerequisites'] = const <String>[];
      }
      if (type == 'track') {
        record['entryRequirements'] =
            row['entryRequirements'] is String ? row['entryRequirements'] : '';
      }
      if (type == 'course') record['outline'] = const <Map<String, dynamic>>[];
      records.add(record);
    }
    for (final link in bundle.links) {
      final before = byId[link['beforeId']?.toString()],
          after = byId[link['afterId']?.toString()];
      if (before == null || after == null) {
        issues.add('متطلب بمراجع غير موجودة: ${link['id']}');
        continue;
      }
      if (after['type'] != 'lesson') {
        excluded.add(
            'متطلب ${link['id']}: الهدف مهارة ويحتاج ربطًا داخل محرك الكفاءات');
        continue;
      }
      final course = courseOf(after);
      if (course == null || courseOf(before) != course) {
        issues.add('رابط متطلبات خارج نطاق الدورة: ${link['id']}');
        continue;
      }
      final fingerprint = sha256
          .convert(utf8.encode(
              '$course|${link['id']}|${link['beforeId']}|${link['afterId']}'))
          .bytes;
      final key =
          'pr_${base64Url.encode(fingerprint).replaceAll('=', '').substring(0, 22)}';
      records.add({
        'type': 'prerequisite',
        'recordId': key,
        'courseId': course,
        'profile': {
          'title': 'متطلب سابق: ${before['title']}',
          'description':
              'مستورد من علاقة محلية؛ يلزم التحقق والموافقة المستقلة',
          'targetType': 'lesson',
          'targetId': after['id'],
          'cohortId': '',
          'strategy': 'all',
          'requiredCount': 1,
          'effect': 'block',
          'startOn': '',
          'endOn': '',
          'conditions': [
            {
              'type': before['type'] == 'skill' ? 'competency' : 'lesson',
              'id': before['id'],
              'minScore': 100
            }
          ],
          'replacesPolicyId': ''
        }
      });
    }
    return (records: records, excluded: excluded, issues: issues);
  }
}
