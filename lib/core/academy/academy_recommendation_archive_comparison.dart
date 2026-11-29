class AcademyRecommendationArchiveComparison {
  final int matched,
      onlyBefore,
      onlyAfter,
      changed,
      remainingDelta,
      returnedDelta,
      beforeOmitted,
      afterOmitted;
  const AcademyRecommendationArchiveComparison(
      this.matched,
      this.onlyBefore,
      this.onlyAfter,
      this.changed,
      this.remainingDelta,
      this.returnedDelta,
      this.beforeOmitted,
      this.afterOmitted);
  factory AcademyRecommendationArchiveComparison.parse(
      Map r, String before, String after) {
    int n(String k, int min, int max) {
      final v = r[k];
      if (v is! int || v < min || v > max) {
        throw const FormatException('archive comparison');
      }
      return v;
    }

    if (r['scope'] != 'matched_observations_not_completion' ||
        r['beforeJobId'] != before ||
        r['afterJobId'] != after) {
      throw const FormatException('archive comparison scope');
    }
    final m = n('matched', 0, 200),
        a = n('onlyBefore', 0, 200),
        b = n('onlyAfter', 0, 200),
        c = n('changed', 0, m);
    if (m + a > 200 || m + b > 200) {
      throw const FormatException('archive comparison totals');
    }
    return AcademyRecommendationArchiveComparison(
        m,
        a,
        b,
        c,
        n('remainingDelta', -65 * m, 65 * m),
        n('returnedDelta', -65 * m, 65 * m),
        n('beforeOmitted', 0, 10000),
        n('afterOmitted', 0, 10000));
  }
}
