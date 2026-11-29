class AcademyRecommendationArchiveStatus {
  final int? stored, expired, unexpired;
  final bool? inconsistent;
  const AcademyRecommendationArchiveStatus(
      this.stored, this.expired, this.unexpired, this.inconsistent);
  factory AcademyRecommendationArchiveStatus.parse(Map r, String inst) {
    final c = r['counts'], flag = r['inconsistent'];
    if (r['scope'] != 'institution_recommendation_archive_counts' ||
        r['institutionId'] != inst ||
        c is! Map ||
        c.length != 3 ||
        flag != null && flag is! bool) {
      throw const FormatException('archive counts');
    }
    int? n(String k) {
      if (!c.containsKey(k)) {
        throw const FormatException('archive count missing');
      }
      final v = c[k];
      if (v != null && (v is! int || v < 0)) {
        throw const FormatException('archive count');
      }
      return v as int?;
    }

    final stored = n('stored'),
        expired = n('expired'),
        unexpired = n('unexpired');
    if (flag !=
        (stored != null && expired != null && unexpired != null
            ? stored != expired + unexpired
            : null)) {
      throw const FormatException('archive count consistency');
    }
    return AcademyRecommendationArchiveStatus(
        stored, expired, unexpired, flag as bool?);
  }
}
