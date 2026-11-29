class AcademyRecommendationPolicy {
  final int revision, dailyStarts, retentionDays;
  final bool enabled, automaticAllowed;
  const AcademyRecommendationPolicy(this.revision, this.enabled,
      this.dailyStarts, this.retentionDays, this.automaticAllowed);
  factory AcademyRecommendationPolicy.parse(Map r) {
    final rev = r['revision'],
        daily = r['dailyStarts'],
        days = r['retentionDays'];
    if (rev is! int ||
        rev < 0 ||
        daily is! int ||
        daily < 1 ||
        daily > 10 ||
        days is! int ||
        days < 1 ||
        days > 30 ||
        r['enabled'] is! bool ||
        r['automaticAllowed'] is! bool) {
      throw const FormatException('recommendation policy');
    }
    return AcademyRecommendationPolicy(
        rev, r['enabled'] as bool, daily, days, r['automaticAllowed'] as bool);
  }
}
