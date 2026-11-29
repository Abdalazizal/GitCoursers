import '../security/session_bound_callable.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../security/academy_firebase.dart';
import 'academy_learning_directory.dart';

class AcademyLearningDirectoryClient {
  final String institutionId, uid;
  const AcademyLearningDirectoryClient(this.institutionId, this.uid);
  Future<AcademyLearningDirectoryPage> page(String action,
      {String? cursor, Map<String, dynamic>? cohort, String? programId}) async {
    await ensureAcademyAppCheck();
    final user = FirebaseAuth.instance.currentUser;
    if (user?.uid != uid) throw StateError('account');
    final token = await user!.getIdTokenResult();
    if (token.claims?['institutionId'] != institutionId ||
        token.claims?['role'] != 'student' ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('scope');
    }
    if (action != 'cohorts' && cohort == null) throw ArgumentError('cohort');
    final selected = cohort ?? const <String, dynamic>{};
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyDiscoverLearningDirectory',
            options:
                HttpsCallableOptions(timeout: const Duration(seconds: 120)))
        .call({
      'institutionId': institutionId,
      'action': action,
      'cursor': cursor,
      if (action != 'cohorts') ...{
        'cohortId': selected['cohortId'],
        'departmentId': selected['departmentId']
      },
      if (action == 'courses') 'programId': programId
    });
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('account');
    }
    return AcademyLearningDirectoryPage.parse(
        Map<String, dynamic>.from(result.data as Map),
        institutionId,
        action,
        cursor);
  }
}
