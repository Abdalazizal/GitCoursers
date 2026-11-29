class AcademyRecommendationWalkJob {
  final String id, status;
  final int revision, startedAtMs, expiresAtMs;
  final Map<String, int> counts;
  const AcademyRecommendationWalkJob._(this.id, this.status, this.revision,
      this.startedAtMs, this.expiresAtMs, this.counts);
  static const keys = [
    'steps',
    'directoryPages',
    'lessonPages',
    'lessons',
    'courseContexts',
    'unavailable'
  ];
  static bool validId(Object? v) =>
      v is String && RegExp(r'^j_[0-9a-f]{32}$').hasMatch(v);
  static bool number(Object? v) => v is int && v >= 0;
  static AcademyRecommendationWalkJob parse(Map r) {
    final c = r['counts'];
    if (!validId(r['id']) ||
        !['scanning', 'complete', 'cancelled', 'capped', 'expired']
            .contains(r['status']) ||
        !number(r['revision']) ||
        r['revision'] == 0 ||
        !number(r['startedAtMs']) ||
        !number(r['expiresAtMs']) ||
        r['expiresAtMs'] != r['startedAtMs'] + 86400000 ||
        c is! Map ||
        c.length != keys.length ||
        keys.any((k) => !number(c[k])) ||
        c['steps'] > 5000 ||
        c['directoryPages'] + c['lessonPages'] > c['steps'] ||
        c['lessons'] > 2 * c['lessonPages'] ||
        c['courseContexts'] > c['lessonPages'] ||
        c['unavailable'] > c['steps']) {
      throw const FormatException('walk job');
    }
    return AcademyRecommendationWalkJob._(
        r['id'] as String,
        r['status'] as String,
        r['revision'] as int,
        r['startedAtMs'] as int,
        r['expiresAtMs'] as int,
        Map.unmodifiable({for (final k in keys) k: c[k] as int}));
  }

  bool get scanning => status == 'scanning';
  static String statusLabel(String s) =>
      const {
        'scanning': 'قيد المسح',
        'complete': 'انتهت جولة المسح',
        'cancelled': 'ملغاة',
        'capped': 'بلغت الحد البرمجي',
        'expired': 'انتهت المهلة'
      }[s] ??
      'غير معروفة';
}
