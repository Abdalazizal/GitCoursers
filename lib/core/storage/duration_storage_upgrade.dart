import 'dart:convert';
import 'package:hive/hive.dart';
import '../learning/duration_migration.dart';

/// One-time, recoverable upgrade of known duration-bearing Hive collections.
/// A durable journal is written before any source record is changed. An
/// interrupted upgrade is rolled back on the next launch before retrying.
class DurationStorageUpgrade {
  static const marker = '__duration_upgrade_v463_complete';
  static const journal = '__duration_upgrade_v463_journal';

  static Future<void> run(Box<String> box) async {
    // A completed migration is committed even if journal cleanup was interrupted.
    // Never restore committed data: remove the stale journal only.
    if (box.get(marker) == 'true') {
      if (box.get(journal) != null) await box.delete(journal);
      return;
    }
    // Restore older unfinished migrations only when their completion marker
    // is absent. An older completed migration may leave a stale journal if
    // the process was terminated between committing and journal cleanup.
    for (final version in const ['v457', 'v458', 'v462']) {
      final oldJournal = '__duration_upgrade_${version}_journal';
      final pending = box.get(oldJournal);
      if (pending == null) continue;
      final committed =
          box.get('__duration_upgrade_${version}_complete') == 'true';
      if (!committed) await _restore(box, _decodeJournal(pending));
      await box.delete(oldJournal);
    }
    final pending = box.get(journal);
    if (pending != null) {
      await _restore(box, _decodeJournal(pending));
      await box.delete(journal);
    }

    final changes = <String, String>{};
    final originals = <String, String?>{};
    // Validate and prepare ALL collections before writing anything.
    for (final key in <String>{
      ...DurationMigration.minuteFields.keys,
      'stage3_planner_settings',
      'home_daily_journeys_v1',
      'home_hub_settings_v1',
    }) {
      final raw = box.get(key);
      if (raw == null) continue;
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw FormatException('Invalid duration collection: $key');
      }
      final records = decoded.map((item) {
        if (item is! Map) {
          throw FormatException('Invalid duration record: $key');
        }
        return Map<String, dynamic>.from(item);
      }).toList();
      final normalized = DurationMigration.normalizeForStorage(key, records);
      final updated = jsonEncode(normalized);
      if (updated != raw) {
        originals[key] = raw;
        changes[key] = updated;
      }
    }
    if (changes.isEmpty) {
      await box.put(marker, 'true');
      return;
    }
    await box.put(journal, jsonEncode(originals));
    try {
      for (final entry in changes.entries) {
        await box.put(entry.key, entry.value);
      }
      await box.put(marker, 'true');
      await box.delete(journal);
    } catch (_) {
      try {
        await _restore(box, originals);
        await box.delete(journal);
      } catch (_) {
        // Preserve the journal for recovery on the next startup.
      }
      rethrow;
    }
  }

  static Map<String, String?> _decodeJournal(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('Invalid duration upgrade journal');
    }
    return decoded.map((key, value) {
      if (key is! String || (value != null && value is! String)) {
        throw const FormatException('Invalid duration upgrade journal entry');
      }
      return MapEntry(key, value as String?);
    });
  }

  static Future<void> _restore(
      Box<String> box, Map<String, String?> originals) async {
    for (final entry in originals.entries) {
      if (entry.value == null) {
        await box.delete(entry.key);
      } else {
        await box.put(entry.key, entry.value!);
      }
    }
  }
}
