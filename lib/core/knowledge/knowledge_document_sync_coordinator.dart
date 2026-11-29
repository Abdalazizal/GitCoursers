import 'sync_run_monitor.dart';
import 'sync_session_lease.dart';
import 'sync_attempt_fence.dart';
import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../security/academy_firebase.dart';
import '../security/session_bound_callable.dart';
import '../storage/local_store.dart';
import 'knowledge_document_resolution.dart';
import 'knowledge_editor_drafts.dart';
import 'knowledge_studio.dart';

/// Explicitly opted-in foreground synchronization. Only unions disjoint or
/// identical documents; divergent records require a manual keep-both preview.
/// Never runs while the knowledge screen is open or a recoverable draft exists.
class KnowledgeDocumentSyncCoordinator {
  KnowledgeDocumentSyncCoordinator._(this.store);
  static final _instances = Expando<KnowledgeDocumentSyncCoordinator>();
  static KnowledgeDocumentSyncCoordinator of(LocalStore store) =>
      _instances[store] ??= KnowledgeDocumentSyncCoordinator._(store);
  static const key = 'knowledge_documents_autosync_v1';
  final LocalStore store;
  late final monitor = SyncRunMonitor(
      store: store, storageKey: 'knowledge_document_sync_history_v1');
  final _attempts = SyncAttemptFence();
  int _manual = 0;
  bool _busy = false, _changing = false;
  final _paused = <String>{};
  bool get busy => _busy;
  bool enabled(String uid) =>
      store.activeAccount == uid &&
      store.read(key) == 'true' &&
      !_paused.contains(uid);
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
      if (value) _paused.remove(uid);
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
      final raw = store.read(KnowledgeStudio.key),
          draftsRaw = store.read(KnowledgeEditorDrafts.key);
      final drafts = store.readRecords(KnowledgeEditorDrafts.key);
      if (drafts.isNotEmpty) {
        outcome = 'draft_pending';
        return;
      }
      final local = store.readRecords(KnowledgeStudio.key),
          payload = KnowledgeStudio.exportJson(local);
      if (utf8.encode(payload).length > 700000) {
        throw const FormatException('snapshot limit');
      }
      bool unchanged() =>
          store.read(KnowledgeStudio.key) == raw &&
          store.read(KnowledgeEditorDrafts.key) == draftsRaw;
      await ensureAcademyAppCheck();
      if (!live()) return;
      if (!unchanged()) {
        outcome = 'local_changed';
        return;
      }
      final api = FirebaseFunctions.instanceFor(region: 'us-central1');
      final response =
          await api.sessionCallable('knowledgeReadPrivateSnapshot').call();
      if (!live()) return;
      if (!unchanged()) {
        outcome = 'local_changed';
        return;
      }
      final remote = Map<String, dynamic>.from(response.data as Map),
          revision = remote['revision'];
      if (revision is! int || revision < 0) {
        throw const FormatException('snapshot revision');
      }
      final remoteDocs = remote['payload'] is String
          ? KnowledgeStudio.readJson(remote['payload'] as String)
          : <Map<String, dynamic>>[];
      if (revision > 0 && remote['payload'] is! String) {
        throw const FormatException('snapshot payload');
      }
      final input = {'payload': payload, 'expectedRevision': revision};
      final preview = await api
          .sessionCallable('knowledgePreviewPrivateResolution')
          .call(input);
      if (!live()) return;
      if (!unchanged()) {
        outcome = 'local_changed';
        return;
      }
      final plan = KnowledgeDocumentResolution.parse(
          Map<String, dynamic>.from(preview.data as Map),
          expected: revision,
          local: local,
          remote: remoteDocs);
      if (plan.copies.isNotEmpty) {
        throw const FormatException('manual resolution required');
      }
      if (local.isEmpty && remoteDocs.isEmpty) {
        outcome = 'no_data';
        return;
      }
      writeAttempted = true;
      final result = await api
          .sessionCallable('knowledgeCommitPrivateResolution')
          .call({...input, 'token': plan.token});
      if (!live()) return;
      if (!unchanged()) {
        outcome = 'local_changed';
        return;
      }
      if (!plan.matchesCommit(Map<String, dynamic>.from(result.data as Map))) {
        throw const FormatException('snapshot changed');
      }
      // Keep the existing local order when the result adds nothing.
      observedRevision = (result.data as Map)['revision'] as int;
      added = plan.documents.length - local.length;
      if (plan.documents.length != local.length) {
        await store.writeRecordsBatch({
          KnowledgeStudio.key: plan.documents
        }, expectedRaw: {
          KnowledgeStudio.key: raw,
          KnowledgeEditorDrafts.key: draftsRaw
        }, guardAccount: true, expectedAccount: uid, stillValid: live);
      }
      if (live()) outcome = 'success';
    } catch (_) {
      if (!live()) return;
      outcome = 'paused';
      _paused.add(uid);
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
        } catch (_) {/* In-memory pause still prevents retries. */}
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
