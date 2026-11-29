import 'dart:convert';
import 'acceptance_record.dart';

/// Local project-control records. No task or phase is approved by page visits.
class ProjectBoard {
  static const key = 'project_control_v1';
  static const historyKey = 'project_control_history_v1';
  static const kinds = ['مهمة', 'مخاطرة', 'قرار', 'مراجعة أسبوعية', 'ملاحظة'];
  static const priorities = ['حرجة', 'عالية', 'متوسطة', 'منخفضة'];
  static Map<String, dynamic> copy(Map<String, dynamic> value) =>
      Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);
  static List<Map<String, dynamic>> records(Map<String, dynamic> state) =>
      (state['records'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
  static Map<String, dynamic> seed(Map<String, dynamic> scope) => {
        'schemaVersion': 1,
        'sourceHash': scope['sha256'],
        'records': [
          for (final r in scope['requirements'] as List)
            {
              'id': 'task:${r['id']}',
              'kind': 'مهمة',
              'title': 'تنفيذ واعتماد: ${r['title']}',
              'requirementId': r['id'],
              'phase': r['phase'],
              'origin': 'متطلب أصلي',
              'status': 'يحتاج قرارًا',
              'priority': 'متوسطة',
              'dependencies': <String>[],
              'details':
                  'تنفيذ الوحدة وفق مواصفاتها ومعايير قبولها في المرجع. فصّلها إلى مهام فرعية قبل اعتماد الوحدة.',
              'next':
                  'مطابقة الكود الموجود بمعايير القبول وتحديد النواقص؛ لا إعادة إنشاء ما يعمل.',
              'result': 'لم يُنفذ'
            },
          for (final p in scope['phases'] as List)
            {
              'id': 'gate:${p['id']}',
              'kind': 'مهمة',
              'title': 'التحقق من شروط خروج المرحلة ${p['id']}',
              'requirementId': '',
              'phase': p['id'],
              'origin': 'متطلب أصلي',
              'status': 'يحتاج قرارًا',
              'priority': 'عالية',
              'dependencies': <String>[
                if (p['id'] > 1) 'gate:${p['id'] - 1}',
                for (final r in scope['requirements'] as List)
                  if (r['phase'] == p['id']) 'task:${r['id']}',
              ],
              'details': p['description'],
              'next': p['acceptance'],
              'result': 'لم يُنفذ'
            }
        ]
      };
  static bool validDate(String value) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return false;
    final d = DateTime.tryParse(value);
    return d != null && d.toIso8601String().substring(0, 10) == value;
  }

  static List<String> validate(
      Map<String, dynamic> state, Map<String, dynamic> scope) {
    final errors = <String>[];
    if (state['schemaVersion'] != 1 || state['sourceHash'] != scope['sha256']) {
      return ['إصدار أو مرجع مختلف؛ يلزم ترحيل صريح قبل الاستعادة'];
    }
    if (state['records'] is! List) return ['سجلات غير صالحة'];
    final ids = <String>{};
    final known = {for (final r in scope['requirements'] as List) r['id']};
    final byId = <String, Map<String, dynamic>>{};
    for (final raw in state['records'] as List) {
      if (raw is! Map) {
        errors.add('سجل غير صالح');
        continue;
      }
      final r = Map<String, dynamic>.from(raw);
      final id = r['id'];
      if (id is! String || id.trim().isEmpty || !ids.add(id)) {
        errors.add('معرف غير صالح أو مكرر');
        continue;
      }
      byId[id] = r;
      if (!kinds.contains(r['kind']) ||
          !AcceptanceRecord.statuses.contains(r['status']) ||
          !priorities.contains(r['priority']) ||
          r['title'] is! String ||
          (r['title'] as String).trim().isEmpty) {
        errors.add('عنوان أو تصنيف أو حالة غير صالحة');
      }
      if (r['phase'] is! int || r['phase'] < 1 || r['phase'] > 10) {
        errors.add('مرحلة غير صالحة');
      }
      if (!['متطلب أصلي', 'اقتراح هندسي'].contains(r['origin'])) {
        errors.add('مصدر غير صالح');
      }
      final req = r['requirementId'] ?? '';
      if (req != '' && !known.contains(req)) {
        errors.add('متطلب غير معروف: $req');
      }
      for (final field in ['start', 'due']) {
        final value = r[field] ?? '';
        if (value is! String || (value.isNotEmpty && !validDate(value))) {
          errors.add('تاريخ $field غير صالح');
        }
      }
      if ((r['start'] is String) &&
          (r['due'] is String) &&
          validDate(r['start']) &&
          validDate(r['due']) &&
          (r['start'] as String).compareTo(r['due']) > 0) {
        errors.add('الاستحقاق قبل البداية');
      }
      if (r['dependencies'] is! List ||
          (r['dependencies'] as List).any((d) => d is! String)) {
        errors.add('تبعيات غير صالحة');
      }
      if (r['status'] == 'مكتمل') {
        errors.addAll(AcceptanceRecord.validate([r]));
        if (r['verifiedOn'] is! String || !validDate(r['verifiedOn'])) {
          errors.add('تاريخ التحقق مطلوب');
        }
      }
    }
    final visiting = <String>{}, visited = <String>{};
    void visit(String id) {
      if (visiting.contains(id)) {
        errors.add('تبعيات دائرية');
        return;
      }
      if (visited.contains(id)) return;
      visiting.add(id);
      final row = byId[id]!;
      for (final d in (row['dependencies'] is List
          ? row['dependencies'] as List
          : <dynamic>[])) {
        if (d is! String || !byId.containsKey(d)) {
          errors.add('تبعية مفقودة: $d');
          continue;
        }
        if (row['status'] == 'مكتمل' && byId[d]!['status'] != 'مكتمل') {
          errors.add('لا يُعتمد سجل قبل إنجاز تبعياته');
        }
        visit(d);
      }
      visiting.remove(id);
      visited.add(id);
    }

    for (final id in byId.keys) {
      visit(id);
    }
    return errors.toSet().toList();
  }
}
