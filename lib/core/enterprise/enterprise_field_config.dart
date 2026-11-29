/// Non-destructive field customization. Stored separately from catalog schema:
/// labels, visibility and order are presentation preferences, not a migration.
/// Schema keys are fixed so old records and references remain compatible.
class EnterpriseFieldConfig {
  static String key(String moduleId) =>
      'enterprise_field_settings_v1_$moduleId';

  static List<Map<String, dynamic>> effective(
      List<Map<String, dynamic>> original,
      List<Map<String, dynamic>> settings) {
    final byKey = <String, Map<String, dynamic>>{};
    for (final entry in settings) {
      if (entry['id'] is String && !byKey.containsKey(entry['id'])) {
        byKey[entry['id'] as String] = entry;
      }
    }
    final result = <Map<String, dynamic>>[];
    for (var i = 0; i < original.length; i++) {
      final source = original[i];
      final key = source['key']?.toString() ?? '';
      if (key.isEmpty) continue;
      final extra = byKey[key] ?? const <String, dynamic>{};
      final label = extra['label'];
      result.add({
        ...source,
        'label': label is String && label.trim().isNotEmpty
            ? label.trim()
            : source['label'] ?? key,
        'visible': extra['visible'] != false,
        'required': extra['required'] == true,
        'order': extra['order'] is int ? extra['order'] : i,
        'cornerRadius':
            const [8, 12, 16, 20, 24, 32].contains(extra['cornerRadius'])
                ? extra['cornerRadius']
                : 12,
        'fillColor': extra['fillColor'] is String &&
                RegExp(r'^[0-9a-fA-F]{6}$')
                    .hasMatch(extra['fillColor'] as String)
            ? extra['fillColor']
            : '',
      });
    }
    result.sort((a, b) => (a['order'] as int).compareTo(b['order'] as int));
    return result;
  }

  static List<String> validateSettings(
      List<Map<String, dynamic>> original, List<Map<String, dynamic>> entries) {
    final keys = original.map((f) => f['key']?.toString()).toSet();
    final encountered = <String>{};
    final issues = <String>[];
    for (final item in entries) {
      final key = item['id'];
      if (key is! String || !keys.contains(key) || !encountered.add(key)) {
        issues.add('حقل غير معروف أو مكرر');
      }
      if (item['label'] is! String ||
          (item['label'] as String).trim().isEmpty ||
          (item['label'] as String).length > 90 ||
          item['visible'] is! bool ||
          item['required'] is! bool ||
          item['order'] is! int ||
          (item['order'] as int) < 0 ||
          (item['order'] as int) > original.length ||
          !const [8, 12, 16, 20, 24, 32].contains(item['cornerRadius']) ||
          item['fillColor'] is! String ||
          ((item['fillColor'] as String).isNotEmpty &&
              !RegExp(r'^[0-9a-fA-F]{6}$')
                  .hasMatch(item['fillColor'] as String))) {
        issues.add('إعدادات حقل غير صالحة');
      }
      if (item['required'] == true && item['visible'] == false) {
        issues.add('لا يمكن إخفاء حقل مطلوب');
      }
    }
    return issues;
  }

  static List<Map<String, dynamic>> encode(
          List<Map<String, dynamic>> effective) =>
      [
        for (var i = 0; i < effective.length; i++)
          {
            'id': effective[i]['key'],
            'title': effective[i]['key'],
            'label': effective[i]['label']?.toString() ?? effective[i]['key'],
            'visible': effective[i]['visible'] != false,
            'required': effective[i]['required'] == true,
            'order': i,
            'cornerRadius': effective[i]['cornerRadius'] ?? 12,
            'fillColor': effective[i]['fillColor']?.toString() ?? '',
          }
      ];
}
