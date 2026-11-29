import '../security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Only institution staff may enter and review server-hosted academic results.
/// Local progress, lesson completion and quiz attempts are not input evidence.
class AcademyOfficialResultsCloud {
  AcademyOfficialResultsCloud(
      {FirebaseAuth? auth, FirebaseFunctions? functions})
      : _auth = auth ?? FirebaseAuth.instance,
        _functions =
            functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');
  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;

  Future<({String institutionId, String role})> identity() async {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('يلزم حساب مؤسسي موثّق');
    }
    final token = await user.getIdTokenResult(true);
    final institution = token.claims?['institutionId'];
    final role = token.claims?['role'];
    if (institution is! String ||
        institution.isEmpty ||
        (role != 'admin' && role != 'teacher')) {
      throw StateError('إدارة النتائج متاحة للمعلمين والإدارة المصرّح لهم فقط');
    }
    return (institutionId: institution, role: role as String);
  }

  Future<Map<String, dynamic>> _invoke(
      String name, Map<String, dynamic> data) async {
    final identityValue = await identity();
    final response = await _functions
        .sessionCallable(name,
            options: HttpsCallableOptions(timeout: const Duration(seconds: 30)))
        .call(<String, dynamic>{
      'institutionId': identityValue.institutionId,
      ...data
    });
    if (response.data is! Map) {
      throw const FormatException('استجابة خادم النتائج غير صالحة');
    }
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<List<Map<String, dynamic>>> queue() async {
    final result = await _invoke('academyOfficialQueue', {});
    final raw = result['records'];
    if (raw is! List || raw.length > 50) {
      throw const FormatException('قائمة النتائج غير صالحة');
    }
    return raw.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<Map<String, dynamic>> get(String recordId) =>
      _invoke('academyOfficialGet', {'recordId': recordId});

  Future<List<Map<String, dynamic>>> history(String recordId) async {
    final result =
        await _invoke('academyOfficialHistory', {'recordId': recordId});
    final raw = result['events'];
    if (raw is! List || raw.length > 150) {
      throw const FormatException('سجل التدقيق غير صالح');
    }
    return raw.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Future<Map<String, dynamic>> saveDraft(Map<String, dynamic> fields) =>
      _invoke('academyOfficialSaveDraft', fields);

  Future<Map<String, dynamic>> decision(
          String recordId, String action, int revision) =>
      _invoke('academyOfficialDecision', {
        'recordId': recordId,
        'action': action,
        'expectedRevision': revision
      });

  /// A signed attestation from an institution-approved source is required.
  /// The app never generates source signatures or turns local progress into proof.
  Future<Map<String, dynamic>> proposeImportedCorrection(
          String evidenceDocumentId,
          Map<String, dynamic> envelope,
          int expectedRevision) =>
      _invoke('academyAcademicCorrectionPropose', {
        'evidenceDocumentId': evidenceDocumentId,
        'envelope': envelope,
        'expectedRevision': expectedRevision
      });

  Future<Map<String, dynamic>> importedCorrectionDecision(
          String evidenceDocumentId, String action, int expectedRevision) =>
      _invoke('academyAcademicCorrectionDecision', {
        'evidenceDocumentId': evidenceDocumentId,
        'action': action,
        'expectedRevision': expectedRevision
      });

  Future<Map<String, dynamic>> importedCorrectionGet(
          String evidenceDocumentId) =>
      _invoke('academyAcademicCorrectionGet',
          {'evidenceDocumentId': evidenceDocumentId});

  Future<List<Map<String, dynamic>>> importedCorrectionQueue() async {
    final result = await _invoke('academyAcademicCorrectionQueue', {});
    final raw = result['records'];
    if (raw is! List || raw.length > 50) {
      throw const FormatException('قائمة التصحيحات المؤسسية غير صالحة');
    }
    return raw.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Future<Map<String, dynamic>> importedCorrectionSourceStatus() =>
      _invoke('academyAcademicCorrectionSourceStatus', {});

  Future<List<Map<String, dynamic>>> importedCorrectionHistory(
      String evidenceDocumentId) async {
    final result = await _invoke('academyAcademicCorrectionHistory',
        {'evidenceDocumentId': evidenceDocumentId});
    final raw = result['events'];
    if (raw is! List || raw.length > 150) {
      throw const FormatException('سجل تدقيق التصحيحات غير صالح');
    }
    return raw.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }
}
