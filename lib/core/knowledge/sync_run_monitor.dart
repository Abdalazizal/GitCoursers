import 'package:flutter/foundation.dart';
import '../storage/local_store.dart';
import 'sync_run_event_codec.dart';

class SyncRunEvent {
  const SyncRunEvent(
      {required this.at,
      required this.status,
      this.revision,
      this.added,
      this.cloudWriteAttempted = false});
  final DateTime at;
  final String status;
  final int? revision, added;
  final bool cloudWriteAttempted;
}

/// Local metadata only; optionally durable with account-scoped CAS storage.
class SyncRunMonitor extends ChangeNotifier {
  SyncRunMonitor({this.store, this.storageKey});
  final LocalStore? store;
  final String? storageKey;
  final _storageErrors = <String>{};
  bool get durable => store != null && storageKey != null;
  bool storageError(String uid) => _storageErrors.contains(uid);
  Future<void> recordDurable(String uid, SyncRunEvent event,
      {required bool Function() stillValid}) async {
    if (!stillValid()) return;
    final local = store, key = storageKey;
    if (local == null || key == null) {
      record(uid, event);
      return;
    }
    if (local.activeAccount != uid) return;
    try {
      final raw = local.read(key), rows = SyncRunEventCodec.decode(raw);
      final next = [event, ...rows].take(SyncRunEventCodec.maxEvents).toList();
      await local.writeAccountValue(key, SyncRunEventCodec.encode(next),
          uid: uid, expectedRaw: raw, stillValid: stillValid);
      // A successful subsequent append does not prove earlier failed events were saved.
    } catch (_) {
      if (stillValid()) {
        _storageErrors.add(uid);
        record(uid, event);
      }
    }
    if (stillValid()) notifyListeners();
  }

  Future<void> clearDurable(String uid,
      {required bool Function() stillValid}) async {
    if (!stillValid()) return;
    final local = store, key = storageKey;
    if (local == null || key == null) {
      clear(uid);
      return;
    }
    if (local.activeAccount != uid) return;
    await local.writeAccountValue(key, '[]',
        uid: uid, expectedRaw: local.read(key), stillValid: stillValid);
    if (stillValid()) {
      _storageErrors.remove(uid);
      clear(uid);
      notifyListeners();
    }
  }

  final _events = <String, List<SyncRunEvent>>{};
  static const maxEvents = 20, maxAccounts = 8;
  List<SyncRunEvent> events(String uid) {
    final local = store, key = storageKey;
    if (local != null && key != null) {
      if (local.activeAccount != uid) return const [];
      try {
        return List.unmodifiable([
          if (storageError(uid)) ...?_events[uid],
          ...SyncRunEventCodec.decode(local.read(key))
        ].take(SyncRunEventCodec.maxEvents));
      } catch (_) {
        return List.unmodifiable(_events[uid] ?? const <SyncRunEvent>[]);
      }
    }
    return List.unmodifiable(_events[uid] ?? const <SyncRunEvent>[]);
  }

  void record(String uid, SyncRunEvent event) {
    if (uid.isEmpty) return;
    final rows = _events.remove(uid) ?? <SyncRunEvent>[];
    rows.insert(0, event);
    if (rows.length > maxEvents) rows.removeLast();
    _events[uid] = rows;
    while (_events.length > maxAccounts) {
      final old = _events.keys.first;
      _events.remove(old);
      _storageErrors.remove(old);
    }
    notifyListeners();
  }

  void clear(String uid) {
    if (_events.remove(uid) != null) notifyListeners();
  }
}
