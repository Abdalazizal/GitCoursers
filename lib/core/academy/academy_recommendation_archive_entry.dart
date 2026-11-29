import 'academy_recommendation_walk_job.dart';

class AcademyRecommendationArchiveEntry {
  final String jobId, status, digest;
  final int archivedAtMs, expiresAtMs, items, omitted;
  const AcademyRecommendationArchiveEntry(this.jobId, this.status, this.digest,
      this.archivedAtMs, this.expiresAtMs, this.items, this.omitted);
  factory AcademyRecommendationArchiveEntry.parse(Map r) {
    final id = r['jobId'],
        status = r['status'],
        digest = r['digest'],
        at = r['archivedAtMs'],
        expiry = r['expiresAtMs'],
        items = r['items'],
        omitted = r['omitted'];
    if (!AcademyRecommendationWalkJob.validId(id) ||
        !['complete', 'cancelled', 'capped', 'expired'].contains(status) ||
        digest is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ||
        at is! int ||
        at < 0 ||
        expiry is! int ||
        expiry <= at ||
        items is! int ||
        items < 0 ||
        items > 200 ||
        omitted is! int ||
        omitted < 0 ||
        omitted > 10000) {
      throw const FormatException('archive entry');
    }
    return AcademyRecommendationArchiveEntry(
        id as String, status as String, digest, at, expiry, items, omitted);
  }
  String get label =>
      const {
        'complete': 'مكتملة',
        'cancelled': 'ملغاة',
        'capped': 'بلغت السقف',
        'expired': 'انتهت المهلة'
      }[status] ??
      status;
}
