import '../security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../security/academy_firebase.dart';
import 'academy_recommendation_walk_job.dart';
import 'academy_recommendation_walk_result.dart';

class AcademyRecommendationWalkCloud {
  final String institutionId, uid;
  const AcademyRecommendationWalkCloud(this.institutionId, this.uid);
  bool get same => FirebaseAuth.instance.currentUser?.uid == uid;
  Future<AcademyRecommendationWalkResult> request(
      String action, AcademyRecommendationWalkJob? job) async {
    await ensureAcademyAppCheck();
    if (!same) throw StateError('account');
    final token = await FirebaseAuth.instance.currentUser!.getIdTokenResult();
    if (!same ||
        token.claims?['role'] != 'student' ||
        token.claims?['institutionId'] != institutionId) {
      throw StateError('scope');
    }
    final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyRecommendationWalk',
            options:
                HttpsCallableOptions(timeout: const Duration(seconds: 180)))
        .call({
      'action': action,
      'institutionId': institutionId,
      if (action != 'get') ...{
        'jobId': job?.id,
        'expectedRevision': job?.revision ?? 0
      }
    });
    if (!same) throw StateError('account');
    final result = AcademyRecommendationWalkResult.parse(
        Map<String, dynamic>.from(r.data as Map), institutionId);
    if (action == 'start') {
      if (result.job == null ||
          result.job!.revision != 1 ||
          result.job!.id == job?.id ||
          result.job!.status != 'scanning') {
        throw const FormatException('walk start');
      }
    } else if (action != 'get' &&
        (job == null ||
            result.job?.id != job.id ||
            result.job?.revision != job.revision + 1)) {
      throw const FormatException('walk revision');
    }
    return result;
  }
}
