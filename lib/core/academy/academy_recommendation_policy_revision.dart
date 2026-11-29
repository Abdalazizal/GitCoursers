import 'academy_recommendation_policy.dart';

class AcademyRecommendationPolicyRevision {
  final AcademyRecommendationPolicy policy;
  final int updatedAtMs;
  final String actor, reason, digest;
  const AcademyRecommendationPolicyRevision(
      this.policy, this.updatedAtMs, this.actor, this.reason, this.digest);
  factory AcademyRecommendationPolicyRevision.parse(Map r, String inst) {
    final at = r['updatedAtMs'],
        actor = r['actor'],
        reason = r['reason'],
        digest = r['digest'],
        p = AcademyRecommendationPolicy.parse(r);
    if (r['institutionId'] != inst ||
        p.revision < 1 ||
        at is! int ||
        at < 0 ||
        actor is! String ||
        actor.isEmpty ||
        reason is! String ||
        reason.trim().length < 12 ||
        reason.length > 500 ||
        digest is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
      throw const FormatException('policy revision');
    }
    return AcademyRecommendationPolicyRevision(p, at, actor, reason, digest);
  }
}
