/// User-chosen weights for the four groups of the rule-based recommendation.
/// 100 keeps the default score; the range is 50 to 150, in steps of 10.
class HomeRecommendationWeights {
  static const groups = <String>{'task', 'review', 'progress', 'assessment'};
  static const options = <int>[
    50,
    60,
    70,
    80,
    90,
    100,
    110,
    120,
    130,
    140,
    150
  ];

  /// Every group is present in the result. Unknown groups and out-of-range values are dropped.
  static Map<String, int> normalize(Object? raw) {
    final result = {for (final g in groups) g: 100};
    if (raw is! Map) return result;
    raw.forEach((key, value) {
      if (key is String &&
          groups.contains(key) &&
          value is int &&
          options.contains(value)) {
        result[key] = value;
      }
    });
    return result;
  }
}
