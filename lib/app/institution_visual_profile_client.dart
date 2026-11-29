import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/security/academy_firebase.dart';
import '../core/security/session_bound_callable.dart';
import 'institution_visual_profile.dart';
import 'institution_visual_prune_plan.dart';

class InstitutionVisualProfileClient {
  InstitutionVisualProfileClient(this.uid);
  final String uid;
  void _check() {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || u.uid != uid || !u.emailVerified) {
      throw StateError('academy_session_changed');
    }
  }

  Future<dynamic> _call(String name, [Map<String, dynamic>? data]) async {
    _check();
    await ensureAcademyAppCheck();
    _check();
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name)
        .call(data);
    _check();
    return result.data;
  }

  Future<InstitutionVisualRevision> read() async =>
      InstitutionVisualRevision.parse(
          await _call('institutionReadVisualProfile'));
  Future<InstitutionVisualRevision> write(
          InstitutionVisualProfile profile, int expected) async =>
      InstitutionVisualRevision.parse(await _call(
          'institutionWriteVisualProfile',
          {'profile': profile.toJson(), 'expectedRevision': expected}));
  Future<({List<InstitutionVisualRevision> rows, int? nextCursor})> history(
      {int? beforeRevision}) async {
    final data = await _call(
        'institutionListVisualHistory', {'beforeRevision': beforeRevision});
    if (data is! Map ||
        data['items'] is! List ||
        (data['items'] as List).length > 20) {
      throw const FormatException('invalid history');
    }
    final rows =
        (data['items'] as List).map(InstitutionVisualRevision.parse).toList();
    for (var i = 0; i < rows.length; i++) {
      if (rows[i].revision < 1 ||
          (i > 0 && rows[i - 1].revision <= rows[i].revision) ||
          (beforeRevision != null && rows[i].revision >= beforeRevision)) {
        throw const FormatException('invalid history order');
      }
    }
    final next = data['nextCursor'];
    if (next != null &&
        (next is! int || rows.length != 20 || next != rows.last.revision)) {
      throw const FormatException('invalid history cursor');
    }
    return (rows: rows, nextCursor: next as int?);
  }

  Future<InstitutionVisualPrunePlan> previewPrune(
          int current, Set<int> ids) async =>
      InstitutionVisualPrunePlan.parse(
          await _call('institutionPreviewVisualHistoryPrune',
              {'expectedRevision': current, 'revisions': ids.toList()}),
          current: current,
          selected: ids,
          committed: false);
  Future<InstitutionVisualPrunePlan> commitPrune(
      InstitutionVisualPrunePlan p) async {
    final result = InstitutionVisualPrunePlan.parse(
        await _call('institutionCommitVisualHistoryPrune', {
          'expectedRevision': p.currentRevision,
          'revisions': p.revisions,
          'approval': p.approval
        }),
        current: p.currentRevision,
        selected: p.revisions.toSet(),
        committed: true);
    if (result.approval != p.approval) {
      throw const FormatException('Prune receipt mismatch');
    }
    return result;
  }

  Future<InstitutionVisualRevision> restore(int revision, int expected) async =>
      InstitutionVisualRevision.parse(await _call(
          'institutionRestoreVisualHistory',
          {'historyRevision': revision, 'expectedRevision': expected}));
}
