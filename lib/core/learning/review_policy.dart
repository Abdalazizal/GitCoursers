/// A local-only schedule preference for existing self-graded flashcards.
/// This does not modify past review timestamps or imply skill certification.
class ReviewPolicy {
  static const key = 'stage3_spaced_review_policy_v371';
  static const id = 'review_policy';
  static const defaultMultiplier = 1.0;

  static double multiplier(List<Map<String, dynamic>> settings) {
    if (settings.isEmpty) return defaultMultiplier;
    final errors = validate(settings);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return (settings.single['multiplier'] as num).toDouble();
  }

  static List<String> validate(List<Map<String, dynamic>> records) {
    if (records.length > 1) {
      return ['يجب أن تحتوي سياسة المراجعة على سجل واحد فقط'];
    }
    if (records.isEmpty) return [];
    final item = records.single;
    final value = item['multiplier'];
    if (item['id'] != id ||
        value is! num ||
        !value.isFinite ||
        value < .5 ||
        value > 2 ||
        item['updatedAt'] is! String ||
        DateTime.tryParse(item['updatedAt'] as String) == null) {
      return ['سياسة التكرار المتباعد غير صالحة'];
    }
    return [];
  }

  static Map<String, dynamic> encode(double multiplier, DateTime now) {
    if (!multiplier.isFinite || multiplier < .5 || multiplier > 2) {
      throw ArgumentError('المعامل يجب أن يكون بين 0.5 و 2');
    }
    return {
      'id': id,
      'multiplier': multiplier,
      'updatedAt': now.toUtc().toIso8601String(),
    };
  }
}
