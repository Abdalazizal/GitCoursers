import '../../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/security/academy_firebase.dart';

class LearningInboxClient {
  LearningInboxClient(this.uid);
  final String uid;
  String? _institutionId;
  bool get current => FirebaseAuth.instance.currentUser?.uid == uid;
  Future<Map<String, dynamic>> call(String action, Map<String, dynamic> args,
      {String functionName = 'academyLearningInbox'}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (!current || user == null || !user.emailVerified) {
      throw StateError('يلزم حساب مؤسسي موثق');
    }
    final claims = (await user.getIdTokenResult()).claims;
    final inst = claims?['institutionId'];
    if (inst is! String ||
        !const {'student', 'teacher', 'admin'}.contains(claims?['role']) ||
        (_institutionId != null && _institutionId != inst)) {
      throw StateError('تغيرت هوية المؤسسة');
    }
    _institutionId = inst;
    await ensureAcademyAppCheck();
    if (!current) throw StateError('تغير الحساب');
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(functionName)
        .call(<String, dynamic>{
      'institutionId': inst,
      'action': action,
      ...args
    });
    if (!current) throw StateError('تغير الحساب');
    return Map<String, dynamic>.from(result.data as Map);
  }
}
