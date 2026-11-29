import 'sync_run_monitor.dart';
import 'sync_session_lease.dart';
import '../security/academy_firebase.dart';
import 'sync_attempt_fence.dart';
import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../security/session_bound_callable.dart';
import '../storage/local_store.dart';
import 'knowledge_preferences_sync.dart';
import 'knowledge_templates.dart';

/// Opt-in application-wide foreground sync, not an OS background worker.
/// A manual screen holds a lease while open; automatic errors pause the next
/// attempt until the account owner explicitly opts in again.
class KnowledgePreferencesCoordinator {
  KnowledgePreferencesCoordinator._(this.store);
  static final _instances = Expando<KnowledgePreferencesCoordinator>();
  static KnowledgePreferencesCoordinator of(LocalStore store) =>
      _instances[store] ??= KnowledgePreferencesCoordinator._(store);
  static const key = 'knowledge_preferences_autosync_v1';
  final LocalStore store;
  late final monitor = SyncRunMonitor(
      store: store, storageKey: 'knowledge_preferences_sync_history_v1');
  final _attempts = SyncAttemptFence();
  int _manual = 0;
  bool _busy = false, _changing = false;
  final _pausedUids = <String>{};
  bool get busy => _busy;
  bool paused(String uid) => _pausedUids.contains(uid);
  bool enabled(String uid) =>
      store.activeAccount == uid && store.read(key) == 'true' && !paused(uid);
  void enterManual() {
    _attempts.invalidate();
    _manual++;
  }

  void leaveManual() {
    if (_manual > 0) _manual--;
  }

  Future<void> setEnabled(String uid, bool value) async {
    if (_changing ||
        store.activeAccount != uid ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('academy_session_changed');
    }
    final lease = SyncSessionLease(
        uid: uid,
        current: () => FirebaseAuth.instance.currentUser?.uid,
        changes: FirebaseAuth.instance.authStateChanges().map((u) => u?.uid));
    _changing = true;
    _attempts.invalidate();
    final generation = _attempts.capture();
    bool live() =>
        lease.active &&
        _attempts.matches(generation) &&
        store.activeAccount == uid;
    try {
      await store.writeAccountValue(key, value ? 'true' : 'false',
          uid: uid, expectedRaw: store.read(key), stillValid: live);
      if (!live()) throw StateError('academy_session_changed');
      if (value) _pausedUids.remove(uid);
    } finally {
      try {
        await lease.close();
      } finally {
        _changing = false;
      }
    }
  }

  Future<void> tick({required bool Function() foreground}) async {
    if (_busy || _changing || _manual > 0 || !foreground()) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !user.emailVerified || !enabled(user.uid)) return;
    final uid = user.uid, attempt = _attempts.capture();
    final lease = SyncSessionLease(
        uid: uid,
        current: () => FirebaseAuth.instance.currentUser?.uid,
        changes: FirebaseAuth.instance.authStateChanges().map((u) => u?.uid));
    bool live() =>
        lease.active &&
        _attempts.matches(attempt) &&
        foreground() &&
        _manual == 0 &&
        FirebaseAuth.instance.currentUser?.uid == uid &&
        enabled(uid);
    _busy = true;
    var outcome = 'interrupted', writeAttempted = false;
    int? observedRevision, added;
    try {
      await monitor.recordDurable(
          uid, SyncRunEvent(at: DateTime.now(), status: 'started'),
          stillValid: () => lease.active && store.activeAccount == uid);
      if (!live()) return;
      final raw = store.read(KnowledgeTemplates.key),
          view = store.read(KnowledgeTemplates.viewKey);
      final local = store.readRecords(KnowledgeTemplates.key);
      final payload = KnowledgePreferencesSnapshot.encode(local, view);
      await ensureAcademyAppCheck();
      if (!live()) return;
      final api = FirebaseFunctions.instanceFor(region: 'us-central1');
      final remote = KnowledgePreferencesSnapshot.parse(
          (await api.sessionCallable('knowledgeReadPreferences').call()).data);
      if (!live()) return;
      remote.addTo(local); // throws on a conflicting same-ID record
      if (store.read(KnowledgeTemplates.key) != raw ||
          store.read(KnowledgeTemplates.viewKey) != view) {
        outcome = 'local_changed';
        return;
      }
      writeAttempted = true;
      final response = await api
          .sessionCallable('knowledgeMergePreferences')
          .call({
        'payload': payload,
        'expectedRevision': remote.revision,
        'viewChoice': 'remote'
      });
      if (!live()) return;
      final result = KnowledgePreferencesSnapshot.parse(response.data);
      final next = result.addTo(local);
      if (store.read(KnowledgeTemplates.key) != raw ||
          store.read(KnowledgeTemplates.viewKey) != view) {
        outcome = 'local_changed';
        return;
      }
      observedRevision = result.revision;
      added = next.length - local.length;
      if (next.length != local.length) {
        await store.writeKnowledgePreferences(
            uid: uid,
            catalog: jsonEncode(next),
            view: view,
            expectedCatalog: raw,
            expectedView: view,
            stillValid: live);
      }
      if (live()) outcome = 'success';
    } catch (_) {
      if (!live()) return;
      outcome = 'paused';
      _pausedUids.add(uid);
      if (store.activeAccount == uid) {
        try {
          await store.writeAccountValue(key, 'false',
              uid: uid,
              expectedRaw: store.read(key),
              stillValid: () =>
                  lease.active &&
                  _attempts.matches(attempt) &&
                  foreground() &&
                  _manual == 0);
        } catch (_) {/* in-memory pause remains */}
      }
    } finally {
      try {
        await monitor.recordDurable(
            uid,
            SyncRunEvent(
                at: DateTime.now(),
                status: outcome,
                revision: observedRevision,
                added: outcome == 'success' ? added : null,
                cloudWriteAttempted: writeAttempted),
            stillValid: () => lease.active && store.activeAccount == uid);
      } finally {
        try {
          await lease.close();
        } finally {
          _busy = false;
        }
      }
    }
  }
}
