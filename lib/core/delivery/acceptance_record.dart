/// Acceptance is a human decision backed by explicit, inspectable evidence.
/// Text presence does not execute a test or verify an external service.
class AcceptanceRecord {
  static const key = 'enterprise_acceptance_v1';
  static const historyKey = 'enterprise_acceptance_history_v1';
  static const statuses = ['يحتاج قرارًا', 'قيد التنفيذ', 'متوقف', 'مكتمل'];
  static List<String> validate(List<Map<String, dynamic>> rows) {
    final errors = <String>[];
    final ids = <String>{};
    for (final r in rows) {
      if (r['id'] is! String ||
          (r['id'] as String).trim().isEmpty ||
          !ids.add(r['id'] as String)) {
        errors.add('معرّف مكرر أو غير صالح');
      }
      if (!statuses.contains(r['status'])) errors.add('حالة غير صالحة');
      if (r['status'] == 'مكتمل') {
        for (final field in [
          'evidence',
          'command',
          'environment',
          'reviewer',
          'files'
        ]) {
          if (r[field] is! String || (r[field] as String).trim().isEmpty) {
            errors.add('الاعتماد يتطلب $field');
          }
        }
        if (r['result'] != 'ناجح') errors.add('لا يمكن اعتماد اختبار لم ينجح');
      }
      final start = DateTime.tryParse(r['start']?.toString() ?? '');
      final due = DateTime.tryParse(r['due']?.toString() ?? '');
      if (start != null && due != null && start.isAfter(due)) {
        errors.add('الاستحقاق يسبق البداية');
      }
    }
    return errors;
  }
}
