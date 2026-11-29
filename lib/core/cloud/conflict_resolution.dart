import 'workspace_field_merge.dart';

/// Resolve cloud/local conflicts per record without dropping unrelated rows.
class ConflictResolution {
  static Map<String, List<Map<String, dynamic>>> applyChoices(
      Map<String, List<Map<String, dynamic>>> local,
      Map<String, List<Map<String, dynamic>>> remote,
      WorkspaceConflictChoices choices) {
    final output = <String, List<Map<String, dynamic>>>{};
    for (final section in {...local.keys, ...remote.keys}) {
      final rows = <String, Map<String, dynamic>>{
        for (final row in remote[section] ?? <Map<String, dynamic>>[])
          row['id'] as String: Map<String, dynamic>.from(row)
      };
      for (final row in local[section] ?? <Map<String, dynamic>>[]) {
        final id = row['id'] as String,
            key = WorkspaceFieldMerge.key(section, id),
            other = rows[id];
        final choice = choices.records[key] ?? 'local';
        if (other != null && choice == 'fields') {
          rows[id] = WorkspaceFieldMerge.apply(
              section, row, other, choices.fields[key] ?? <String>{});
        } else if (other == null || choice != 'cloud') {
          rows[id] = Map<String, dynamic>.from(row);
        }
      }
      output[section] = rows.values.toList();
    }
    return output;
  }

  static Map<String, List<Map<String, dynamic>>> apply(
    Map<String, List<Map<String, dynamic>>> local,
    Map<String, List<Map<String, dynamic>>> remote,
    Map<String, String> decisions,
  ) {
    final output = <String, List<Map<String, dynamic>>>{};
    for (final section in {...local.keys, ...remote.keys}) {
      final rows = <String, Map<String, dynamic>>{};
      for (final row in remote[section] ?? <Map<String, dynamic>>[]) {
        rows[row['id'] as String] = Map<String, dynamic>.from(row);
      }
      for (final row in local[section] ?? <Map<String, dynamic>>[]) {
        final id = row['id'] as String;
        if (!rows.containsKey(id) || decisions['$section::$id'] != 'cloud') {
          rows[id] = Map<String, dynamic>.from(row);
        }
      }
      output[section] = rows.values.toList();
    }
    return output;
  }
}
