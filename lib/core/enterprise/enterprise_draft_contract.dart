/// Validation for local enterprise draft registers. These checks are not
/// server authorization, external API validation or scientific review.
class EnterpriseDraftContract {
  static const states = <String>{
    'draft',
    'in_review',
    'accepted_local',
    'rejected_local'
  };

  static String? fieldIssue(String type, String value) {
    if (value.trim().isEmpty) return null;
    if (type == 'number') {
      final parsed = num.tryParse(value.trim());
      if (parsed == null || !parsed.isFinite) return 'أدخل رقماً صالحاً';
    }
    if (type == 'url') {
      final uri = Uri.tryParse(value.trim());
      if (uri == null ||
          !const {'http', 'https'}.contains(uri.scheme) ||
          uri.host.isEmpty) {
        return 'أدخل رابط http/https صالحاً';
      }
    }
    if (type == 'email' &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim())) {
      return 'أدخل بريداً إلكترونياً صالحاً';
    }
    if (type == 'date') {
      final input = value.trim();
      final parsed = DateTime.tryParse(input);
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(input) ||
          parsed == null ||
          '${parsed.year.toString().padLeft(4, '0')}-'
                  '${parsed.month.toString().padLeft(2, '0')}-'
                  '${parsed.day.toString().padLeft(2, '0')}' !=
              input) {
        return 'استخدم تاريخاً صحيحاً بصيغة YYYY-MM-DD';
      }
    }
    if (type == 'boolean' &&
        !const {'true', 'false', 'نعم', 'لا'}.contains(value.trim())) {
      return 'اختر قيمة صحيحة: نعم أو لا';
    }
    return null;
  }

  static List<String> validate({
    required String title,
    required String status,
    required Map<String, String> values,
    required List<Map<String, dynamic>> fields,
    required List<Map<String, dynamic>> existing,
    String? editingId,
  }) {
    final errors = <String>[];
    if (title.trim().isEmpty) errors.add('عنوان السجل مطلوب');
    if (!states.contains(status)) errors.add('حالة السجل غير معروفة');
    if (!values.values.any((value) => value.trim().isNotEmpty)) {
      errors.add('أدخل قيمة واحدة على الأقل من حقول هذا النظام');
    }
    for (final field in fields) {
      final name = field['key'].toString();
      if (field['required'] == true && (values[name] ?? '').trim().isEmpty) {
        errors.add('الحقل ${field['label'] ?? name} مطلوب');
      }
      final issue =
          fieldIssue(field['type']?.toString() ?? 'text', values[name] ?? '');
      if (issue != null) errors.add('$name: $issue');
    }
    // The first business key is normally the module's natural identifier.
    // Detect unintentional duplicates in the same local register.
    if (fields.isNotEmpty) {
      final businessKey = fields.first['key'].toString();
      if (businessKey.endsWith('_id')) {
        final candidate = values[businessKey]?.trim();
        if (candidate != null &&
            candidate.isNotEmpty &&
            existing.any((e) =>
                e['id'] != editingId &&
                e['values'] is Map &&
                (e['values'] as Map)[businessKey]?.toString().trim() ==
                    candidate &&
                e['archivedAt'] == null)) {
          errors.add('المعرّف $businessKey مستخدم بالفعل في هذه الوحدة');
        }
      }
    }
    return errors;
  }
}
