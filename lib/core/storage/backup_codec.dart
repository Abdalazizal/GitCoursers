import '../academy/academy_curriculum.dart';
import '../library/library_catalog.dart';
import '../projects/project_tracker.dart';
import 'dart:convert';
import 'extended_backup_validation.dart';
import '../learning/duration_migration.dart';

/// Validates portable workspace backups before any local records are replaced.
/// Unknown collection names are ignored so older/newer releases can interoperate.
class WorkspaceBackupCodec {
  static const int schemaVersion = 3;
  static const int maxRecordsPerCollection = 20000;
  // V3.20–V3.56 wrote these two singleton preferences without record IDs.
  // Import them with a deterministic ID so cloud conflict review can work.
  static const legacyIdlessSettings = <String>{
    'stage3_planner_settings',
    'stage3_dashboard_settings',
  };

  static String encode(Map<String, List<Map<String, dynamic>>> collections,
          {DateTime? exportedAt}) =>
      jsonEncode({
        'schemaVersion': schemaVersion,
        'exportedAt': (exportedAt ?? DateTime.now()).toIso8601String(),
        'collections': {
          for (final entry in collections.entries)
            entry.key:
                DurationMigration.normalizeForStorage(entry.key, entry.value)
        },
      });

  static Map<String, List<Map<String, dynamic>>> decode(
      String source, Iterable<String> knownKeys) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> ||
        decoded['schemaVersion'] != schemaVersion ||
        decoded['collections'] is! Map) {
      throw const FormatException('صيغة النسخة الاحتياطية غير مدعومة');
    }
    final raw = decoded['collections'] as Map;
    final result = <String, List<Map<String, dynamic>>>{};
    for (final key in knownKeys) {
      if (!raw.containsKey(key)) {
        continue; // Keep current records for missing keys.
      }
      final items = raw[key];
      if (items is! List || items.length > maxRecordsPerCollection) {
        throw FormatException('بيانات القسم غير صالحة: $key');
      }
      if (legacyIdlessSettings.contains(key) && items.length > 1) {
        throw FormatException('إعدادات متعددة بدلاً من سجل واحد في: $key');
      }
      final records = <Map<String, dynamic>>[];
      final seenIds = <String>{};
      for (final item in items) {
        // Not all collections have a title: lesson progress, spaced-review
        // states and historical assessments store compact ID-only records.
        if (item is! Map ||
            (item.containsKey('title') && item['title'] is! String)) {
          throw FormatException('سجل غير صالح في: $key');
        }
        final record = Map<String, dynamic>.from(item);
        if (legacyIdlessSettings.contains(key) && record['id'] == null) {
          record['id'] = 'settings';
        }
        final id = record['id'];
        if (id is! String || id.trim().isEmpty || !seenIds.add(id)) {
          throw FormatException('سجل مفقود الهوية أو مكرر في: $key');
        }
        if (record.keys.any((field) => field.trim().isEmpty)) {
          throw FormatException('حقل غير صالح في: $key');
        }
        records.add(record);
      }
      final normalized = DurationMigration.normalizeForStorage(key, records);
      ExtendedBackupValidation.validate(key, normalized);
      result[key] = normalized;
    }
    // Project tasks and project definitions are an inseparable restore unit.
    if (result.containsKey(ProjectTracker.projectsKey) ||
        result.containsKey(ProjectTracker.tasksKey)) {
      if (!result.containsKey(ProjectTracker.projectsKey) ||
          !result.containsKey(ProjectTracker.tasksKey)) {
        throw const FormatException(
            'نسخة المشاريع ناقصة؛ يلزم المشاريع والمهام معاً');
      }
      final issues = ProjectTracker.validateAll(
          result[ProjectTracker.projectsKey]!,
          result[ProjectTracker.tasksKey]!);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    }
    // Library annotations must be restored with their parent items.
    // No silent orphaning or partial replacement during a full restore.
    if (result.containsKey(LibraryCatalog.itemsKey) ||
        result.containsKey(LibraryCatalog.annotationsKey)) {
      if (!result.containsKey(LibraryCatalog.itemsKey) ||
          !result.containsKey(LibraryCatalog.annotationsKey)) {
        throw const FormatException(
            'نسخة المكتبة ناقصة؛ يلزم المواد والملاحظات معاً');
      }
      final issues = LibraryCatalog.validateAll(
          result[LibraryCatalog.itemsKey]!,
          result[LibraryCatalog.annotationsKey]!);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    }
    // Cross-collection validation: the reference graph is only meaningful
    // when its academic nodes are included in the same imported payload.
    if (result.containsKey(AcademyCurriculum.nodesKey) ||
        result.containsKey(AcademyCurriculum.linksKey)) {
      if (!result.containsKey(AcademyCurriculum.nodesKey) ||
          !result.containsKey(AcademyCurriculum.linksKey)) {
        throw const FormatException(
            'نسخة المنهج ناقصة؛ يلزم العناصر والروابط معاً');
      }
      final problems = AcademyCurriculum.validateAll(
          result[AcademyCurriculum.nodesKey]!,
          result[AcademyCurriculum.linksKey]!);
      if (problems.isNotEmpty) throw FormatException(problems.first);
    }
    return result;
  }
}
