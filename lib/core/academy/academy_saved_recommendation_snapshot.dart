import 'academy_recommendation_walk_job.dart';
import 'academy_saved_recommendation_item.dart';

class AcademySavedRecommendationSnapshot {
  final String jobId;
  final int jobRevision, revision, createdAtMs, expiresAtMs, omitted;
  final Map<String, int> counts;
  final List<AcademySavedRecommendationItem> items;
  const AcademySavedRecommendationSnapshot(
      this.jobId,
      this.jobRevision,
      this.revision,
      this.createdAtMs,
      this.expiresAtMs,
      this.omitted,
      this.counts,
      this.items);
  factory AcademySavedRecommendationSnapshot.parse(Map r) {
    final rows = r['items'],
        counts = r['counts'],
        created = r['createdAtMs'],
        expires = r['expiresAtMs'];
    if (!AcademyRecommendationWalkJob.validId(r['jobId']) ||
        !AcademyRecommendationWalkJob.number(r['jobRevision']) ||
        r['jobRevision'] == 0 ||
        !AcademyRecommendationWalkJob.number(r['revision']) ||
        r['revision'] == 0 ||
        created is! int ||
        created < 0 ||
        expires is! int ||
        expires - created < 86400000 ||
        expires - created > 30 * 86400000 ||
        !AcademyRecommendationWalkJob.number(r['omitted']) ||
        r['omitted'] > 10000 ||
        rows is! List ||
        rows.length > 200 ||
        counts is! Map ||
        counts.length != 4) {
      throw const FormatException('saved recommendation snapshot');
    }
    final items = <AcademySavedRecommendationItem>[], keys = <String>{};
    for (final row in rows) {
      final item = AcademySavedRecommendationItem.parse(row as Map);
      if (!keys.add(item.key) ||
          item.observedAtMs < created ||
          item.observedAtMs >= expires) {
        throw const FormatException('saved recommendation item');
      }
      items.add(item);
    }
    for (final state in AcademySavedRecommendationItem.states) {
      if (counts[state] != items.where((i) => i.state == state).length) {
        throw const FormatException('saved recommendation counts');
      }
    }
    return AcademySavedRecommendationSnapshot(
        r['jobId'] as String,
        r['jobRevision'] as int,
        r['revision'] as int,
        created,
        expires,
        r['omitted'] as int,
        Map.unmodifiable({
          for (final s in AcademySavedRecommendationItem.states)
            s: counts[s] as int
        }),
        List.unmodifiable(items));
  }
}
