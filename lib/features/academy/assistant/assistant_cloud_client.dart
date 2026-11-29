import '../../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/security/academy_firebase.dart';

/// Keep account and institutional context fixed across async boundaries.
class AssistantCloudClient {
  const AssistantCloudClient(this.uid, {required this.admin});
  final String uid;
  final bool admin;
  Future<void> _guard(String institutionId) async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || u.uid != uid || !u.emailVerified) {
      throw StateError('account');
    }
    final claims = (await u.getIdTokenResult()).claims;
    if (FirebaseAuth.instance.currentUser?.uid != uid ||
        (admin
            ? (claims?['platformRoot'] != true)
            : (claims?['role'] != 'student' ||
                claims?['institutionId'] != institutionId))) {
      throw StateError('scope');
    }
  }

  Future<Map<String, dynamic>> call(
      String name, Map<String, dynamic> data) async {
    final id = data['institutionId'] as String;
    await _guard(id);
    await ensureAcademyAppCheck();
    await _guard(id);
    final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name)
        .call(data);
    await _guard(id);
    if (r.data is! Map) throw const FormatException('response');
    return Map<String, dynamic>.from(r.data as Map);
  }
}
