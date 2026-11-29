import 'dart:convert';
import 'sync_run_monitor.dart';

/// Strict, bounded metadata-only local format. No document body, user ID,
/// credentials, error message or arbitrary labels are persisted.
class SyncRunEventCodec {
  static const maxEvents = 100;
  static const statuses = {
    'started',
    'success',
    'no_data',
    'draft_pending',
    'local_changed',
    'interrupted',
    'paused'
  };
  static Map<String, dynamic> encodeEvent(SyncRunEvent e) => {
        'atMs': e.at.millisecondsSinceEpoch,
        'status': e.status,
        'revision': e.revision,
        'added': e.added,
        'cloudWriteAttempted': e.cloudWriteAttempted
      };
  static SyncRunEvent decodeEvent(Object? raw) {
    if (raw is! Map ||
        raw.length != 5 ||
        !statuses.contains(raw['status']) ||
        raw['atMs'] is! int ||
        raw['atMs'] < 0 ||
        raw['atMs'] > 8640000000000000 ||
        raw['cloudWriteAttempted'] is! bool ||
        !raw.containsKey('revision') ||
        !raw.containsKey('added')) {
      throw const FormatException('Invalid sync event');
    }
    int? number(Object? v) {
      if (v == null) return null;
      if (v is! int || v < 0 || v > 9007199254740990) {
        throw const FormatException('Invalid sync event number');
      }
      return v;
    }

    return SyncRunEvent(
        at: DateTime.fromMillisecondsSinceEpoch(raw['atMs'] as int,
            isUtc: true),
        status: raw['status'] as String,
        revision: number(raw['revision']),
        added: number(raw['added']),
        cloudWriteAttempted: raw['cloudWriteAttempted'] as bool);
  }

  static List<SyncRunEvent> decode(String? raw) {
    if (raw == null) return [];
    if (raw.length > 64000) {
      throw const FormatException('Sync history too large');
    }
    final rows = jsonDecode(raw);
    if (rows is! List || rows.length > maxEvents) {
      throw const FormatException('Invalid sync history');
    }
    return rows.map(decodeEvent).toList();
  }

  static String encode(List<SyncRunEvent> rows) {
    if (rows.length > maxEvents) {
      throw const FormatException('Sync history too large');
    }
    final data = rows.map(encodeEvent).toList();
    for (final row in data) {
      decodeEvent(row);
    }
    return jsonEncode(data);
  }
}
