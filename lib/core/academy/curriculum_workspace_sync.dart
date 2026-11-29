import '../security/session_bound_callable.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../security/academy_firebase.dart';
import '../storage/local_store.dart';
import 'academy_curriculum.dart';
import 'curriculum_revisions.dart';
import 'curriculum_workspace_merge.dart';

class CurriculumWorkspaceStatus {
  const CurriculumWorkspaceStatus(
      {required this.message,
      required this.conflicts,
      this.issues = const [],
      this.cloudRevision = 0,
      this.pending});
  final String message;
  final List<String> conflicts, issues;
  final int cloudRevision;
  final CurriculumWorkspacePending? pending;
}

class CurriculumWorkspacePending {
  const CurriculumWorkspacePending(
      {required this.base,
      required this.local,
      required this.cloud,
      required this.remoteRevision});
  final AcademyImport base, local, cloud;
  final int remoteRevision;
}

class CurriculumWorkspaceSync {
  const CurriculumWorkspaceSync(this.store);
  final LocalStore store;
  static const binding = 'academy_curriculum_sync_owner_v659';
  static String autoSettingKey(String uid, String inst) =>
      'academy_curriculum_auto_sync_v659_${inst}_$uid';
  static Future<String> currentAutoSettingKey() async {
    final who = await identity();
    return autoSettingKey(who.uid, who.inst);
  }

