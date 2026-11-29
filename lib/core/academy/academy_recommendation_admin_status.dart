class AcademyRecommendationAdminStatus {
  final Map<String, int?> counts;
  final Map<String, int> stats;
  final int? lastTickMs;
  const AcademyRecommendationAdminStatus(
      this.counts, this.stats, this.lastTickMs);
  static const countKeys = [
    'saved',
    'expired',
    'automatic',
    'scanning',
    'complete'
  ];
  static const statKeys = [
    'scanned',
    'advanced',
    'finished',
    'ineligible',
    'policy_paused',
    'stale',
    'failed',
    'skipped',
    'invalid'
  ];
  factory AcademyRecommendationAdminStatus.parse(Map r, String inst) {
    final counts = r['counts'], w = r['worker'];
    if (r['scope'] != 'institution_recommendation_stored_counts' ||
        r['institutionId'] != inst ||
        counts is! Map ||
        counts.length != countKeys.length ||
        !countKeys.every((k) =>
            counts.containsKey(k) &&
            (counts[k] == null || counts[k] is int && counts[k] >= 0)) ||
        w is! Map ||
        w['stats'] is! Map ||
        w['lastTickMs'] != null &&
            (w['lastTickMs'] is! int || w['lastTickMs'] < 0)) {
      throw const FormatException('recommendation admin status');
    }
    final s = w['stats'] as Map;
    if (s.length != statKeys.length ||
        !statKeys.every((k) => s[k] is int && s[k] >= 0 && s[k] <= 3) ||
        statKeys.skip(1).fold<int>(0, (n, k) => n + (s[k] as int)) !=
            s['scanned']) {
      throw const FormatException('recommendation worker status');
    }
    return AcademyRecommendationAdminStatus(
        Map.unmodifiable({for (final k in countKeys) k: counts[k] as int?}),
        Map.unmodifiable({for (final k in statKeys) k: s[k] as int}),
        w['lastTickMs'] as int?);
  }
}
