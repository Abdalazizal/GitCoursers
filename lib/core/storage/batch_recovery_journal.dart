import 'dart:convert';
import 'package:hive/hive.dart';

/// Write-ahead rollback for a single serialized LocalStore writer. The journal
/// uses physical keys (already account scoped). No automatic cross-account copy.
/// This is crash recovery, not encryption at rest or multi-process isolation.
class BatchRecoveryJournal {
  static const key = '__shca_local_batch_recovery_v1__';
  static const maxBytes = 64 * 1024 * 1024;
  static String encode(Map<String, String?> previous) {
    if (previous.isEmpty ||
        previous.length > 2000 ||
        previous.keys.any((k) => k.isEmpty || k == key)) {
      throw const FormatException('Invalid recovery journal keys');
    }
    final raw = jsonEncode({'version': 1, 'previous': previous});
    if (utf8.encode(raw).length > maxBytes) {
      throw const FormatException('Recovery journal too large');
    }
    return raw;
  }

  static Map<String, String?> decode(String raw) {
    if (utf8.encode(raw).length > maxBytes) {
      throw const FormatException('Recovery journal too large');
    }
    final value = jsonDecode(raw);
    if (value is! Map ||
        value.length != 2 ||
        value['version'] != 1 ||
        value['previous'] is! Map) {
      throw const FormatException('Invalid recovery journal');
    }
    final result = Map<String, String?>.from(value['previous'] as Map);
    encode(result);
    return result;
  }

  static Future<void> begin(
      Box<String> box, Map<String, String?> previous) async {
    if (box.containsKey(key)) {
      throw StateError('Unresolved local recovery journal');
    }
    await box.put(key, encode(previous));
    await box.flush();
  }

  static Future<void> commit(Box<String> box,
      {void Function()? beforeCommit}) async {
    // Persist all data before removing the rollback marker.
    await box.flush();
    beforeCommit?.call();
    await box.delete(key);
    await box.flush();
  }

  static Future<bool> recover(Box<String> box) async {
    final raw = box.get(key);
    if (raw == null) return false;
    final previous = decode(raw);
    for (final entry in previous.entries) {
      if (entry.value == null) {
        await box.delete(entry.key);
      } else {
        await box.put(entry.key, entry.value!);
      }
    }
    await commit(box);
    return true;
  }
}
