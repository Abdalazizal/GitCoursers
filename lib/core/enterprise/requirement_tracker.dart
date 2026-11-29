/// Local evidence tracking. A user-entered check is not an independent
/// verification result, a certification, or a substitute for CI artifacts.
class RequirementTracker {
  static const key = 'enterprise_requirement_evidence_v369';
  static const states = <String, String>{
    'not_started': 'غير منفذ أو غير مثبت',
    'in_progress': 'قيد التطوير',
    'ready_for_review': 'بانتظار التحقق',
    'user_verified': 'مؤشر تحقق يدوي (غير معتمد)',
  };

  static List<String> validate(
      Map<String, dynamic> entry, Set<String> allowedIds) {
    final errors = <String>[];
    final id = entry['id'];
    if (id is! String || !allowedIds.contains(id)) {
      errors.add('معرف المتطلب غير صالح');
    }
    if (!states.containsKey(entry['status'])) {
      errors.add('حالة المتطلب غير معروفة');
    }
    if (entry['status'] == 'user_verified') {
      for (final field in const [
        'check',
        'result',
        'environment',
        'reviewer'
      ]) {
        if (entry[field] is! String ||
            (entry[field] as String).trim().isEmpty) {
          errors.add('لا يمكن توثيق مراجعة دون $field');
        }
      }
    }
    return errors;
  }

  static Map<String, int> counts(
      List<Map<String, dynamic>> evidence, Iterable<String> allIds) {
    final lookup = {
      for (final row in evidence)
        if (row['id'] is String)
          row['id'] as String: row['status']?.toString() ?? 'not_started',
    };
    final items = allIds.toSet();
    return {
      'total': items.length,
      for (final s in states.keys)
        s: items.where((id) => (lookup[id] ?? 'not_started') == s).length,
    };
  }
}
