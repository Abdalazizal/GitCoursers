import 'knowledge_restore_preview.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../security/session_bound_callable.dart';
import 'knowledge_shared_revision.dart';
import '../storage/local_store.dart';
import 'share_pending_operations.dart';
import 'knowledge_private_share_draft.dart';
import 'knowledge_private_draft_page.dart';
import 'knowledge_share_edit_receipt.dart';
import 'knowledge_receipt_history.dart';
import 'knowledge_share_presence.dart';
import 'knowledge_share_page.dart';
import 'knowledge_share_resolution_plan.dart';
import 'knowledge_share_resolution_request.dart';

/// A screen-bound account guard, in addition to the per-call session fence.
class KnowledgeCollaborationClient {
  KnowledgeCollaborationClient(this.api, this.uid, {this.store});
  final LocalStore? store;
  SharePendingOperations get pending {
    final local = store;
    if (local == null) throw StateError('pending_storage_unavailable');
    return SharePendingOperations(local, uid);
  }

  final FirebaseFunctions api;
  final String uid;
  bool get sameAccount => FirebaseAuth.instance.currentUser?.uid == uid;
  Future<KnowledgeSharedRevision> _request(
      String name, Map<String, dynamic> data) async {
    if (!sameAccount) throw StateError('academy_session_changed');
    final result = await api.sessionCallable(name).call(data);
    if (!sameAccount) throw StateError('academy_session_changed');
    return KnowledgeSharedRevision.parse(result.data);
  }

  Future<Map<String, dynamic>> preview(String id, KnowledgeSharedRevision base,
      String title, String markdown) async {
    if (!sameAccount) throw StateError('academy_session_changed');
    final result = await api
        .sessionCallable('knowledgePreviewShareEdit')
        .call(base.editPayload(id, title, markdown));
    if (!sameAccount) throw StateError('academy_session_changed');
    final data = Map<String, dynamic>.from(result.data as Map);
    if (!const ['ready', 'conflict'].contains(data['status']) ||
        data['currentRevision'] is! int ||
        data['status'] == 'ready' &&
            (data['approval'] is! String ||
                !RegExp(r'^[a-f0-9]{64}$')
                    .hasMatch(data['approval'] as String))) {
      throw const FormatException('Invalid preview');
    }
    return data;
  }

  Future<KnowledgeSharedRevision> commitPreview(
          String id,
          KnowledgeSharedRevision base,
          String title,
          String markdown,
          String approval,
          {required bool Function() guard}) =>
      _approved(
          'knowledgeCommitSharePreview',
          id,
          {...base.editPayload(id, title, markdown), 'approval': approval},
          guard);
  Future<KnowledgeShareResolutionPlan> planResolution(
      KnowledgeShareResolutionRequest request,
      Map<String, String> choices) async {
    if (!sameAccount) throw StateError('academy_session_changed');
    final result = await api
        .sessionCallable('knowledgePlanShareResolution')
        .call(request.payload(choices));
    if (!sameAccount) throw StateError('academy_session_changed');
    return KnowledgeShareResolutionPlan.parse(result.data,
        base: request.base.revision,
        current: request.current.revision,
        choices: choices);
  }

  Future<KnowledgeSharedRevision> commitResolution(
      KnowledgeShareResolutionRequest request,
      Map<String, String> choices,
      KnowledgeShareResolutionPlan plan,
      {required bool Function() guard}) {
    if (!plan.ready ||
        plan.baseRevision != request.base.revision ||
        plan.currentRevision != request.current.revision) {
      throw StateError('invalid_resolution_plan');
    }
    return _approved('knowledgeCommitShareResolution', request.id,
        {...request.payload(choices), 'approval': plan.approval}, guard);
  }

  Future<KnowledgeSharePage> page(String direction, String? cursor) async {
    if (!sameAccount) throw StateError('academy_session_changed');
    final result = await api
        .sessionCallable('knowledgePageShares')
        .call({'direction': direction, 'cursor': cursor, 'limit': 25});
    if (!sameAccount) throw StateError('academy_session_changed');
    return KnowledgeSharePage.parse(result.data);
  }

  Future<KnowledgeSharedRevision> poll(
      String id, KnowledgeSharedRevision base) async {
    if (!sameAccount) throw StateError('academy_session_changed');
    final result = await api
        .sessionCallable('knowledgePollShare')
        .call({'id': id, 'knownRevision': base.revision});
    if (!sameAccount) throw StateError('academy_session_changed');
    final value = Map<String, dynamic>.from(result.data as Map);
    if (value['changed'] == true) return KnowledgeSharedRevision.parse(value);
    if (value['changed'] != false || value['revision'] != base.revision) {
      throw const FormatException('Invalid poll response');
    }
    return KnowledgeSharedRevision.parse(
        {...value, 'title': base.title, 'markdown': base.markdown});
  }

  Future<KnowledgePrivateDraftState> _draft(
      String name, Map<String, dynamic> data,
      {bool reading = false}) async {
    if (!sameAccount) throw StateError('academy_session_changed');
    final result = await api.sessionCallable(name).call(data);
    if (!sameAccount) throw StateError('academy_session_changed');
    return KnowledgePrivateDraftState.parse(result.data, reading: reading);
  }

