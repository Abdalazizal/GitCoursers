import '../../serialization/bounded_json.dart';
import 'dart:convert';
import '../../storage/local_store.dart';
import '../share_pending_operations.dart';
import 'cipher.dart';
import 'snapshot.dart';

class LocalShareDraftVault {
  const LocalShareDraftVault(this.store, this.uid);
  final LocalStore store;
  final String uid;
  static const key = 'knowledge_local_share_drafts_v1',
      maxEntries = 20,
      maxBytes = 12 * 1024 * 1024;
  static Map<String, String> decode(String? raw) {
    if (raw == null) return {};
    if (utf8.encode(raw).length > maxBytes) {
      throw const FormatException('خزنة المسودات أكبر من الحد.');
    }
    final v =
        BoundedJson.decode(raw, maxBytes: maxBytes, maxDepth: 3, maxNodes: 100);
    if (v is! Map || v.length > maxEntries) {
      throw const FormatException('خزنة المسودات غير صالحة.');
    }
    final rows = <String, String>{};
    for (final e in v.entries) {
      if (e.key is! String ||
          !SharePendingOperations.validId(e.key as String) ||
          e.value is! String ||
          (e.value as String).length > LocalShareDraftCipher.maxEnvelope) {
        throw const FormatException('سجل مسودة غير صالح.');
      }
      rows[e.key as String] = e.value as String;
    }
    return rows;
  }

  void _check(bool Function() guard) {
    if (uid.isEmpty || store.activeAccount != uid || !guard()) {
      throw StateError('academy_session_changed');
    }
  }

  Map<String, int> list(bool Function() guard) {
    _check(guard);
    return Map.unmodifiable(decode(store.read(key))
        .map((id, raw) => MapEntry(id, utf8.encode(raw).length)));
  }

  String? read(String share, bool Function() guard) {
    _check(guard);
    if (!SharePendingOperations.validId(share)) {
      throw const FormatException('معرف مشاركة غير صالح.');
    }
    return decode(store.read(key))[share];
  }

  Future<void> replace(String share, String? expected, String? next,
      bool Function() guard) async {
    _check(guard);
    if (!SharePendingOperations.validId(share)) {
      throw const FormatException('معرف مشاركة غير صالح.');
    }
    final raw = store.read(key), rows = decode(raw);
    if (rows[share] != expected) throw StateError('local_draft_changed');
    if (next == null) {
      rows.remove(share);
    } else {
      LocalShareDraftCipher.envelope(next);
      rows[share] = next;
    }
    final encoded = jsonEncode(rows);
    if (rows.length > maxEntries || utf8.encode(encoded).length > maxBytes) {
      throw const FormatException('خزنة المسودات ممتلئة.');
    }
    await store.writeAccountValue(key, encoded,
        uid: uid, expectedRaw: raw, stillValid: guard);
  }
}

class LocalShareDraftSession {
  LocalShareDraftSession(
      this.vault, this.share, this.cipher, this.expected, this.snapshot);
  final LocalShareDraftVault vault;
  final String share;
  final LocalShareDraftCipher cipher;
  String? expected;
  LocalShareDraftSnapshot? snapshot;
  Future<void> save(
      LocalShareDraftSnapshot value, bool Function() guard) async {
    if (!guard()) throw StateError('academy_session_changed');
    final next = await cipher.seal(value);
    if (!guard()) throw StateError('academy_session_changed');
    await vault.replace(share, expected, next, guard);
    expected = next;
    snapshot = value;
  }
}
