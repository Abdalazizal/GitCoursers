import '../security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../security/academy_firebase.dart';

class AcademyRecommendationStudentCloud {
  final String institutionId, uid;
  const AcademyRecommendationStudentCloud(this.institutionId, this.uid);
  bool get same => FirebaseAuth.instance.currentUser?.uid == uid;
  Future<Map<String, dynamic>> call(
      String name, Map<String, dynamic> fields) async {
    await ensureAcademyAppCheck();
    if (!same) throw StateError('account');
    final claims =
        (await FirebaseAuth.instance.currentUser!.getIdTokenResult()).claims;
    if (!same ||
        claims?['institutionId'] != institutionId ||
        claims?['role'] != 'student') {
      throw StateError('scope');
    }
    final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name,
            options:
                HttpsCallableOptions(timeout: const Duration(seconds: 120)))
        .call({'institutionId': institutionId, ...fields});
    if (!same) throw StateError('account');
    return Map<String, dynamic>.from(r.data as Map);
  }
}