  Future<KnowledgePrivateDraftPage> pagePrivateDrafts(String? cursor) async {
    if (!sameAccount) throw StateError('academy_session_changed');
    final result = await api
        .sessionCallable('knowledgePagePrivateShareDrafts')
        .call({'cursor': cursor, 'limit': 25});
    if (!sameAccount) throw StateError('academy_session_changed');
    return KnowledgePrivateDraftPage.parse(result.data);
  }

  Future<KnowledgePrivateDraftState> readPrivateDraft(String id) =>
      _draft('knowledgeReadPrivateShareDraft', {'id': id}, reading: true);
  Future<KnowledgePrivateDraftState> savePrivateDraft(
          String id, int version, int base, String title, String markdown) =>
      _draft('knowledgeSavePrivateShareDraft', {
        'id': id,
        'expectedVersion': version,
        'baseRevision': base,
        'title': title,
        'markdown': markdown
      });
  Future<KnowledgePrivateDraftState> deletePrivateDraft(
          String id, int version) =>
      _draft('knowledgeDeletePrivateShareDraft',
          {'id': id, 'expectedVersion': version});
  Future<dynamic> _metadata(String name, Map<String, dynamic> payload) async {
    if (!sameAccount) throw StateError('academy_session_changed');
    final result = await api.sessionCallable(name).call(payload);
    if (!sameAccount) throw StateError('academy_session_changed');
    return result.data;
  }

  Future<KnowledgeShareEditReceipt> lookupEditReceipt(
          String id, String operation) async =>
      KnowledgeShareEditReceipt.parse(await _metadata(
          'knowledgeLookupShareEditReceipt',
          {'id': id, 'operationId': operation}));
  Future<KnowledgeReceiptHistory> receiptHistory(String id,
          {int? before}) async =>
      KnowledgeReceiptHistory.parse(
          await _metadata('knowledgePageShareEditReceipts',
              {'id': id, 'before': before, 'limit': 10}),
          before: before);
  Future<KnowledgeSharePresence> pulseDevicePresence(
          String id, String sessionId, String mode) async =>
      KnowledgeSharePresence.parse(await _metadata('knowledgePulseShareDevice',
          {'id': id, 'sessionId': sessionId, 'mode': mode}));
  Future<KnowledgeSharePresence> pulsePresence(String id, bool editing) async =>
      KnowledgeSharePresence.parse(await _metadata(
          'knowledgePulseSharePresence',
          {'id': id, 'mode': editing ? 'editing' : 'viewing'}));
  Future<KnowledgeShareEditReceipt> readEditReceipt(String id) async {
    if (!sameAccount) throw StateError('academy_session_changed');
    final r = await api
        .sessionCallable('knowledgeReadShareEditReceipt')
        .call({'id': id});
    if (!sameAccount) throw StateError('academy_session_changed');
    return KnowledgeShareEditReceipt.parse(r.data);
  }

  Future<KnowledgeSharedRevision> _approved(String name, String id,
      Map<String, dynamic> data, bool Function() guard) async {
    if (!sameAccount || !guard()) throw StateError('academy_session_changed');
    final receipt = await readEditReceipt(id);
    if (!sameAccount || !guard()) throw StateError('academy_session_changed');
    return _commitReceipt(name, id, data, receipt.sequence,
        KnowledgeShareEditReceipt.newOperationId(), guard);
  }

  Future<KnowledgeSharedRevision> _commitReceipt(
      String name,
      String id,
      Map<String, dynamic> data,
      int sequence,
      String operationId,
      bool Function() guard) async {
    bool valid() => sameAccount && guard();
    await pending.begin(id, operationId, valid);
    if (!valid()) throw StateError('academy_session_changed');
    final r = await api.sessionCallable(name).call(
        {...data, 'expectedSequence': sequence, 'operationId': operationId});
    if (!valid()) throw StateError('academy_session_changed');
    final result = KnowledgeSharedRevision.parse(r.data),
        raw = Map<String, dynamic>.from(r.data as Map);
    final receipt = KnowledgeShareEditReceipt.parse(
        {...raw, 'currentRevision': result.revision});
    if (receipt.operationId != operationId ||
        receipt.sequence != sequence + 1 ||
        receipt.resultRevision != result.revision) {
      throw const FormatException('Unexpected receipt');
    }
    await pending.clear(id, operationId, valid);
    return result;
  }

  Future<KnowledgeSharedRevision> saveWithReceipt(String id,
          KnowledgeSharedRevision base, String title, String markdown,
          {required int sequence,
          required String operationId,
          required bool Function() guard}) =>
      _commitReceipt('knowledgeEditShareWithReceipt', id,
          base.editPayload(id, title, markdown), sequence, operationId, guard);
  Future<KnowledgeRestorePreview> previewRestore(
          String id, int current, int source) async =>
      KnowledgeRestorePreview.parse(
          await _metadata('knowledgePreviewShareRestore',
              {'id': id, 'expectedRevision': current, 'revision': source}),
          expected: current,
          source: source);
  Future<KnowledgeSharedRevision> commitRestore(
          String id, KnowledgeRestorePreview plan,
          {required bool Function() guard}) =>
      _approved('knowledgeCommitShareRestore', id, plan.payload(id), guard);
  Future<KnowledgeSharedRevision> read(String id) =>
      _request('knowledgeReadShare', {'id': id});
  Future<KnowledgeSharedRevision> save(String id, KnowledgeSharedRevision base,
          String title, String markdown) =>
      _request('knowledgeEditShare', base.editPayload(id, title, markdown));
}
