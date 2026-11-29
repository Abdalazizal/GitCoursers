import 'dart:convert';

/// Explicit per-field selection for simple user-authored workspace records.
/// Structural, revisioned and linked records are deliberately not eligible.
class WorkspaceFieldMerge {
  static const sections = <String>{
    'stage3_notes',
    'stage3_tasks',
    'stage3_cards',
    'stage3_questions',
    'stage3_goals',
    'stage3_experiments',
    'stage3_research',
    'stage3_skills',
    'stage3_cases',
    'stage3_ideas'
  };
  static const fields = <String>{
    'field0',
    'field1',
    'field2',
    'field3',
    'title',
    'done'
  };
  static String key(String section, String id) => jsonEncode([section, id]);
  static bool _equals(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.keys.every((k) => b.containsKey(k) && _equals(a[k], b[k]));
    }
    if (a is List && b is List) {
      return a.length == b.length &&
          List.generate(a.length, (i) => i).every((i) => _equals(a[i], b[i]));
    }
    return a == b;
  }

  static List<String> differences(
      String section, Map<String, dynamic> local, Map<String, dynamic> remote) {
    if (!sections.contains(section) ||
        local['id'] is! String ||
        local['id'] != remote['id']) {
      return [];
    }
    final result = <String>[];
    for (final field in fields) {
      // Select only existing simple values; never delete a field implicitly.
      if (local.containsKey(field) &&
          remote.containsKey(field) &&
          !_equals(local[field], remote[field]) &&
          ((field == 'done' && local[field] is bool && remote[field] is bool) ||
              (field != 'done' &&
                  local[field] is String &&
                  remote[field] is String))) {
        result.add(field);
      }
    }
    return result;
  }

  static Map<String, dynamic> apply(String section, Map<String, dynamic> local,
      Map<String, dynamic> remote, Set<String> cloudFields) {
    final allowed = differences(section, local, remote);
    if (cloudFields.any((f) => !allowed.contains(f))) {
      throw const FormatException('Invalid workspace field selection');
    }
    return {...local, for (final field in cloudFields) field: remote[field]};
  }
}

class WorkspaceConflictChoices {
  const WorkspaceConflictChoices(this.records, this.fields);
  final Map<String, String> records;
  final Map<String, Set<String>> fields;
}
