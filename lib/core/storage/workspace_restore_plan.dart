import 'dart:convert';
import '../cloud/sync_audit.dart';
import '../learning/duration_migration.dart';
import 'backup_codec.dart';

class WorkspaceRestoreSection {
  const WorkspaceRestoreSection(
      this.key, this.added, this.changed, this.removed, this.same);
  final String key;
  final int added, changed, removed, same;
}

/// Read-only plan computed from the very same raw values used for compare-and-set.
/// Unknown/absent collections are not deleted; an empty supplied list is explicit.
class WorkspaceRestorePlan {
  WorkspaceRestorePlan._(this.sections);
  final List<WorkspaceRestoreSection> sections;
  int get added => sections.fold(0, (a, b) => a + b.added);
  int get changed => sections.fold(0, (a, b) => a + b.changed);
  int get removed => sections.fold(0, (a, b) => a + b.removed);
  factory WorkspaceRestorePlan.inspect(
      Map<String, List<Map<String, dynamic>>> replacement,
      Map<String, String?> before) {
    if (replacement.keys.any((k) => !before.containsKey(k))) {
      throw const FormatException('Missing restore baseline');
    }
    final local = <String, List<Map<String, dynamic>>>{};
    for (final key in replacement.keys) {
      final raw = before[key];
      final value = raw == null ? <dynamic>[] : jsonDecode(raw);
      if (value is! List) throw const FormatException('Invalid baseline');
      final rows =
          value.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (WorkspaceBackupCodec.legacyIdlessSettings.contains(key)) {
        if (rows.length > 1) {
          throw const FormatException('Invalid settings baseline');
        }
        for (final r in rows) {
          r['id'] ??= 'settings';
        }
      }
      local[key] = DurationMigration.normalizeForStorage(key, rows);
    }
    final audit = SyncAudit.inspect(local, replacement);
    return WorkspaceRestorePlan._(List.unmodifiable([
      for (final e in audit.entries)
        WorkspaceRestoreSection(e.key, e.value.remoteOnly,
            e.value.conflictCount, e.value.localOnly, e.value.identical),
    ]));
  }
}
