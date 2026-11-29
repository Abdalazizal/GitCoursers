import 'academy_saved_recommendation_snapshot.dart';
import 'academy_recommendation_policy.dart';
import 'academy_recommendation_quota.dart';

class AcademySavedRecommendationResponse {
  final AcademySavedRecommendationSnapshot? snapshot;
  final AcademyRecommendationPolicy policy;
  final AcademyRecommendationQuota quota;
  const AcademySavedRecommendationResponse(
      this.snapshot, this.policy, this.quota);
  factory AcademySavedRecommendationResponse.parse(Map r, String inst) {
    if (r['scope'] != 'own_saved_recommendations' ||
        r['institutionId'] != inst) {
      throw const FormatException('recommendation scope');
    }
    final p = AcademyRecommendationPolicy.parse(r['policy'] as Map),
        q = AcademyRecommendationQuota.parse(r['quota'] as Map);
    if (q.limit != p.dailyStarts) {
      throw const FormatException('recommendation quota policy');
    }
    return AcademySavedRecommendationResponse(
        r['snapshot'] == null
            ? null
            : AcademySavedRecommendationSnapshot.parse(r['snapshot'] as Map),
        p,
        q);
  }
}
