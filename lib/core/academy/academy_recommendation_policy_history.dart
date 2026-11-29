import 'academy_recommendation_policy_revision.dart';

class AcademyRecommendationPolicyHistory {
  final List<AcademyRecommendationPolicyRevision> items;
  final int? nextCursor;
  const AcademyRecommendationPolicyHistory(this.items, this.nextCursor);
  factory AcademyRecommendationPolicyHistory.parse(Map r, String inst,
      {int? cursor}) {
    final rows = r['items'], next = r['nextCursor'];
    if (r['scope'] != 'institution_recommendation_policy_history' ||
        r['institutionId'] != inst ||
        rows is! List ||
        rows.length > 20 ||
        next != null && (next is! int || next < 1)) {
      throw const FormatException('policy history');
    }
    final items = rows
        .map((x) => AcademyRecommendationPolicyRevision.parse(x as Map, inst))
        .toList();
    int? previous = cursor;
    for (final x in items) {
      if (previous != null && x.policy.revision >= previous) {
        throw const FormatException('policy order');
      }
      previous = x.policy.revision;
    }
    if (next != null &&
        (items.length != 20 || next != items.last.policy.revision)) {
      throw const FormatException('policy cursor');
    }
    return AcademyRecommendationPolicyHistory(
        List.unmodifiable(items), next as int?);
  }
}