  static String _baseKey(String uid, String inst) =>
      'academy_curriculum_sync_base_v659_${inst}_$uid';
  static Future<({String uid, String inst})> identity() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('سجل دخول موظف موثق أولًا');
    }
    final token = await user.getIdTokenResult();
    final inst = token.claims?['institutionId'], role = token.claims?['role'];
    if (inst is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(inst) ||
        !const {'admin', 'teacher'}.contains(role)) {
      throw StateError('تحتاج إلى صلاحية مؤسسية');
    }
    return (uid: user.uid, inst: inst);
  }

  static Future<Map<String, dynamic>> call(
      String action, Map<String, dynamic> input,
      {String? expectedUid, String? expectedInstitution}) async {
    final user = await identity();
    if ((expectedUid != null && expectedUid != user.uid) ||
        (expectedInstitution != null && expectedInstitution != user.inst)) {
      throw StateError('تغيّر الحساب المؤسسي أثناء المزامنة');
    }
    await ensureAcademyAppCheck();
    final answer = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyCurriculumWorkspace')
        .call({'action': action, 'institutionId': user.inst, ...input});
    return Map<String, dynamic>.from(answer.data as Map);
  }

  /// V6.60: verified immutable large payloads in Cloud Storage, metadata and
  /// revision compare-and-set in Firestore. Legacy V6.59 snapshots remain readable.
  static Future<Map<String, dynamic>> callStorage(
      String action, Map<String, dynamic> input,
      {String? expectedUid, String? expectedInstitution}) async {
    final who = await identity();
    if ((expectedUid != null && who.uid != expectedUid) ||
        (expectedInstitution != null && who.inst != expectedInstitution)) {
      throw StateError('تغيّر الحساب المؤسسي');
    }
    await ensureAcademyAppCheck();
    final res = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyCurriculumStorage')
        .call({'action': action, 'institutionId': who.inst, ...input});
    return Map<String, dynamic>.from(res.data as Map);
  }

  static const maxSnapshotBytes = 32 * 1024 * 1024;
  static const maxAssetBytes = 48 * 1024 * 1024;

  static Future<Map<String, dynamic>> _cloudHead(
      ({String uid, String inst}) who) async {
    final head = await callStorage('head', {},
        expectedUid: who.uid, expectedInstitution: who.inst);
    if (head['empty'] == true || head['legacy'] == true) return head;
    final path = head['storagePath'];
    final hash = head['sha256'];
    final size = head['sizeBytes'];
    if (path is! String ||
        !path.startsWith(
            'academy_curriculum_sync/${who.inst}/${who.uid}/snapshots/') ||
        hash is! String ||
        size is! int ||
        size <= 0 ||
        size > maxSnapshotBytes) {
      throw StateError('مرجع سحابي غير صالح');
    }
    final data =
        await FirebaseStorage.instance.ref(path).getData(maxSnapshotBytes);
    if (data == null ||
        data.length != size ||
        sha256.convert(data).toString() != hash) {
      throw StateError(
          'فشل التحقق من سلامة النسخة السحابية؛ لم تُلمس بيانات الجهاز');
    }
    final remote = jsonDecode(utf8.decode(data));
    if (remote is! Map) throw const FormatException('نسخة سحابية غير صالحة');
    return {...head, 'bundle': remote};
  }

  static Future<Map<String, dynamic>> _uploadBundle(
      ({String uid, String inst}) who,
      AcademyImport data,
      int expectedRevision) async {
    final bytes = Uint8List.fromList(
        utf8.encode(AcademyCurriculum.exportBundle(data.nodes, data.links)));
    if (bytes.length > maxSnapshotBytes) {
      throw StateError(
          'تجاوز المنهج حد 32 ميجابايت للنسخة الواحدة. قسّمه قبل المزامنة.');
    }
    final sum = sha256.convert(bytes).toString();
    final reservation = await callStorage(
        'start',
        {
          'kind': 'snapshot',
          'expectedRevision': expectedRevision,
          'mimeType': 'application/json',
          'sizeBytes': bytes.length,
          'sha256': sum,
        },
        expectedUid: who.uid,
        expectedInstitution: who.inst);
    final id = reservation['transferId'];
    final path = reservation['storagePath'];
    if (id is! String ||
        path is! String ||
        !path.startsWith(
            'academy_curriculum_sync/${who.inst}/${who.uid}/snapshots/')) {
      throw StateError('حجز تخزين غير صالح');
    }
    try {
      await FirebaseStorage.instance.ref(path).putData(
          bytes,
          SettableMetadata(
              contentType: 'application/json',
              customMetadata: {'ownerUid': who.uid, 'sha256': sum}));
      return await callStorage('finish', {'transferId': id},
          expectedUid: who.uid, expectedInstitution: who.inst);
    } catch (_) {
      // No data is deleted if server already committed. Orphaned reservations
      // remain immutable and can be reclaimed by a governed cleanup job.
      rethrow;
    }
  }

  Future<Map<String, dynamic>> uploadMedia(
      String fileName, String mimeType, Uint8List bytes) async {
    final who = await identity();
    checkBinding(who.uid, who.inst);
    if (bytes.length < 12 || bytes.length > maxAssetBytes) {
      throw StateError('حجم المرفق غير مدعوم (حتى 48 ميجابايت)');
    }
    final sum = sha256.convert(bytes).toString();
    final reserve = await callStorage(
        'start',
        {
          'kind': 'asset',
          'fileName': fileName,
          'mimeType': mimeType,
          'sha256': sum,
          'sizeBytes': bytes.length
        },
        expectedUid: who.uid,
        expectedInstitution: who.inst);
    final path = reserve['storagePath'];
    final id = reserve['transferId'];
    if (path is! String ||
        id is! String ||
        !path.startsWith(
            'academy_curriculum_sync/${who.inst}/${who.uid}/assets/')) {
      throw StateError('مرجع المرفق غير صالح');
    }
    await FirebaseStorage.instance.ref(path).putData(
        bytes,
        SettableMetadata(
            contentType: mimeType,
            customMetadata: {'ownerUid': who.uid, 'sha256': sum}));
    return callStorage('finish', {'transferId': id},
        expectedUid: who.uid, expectedInstitution: who.inst);
  }

  Future<List<Map<String, dynamic>>> mediaLibrary() async {
    final who = await identity();
    checkBinding(who.uid, who.inst);
    final r = await callStorage('assets', {},
        expectedUid: who.uid, expectedInstitution: who.inst);
    return (r['items'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<Uint8List> downloadMedia(Map<String, dynamic> media) async {
    final who = await identity();
    checkBinding(who.uid, who.inst);
    final path = media['storagePath'];
    final hash = media['sha256'];
    final size = media['sizeBytes'];
    if (path is! String ||
        !path.startsWith(
            'academy_curriculum_sync/${who.inst}/${who.uid}/assets/') ||
        hash is! String ||
        size is! int ||
        size < 12 ||
        size > maxAssetBytes) {
      throw StateError('مرجع مرفق غير صالح');
    }
    final bytes =
        await FirebaseStorage.instance.ref(path).getData(maxAssetBytes);
    if (bytes == null ||
        bytes.length != size ||
        sha256.convert(bytes).toString() != hash) {
      throw StateError('فشل التحقق من سلامة المرفق');
    }
    return bytes;
  }

  Future<void> linkMediaToNode(
      String nodeId, Map<String, dynamic> media) async {
    final who = await identity();
    checkBinding(who.uid, who.inst);
    final old = current();
    final nodesRaw = store.read(AcademyCurriculum.nodesKey);
    final revisionsRaw = store.read(CurriculumRevisions.key);
    if (media['assetId'] is! String || media['sha256'] is! String) {
      throw StateError('المرفق غير معتمد');
    }
    // Never accept a fabricated media reference: verify it against the
    // server-side finalized private asset manifest.
    final valid = (await mediaLibrary()).any((a) =>
        a['assetId'] == media['assetId'] && a['sha256'] == media['sha256']);
    if (!valid) throw StateError('المرفق غير موجود في مكتبة الموظف');
    if (!old.nodes.any((x) => x['id'] == nodeId)) {
      throw StateError('المعرف الأكاديمي غير موجود');
    }
    final updated = old.nodes.map((node) {
      if (node['id'] != nodeId) return node;
      final oldLinks = ((node['syncAssets'] as List?) ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (oldLinks.any((e) => e['assetId'] == media['assetId'])) return node;
      if (oldLinks.length >= 12) {
        throw StateError('لا يمكن ربط أكثر من 12 مرفقًا بالعنصر');
      }
      return <String, dynamic>{
        ...node,
        'syncAssets': [
          ...oldLinks,
          {
            'assetId': media['assetId'],
            'sha256': media['sha256'],
            'mimeType': media['mimeType'],
            'fileName': media['fileName']
          }
        ],
        'updatedAt': DateTime.now().toUtc().toIso8601String()
      };
    }).toList();
    await store.writeRecordsBatch({
      AcademyCurriculum.nodesKey: updated,
      CurriculumRevisions.key: [
        ...store.readRecords(CurriculumRevisions.key),
        CurriculumRevisions.snapshot(
            old.nodes, old.links, 'ربط مرفق محفوظ بالسحابة')
      ],
    }, expectedRaw: {
      AcademyCurriculum.nodesKey: nodesRaw,
      CurriculumRevisions.key: revisionsRaw
    });
  }

  AcademyImport current() {
    final n = store.readRecords(AcademyCurriculum.nodesKey);
    final l = store.readRecords(AcademyCurriculum.linksKey);
    final issues = AcademyCurriculum.validateAll(n, l);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return AcademyImport(nodes: n, links: l);
  }

  static AcademyImport decodeBundle(Object? raw) {
    if (raw is! Map) throw const FormatException('رد سحابي غير صالح');
    return AcademyCurriculum.readBundle(jsonEncode(raw),
        maxChars: maxSnapshotBytes);
  }

  void checkBinding(String uid, String inst) {
    final previous = store.read(binding);
    if (previous != null && previous != '$inst:$uid') {
      throw StateError(
          'بيانات الجهاز مرتبطة بحساب مؤسسي آخر؛ احفظ نسخة وأعد فتح الحساب الصحيح قبل المزامنة');
    }
  }

  Future<void> remember(String uid, int revision, AcademyImport bundle) async {
    final who = await identity();
    if (uid != who.uid) throw StateError('تغيّر الحساب أثناء حفظ المزامنة');
    checkBinding(who.uid, who.inst);
    await store.write(
        _baseKey(uid, who.inst),
        jsonEncode({
          'revision': revision,
          'bundle': jsonDecode(
              AcademyCurriculum.exportBundle(bundle.nodes, bundle.links))
        }));
    await store.write(binding, '${who.inst}:${who.uid}');
  }

  Future<void> _apply(AcademyImport initial, AcademyImport desired,
      {required String reason,
      required String? expectedNodes,
      required String? expectedLinks,
      required String? expectedRevisions}) async {
    if (CurriculumWorkspaceMerge.equal(initial.nodes, desired.nodes) &&
        CurriculumWorkspaceMerge.equal(initial.links, desired.links)) {
      return;
    }
    final previousRevisions = store.readRecords(CurriculumRevisions.key);
    await store.writeRecordsBatch({
      AcademyCurriculum.nodesKey: desired.nodes,
      AcademyCurriculum.linksKey: desired.links,
      CurriculumRevisions.key: [
        ...previousRevisions,
        CurriculumRevisions.snapshot(initial.nodes, initial.links, reason)
      ],
    }, expectedRaw: {
      AcademyCurriculum.nodesKey: expectedNodes,
      AcademyCurriculum.linksKey: expectedLinks,
      CurriculumRevisions.key: expectedRevisions,
    });
  }

  Future<CurriculumWorkspaceStatus> sync(
      {Map<String, String> choices = const {}}) async {
    final who = await identity();
    checkBinding(who.uid, who.inst);
    final rawBefore = store.read(_baseKey(who.uid, who.inst));
    final local = current(),
        rawNodes = store.read(AcademyCurriculum.nodesKey),
        rawLinks = store.read(AcademyCurriculum.linksKey),
        rawRevisions = store.read(CurriculumRevisions.key),
        remoteResponse = await _cloudHead(who);
    final remoteRevision = remoteResponse['revision'] as int? ?? 0;
    final remote =
        remoteRevision == 0 ? null : decodeBundle(remoteResponse['bundle']);
    AcademyImport base;
    if (rawBefore == null) {
      base = AcademyImport(nodes: [], links: []);
      if (remote != null && local.nodes.isNotEmpty) {
        return CurriculumWorkspaceStatus(
            message:
                'توجد بيانات محلية وسحابية بلا أساس مزامنة مشترك. اختر الاستعادة أو الدمج يدويًا.',
            conflicts: ['initial:workspace'],
            cloudRevision: remoteRevision,
            pending: CurriculumWorkspacePending(
                base: base,
                local: local,
                cloud: remote,
                remoteRevision: remoteRevision));
      }
    } else {
      final raw = jsonDecode(rawBefore) as Map<String, dynamic>;
      if (raw['revision'] is! int) {
        throw const FormatException('Invalid base revision');
      }
      base = decodeBundle(raw['bundle']);
    }
    // The cloud may have been intentionally removed, but never treat a missing
    // document as permission to replace an existing local history silently.
    final cloud = remote ?? AcademyImport(nodes: [], links: []);
    final plan =
        CurriculumWorkspaceMerge.merge(base, local, cloud, choices: choices);
    if (!plan.safe) {
      return CurriculumWorkspaceStatus(
          message: 'المزامنة متوقفة حتى حل التعارضات أو إصلاح المراجع.',
          conflicts: plan.conflicts,
          issues: plan.issues,
          cloudRevision: remoteRevision,
          pending: CurriculumWorkspacePending(
              base: base,
              local: local,
              cloud: cloud,
              remoteRevision: remoteRevision));
    }
    var savedRevision = remoteRevision;
    final bundle = plan.bundle;
    if (!CurriculumWorkspaceMerge.equal(bundle.nodes, cloud.nodes) ||
        !CurriculumWorkspaceMerge.equal(bundle.links, cloud.links)) {
      final response = await _uploadBundle(who, bundle, remoteRevision);
      savedRevision = response['revision'] as int;
    }
    // The full local authoring snapshot and its revision are saved with a
    // compare-and-set. A concurrent local edit cannot be overwritten silently.
    await _apply(local, bundle,
        reason: 'نسخة احتياطية قبل دمج المزامنة السحابية V6.59',
        expectedNodes: rawNodes,
        expectedLinks: rawLinks,
        expectedRevisions: rawRevisions);
    await remember(who.uid, savedRevision, bundle);
    return CurriculumWorkspaceStatus(
        message:
            'تمت مزامنة مساحة التحرير الخاصة. لا يُنشر منهج مؤسسي تلقائيًا.',
        conflicts: const [],
        cloudRevision: savedRevision);
  }

  Future<void> applyExplicit(
      CurriculumWorkspacePending pending, Map<String, String> choices) async {
    final who = await identity();
    checkBinding(who.uid, who.inst);
    final local = current(),
        rawNodes = store.read(AcademyCurriculum.nodesKey),
        rawLinks = store.read(AcademyCurriculum.linksKey),
        rawRevisions = store.read(CurriculumRevisions.key);
    if (!CurriculumWorkspaceMerge.equal(local.nodes, pending.local.nodes) ||
        !CurriculumWorkspaceMerge.equal(local.links, pending.local.links)) {
      throw StateError('تغيّر المنهج المحلي؛ أعد المعاينة');
    }
    final initial = choices['initial:workspace'];
    final plan = initial == 'local'
        ? CurriculumMergeResult(pending.local, const [], const [])
        : initial == 'cloud'
            ? CurriculumMergeResult(pending.cloud, const [], const [])
            : CurriculumWorkspaceMerge.merge(
                pending.base, pending.local, pending.cloud,
                choices: choices);
    if (!plan.safe) throw StateError('هناك تعارضات أو علاقات غير صالحة');
    final res = await _uploadBundle(who, plan.bundle, pending.remoteRevision);
    await _apply(local, plan.bundle,
        reason: 'نسخة محلية قبل قرار دمج المزامنة',
        expectedNodes: rawNodes,
        expectedLinks: rawLinks,
        expectedRevisions: rawRevisions);
    await remember(who.uid, res['revision'] as int, plan.bundle);
  }

  Future<List<int>> history() async {
    final who = await identity();
    checkBinding(who.uid, who.inst);
    final response = await callStorage('history', {},
        expectedUid: who.uid, expectedInstitution: who.inst);
    return (response['items'] as List).cast<int>();
  }

  Future<void> restoreCloud(int version) async {
    final who = await identity();
    checkBinding(who.uid, who.inst);
    final remote = await callStorage('head', {},
        expectedUid: who.uid, expectedInstitution: who.inst);
    final response = await callStorage('restore',
        {'expectedRevision': remote['revision'], 'restoreRevision': version},
        expectedUid: who.uid, expectedInstitution: who.inst);
    // Do not overwrite the current local draft during a cloud-history restore.
    // A following sync performs a three-way reconciliation or raises conflicts.
    if (response['revision'] is! int) {
      throw StateError('تعذر التحقق من المراجعة المستعادة');
    }
    // Next sync reads the restored head and reconciles without erasing local edits.
  }
}
