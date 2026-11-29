class AcademyRecommendationQuota {
  final int used, limit, remaining, resetsAtMs;
  const AcademyRecommendationQuota(
      this.used, this.limit, this.remaining, this.resetsAtMs);
  factory AcademyRecommendationQuota.parse(Map r) {
    final used = r['used'],
        limit = r['limit'],
        remaining = r['remaining'],
        at = r['resetsAtMs'];
    if (used is! int ||
        used < 0 ||
        used > 10 ||
        limit is! int ||
        limit < 1 ||
        limit > 10 ||
        remaining is! int ||
        remaining != (used >= limit ? 0 : limit - used) ||
        at is! int ||
        at <= 0 ||
        at % 86400000 != 0) {
      throw const FormatException('recommendation quota');
    }
    return AcademyRecommendationQuota(used, limit, remaining, at);
  }
}
