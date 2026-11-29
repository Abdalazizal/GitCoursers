import '../security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../security/academy_firebase.dart';

typedef ExamDeskIdentity = ({String uid, String role, String institutionId});

class AcademyExamDeskCloud {
  const AcademyExamDeskCloud();

  Future<ExamDeskIdentity?> _identity(User? user) async {
    if (user == null || !user.emailVerified) return null;
    final claims = (await user.getIdTokenResult()).claims;
    final institution = claims?['institutionId'];
    final role = claims?['role'];
    if (institution is! String ||
        institution.isEmpty ||
        role is! String ||
        !const {'student', 'teacher', 'admin'}.contains(role)) {
      return null;
    }
    return (uid: user.uid, role: role, institutionId: institution);
  }

  Stream<ExamDeskIdentity?> identityChanges() =>
      FirebaseAuth.instance.idTokenChanges().asyncMap(_identity);

  Future<Map<String, dynamic>> invoke(
          ExamDeskIdentity identity, String examId, String action,
          [Map<String, dynamic> fields = const {}]) =>
      _call(identity, 'academyExamDesk',
          {'examId': examId, 'action': action, ...fields});

  Future<Map<String, dynamic>> directory(
          ExamDeskIdentity identity, String action,
          [Map<String, dynamic> fields = const {}]) =>
      _call(identity, 'academyExamDirectory', {'action': action, ...fields});

  Future<Map<String, dynamic>> staffCall(
      ExamDeskIdentity identity, String name, Map<String, dynamic> fields) {
    if (identity.role != 'teacher' && identity.role != 'admin') {
      throw StateError('يتطلب استوديو الاختبارات حساب موظف مؤسسي.');
    }
    return _call(identity, name, fields);
  }

  Future<Map<String, dynamic>> _call(ExamDeskIdentity identity, String name,
      Map<String, dynamic> fields) async {
    final auth = FirebaseAuth.instance;
    await ensureAcademyAppCheck();
    if (await _identity(auth.currentUser) != identity) {
      throw StateError('تغيّر الحساب المؤسسي. أعد فتح الاختبار.');
    }
    final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name,
            options:
                HttpsCallableOptions(timeout: const Duration(seconds: 100)));
    final result = await callable.call({
      ...fields,
      'institutionId': identity.institutionId,
      'expectedActorUid': identity.uid,
    });
    if (auth.currentUser?.uid != identity.uid) {
      throw StateError('تغيّر الحساب أثناء الطلب.');
    }
    if (result.data is! Map) {
      throw const FormatException('تعذرت قراءة استجابة خادم الاختبارات.');
    }
    return Map<String, dynamic>.from(result.data as Map);
  }
}
