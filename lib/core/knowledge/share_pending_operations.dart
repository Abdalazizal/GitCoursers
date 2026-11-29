import 'dart:convert';
import '../storage/local_store.dart';

class SharePendingOperations {
  const SharePendingOperations(this.store, this.uid);
  final LocalStore store;
  final String uid;
  static const key = 'knowledge_share_pending_operations_v1', maxEntries = 100;
  static bool validId(String id) =>
      id.isNotEmpty &&
      id.length <= 128 &&
      id.trim() == id &&
      !id.contains(RegExp(r'[/\x00-\x1f\x7f]')) &&
      id != '.' &&
      id != '..' &&
      !RegExp(r'^__.*__$').hasMatch(id);
  static bool validOperation(String value) =>
      RegExp(r'^[a-f0-9]{32}$').hasMatch(value);
  static Map<String, String> decode(String? raw) {
    if (raw == null) return {};
    if (raw.length > 40000) {
      throw const FormatException('Pending operations size');
    }
    final value = jsonDecode(raw);
    if (value is! Map || value.length > maxEntries) {
      throw const FormatException('Pending operations format');
    }
    final result = <String, String>{};
    for (final e in value.entries) {
      if (e.key is! String ||
          e.value is! String ||
          !validId(e.key as String) ||
          !validOperation(e.value as String)) {
        throw const FormatException('Pending operation');
      }
      result[e.key as String] = e.value as String;
    }
    return result;
  }

  void _check() {
    if (store.activeAccount != uid || uid.isEmpty) {
      throw StateError('academy_session_changed');
    }
  }

  Map<String, String> list() {
    _check();
    return Map.unmodifiable(decode(store.read(key)));
  }

  String? read(String share) => list()[share];
  Future<void> begin(
      String share, String operation, bool Function() guard) async {
    _check();
    if (!guard() || !validId(share) || !validOperation(operation)) {
      throw StateError('invalid_pending_operation');
    }
    final raw = store.read(key), rows = decode(raw);
    if (rows.containsKey(share) || rows.length >= maxEntries) {
      throw StateError('pending_operations_review_required');
    }
    rows[share] = operation;
    await store.writeAccountValue(key, jsonEncode(rows),
        uid: uid, expectedRaw: raw, stillValid: guard);
  }

  Future<void> clear(
      String share, String operation, bool Function() guard) async {
    _check();
    if (!guard()) throw StateError('academy_session_changed');
    final raw = store.read(key), rows = decode(raw);
    if (rows[share] != operation) throw StateError('pending_operation_changed');
    rows.remove(share);
    await store.writeAccountValue(key, jsonEncode(rows),
        uid: uid, expectedRaw: raw, stillValid: guard);
  }
}
