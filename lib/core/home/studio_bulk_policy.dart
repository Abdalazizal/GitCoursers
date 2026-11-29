import 'home_dynamic_cards.dart';
import 'studio_design_diagnostics.dart';

/// Non-destructive policy batches, with a complete preview BEFORE saving.
/// A lock protects from batch UX mistakes, not from server authorization.
class StudioBulkPlan {
  const StudioBulkPlan(
      {required this.operation,
      required this.eligible,
      required this.changed,
      required this.lockedSkipped,
      required this.after});
  final String operation;
  final int eligible;
  final int changed;
  final int lockedSkipped;
  final List<Map<String, dynamic>> after;
}

class StudioBulkPolicy {
  static const operations = <String, String>{
    'readability': 'تحسين وضوح النصوص والتباين',
    'uniformSpacing': 'توحيد المسافات والزوايا',
    'reduceEffects': 'تقليل المؤثرات البصرية',
    'studyFocus': 'تنسيق مناسب للدراسة المطولة',
  };

  static StudioBulkPlan prepare(Object? raw, String operation,
      {String group = 'all'}) {
    if (!operations.containsKey(operation)) {
      throw const FormatException('سياسة تعديل غير مدعومة.');
    }
    final cards = HomeDynamicCards.normalize(raw);
    var eligible = 0, skipped = 0, changed = 0;
    final result = <Map<String, dynamic>>[];
    for (final card in cards) {
      if (group != 'all' && card['group'] != group) {
        result.add(card);
        continue;
      }
      if (card['locked'] == true) {
        skipped++;
        result.add(card);
        continue;
      }
      eligible++;
      final updated = <String, dynamic>{...card};
      switch (operation) {
        case 'readability':
          updated['autoContrast'] = true;
          updated['opacity'] = 1.0;
          updated['components'] = [
            for (final part in HomeDynamicCards.components(card['components']))
              {
                ...part,
                'fontScale':
                    (part['fontScale'] as num).toDouble().clamp(1.0, 2.0)
              },
          ];
          // Reuse the actual conservative contrast-repair engine for custom
          // component surfaces instead of only toggling the auto flag.
          updated
              .addAll(StudioDesignDiagnostics.repairContrast([updated]).single);
          break;
        case 'uniformSpacing':
          updated['padding'] = 16.0;
          updated['cornerRadius'] = 18.0;
          break;
        case 'reduceEffects':
          updated['shadowStrength'] = 0.0;
          updated['gradientStrength'] = 0.0;
          updated['opacity'] = 1.0;
          break;
        case 'studyFocus':
          updated['autoContrast'] = true;
          updated['opacity'] = 1.0;
          updated['padding'] = 18.0;
          updated['shadowStrength'] = 0.0;
          updated['componentLayout'] = 'vertical';
          break;
      }
      if (!_equals(updated, card)) changed++;
      result.add(updated);
    }
    return StudioBulkPlan(
        operation: operation,
        eligible: eligible,
        changed: changed,
        lockedSkipped: skipped,
        after: result);
  }

  static bool _equals(Map<String, dynamic> a, Map<String, dynamic> b) =>
      _deepEquals(a, b);

  /// Structural equality. Nested maps were previously compared by identity,
  /// so every card with a nested map was reported as changed and repeated
  /// policies were never idempotent.
  static bool _deepEquals(Object? x, Object? y) {
    if (x is Map && y is Map) {
      if (x.length != y.length) return false;
      for (final key in x.keys) {
        if (!y.containsKey(key) || !_deepEquals(x[key], y[key])) return false;
      }
      return true;
    }
    if (x is List && y is List) {
      if (x.length != y.length) return false;
      for (var i = 0; i < x.length; i++) {
        if (!_deepEquals(x[i], y[i])) return false;
      }
      return true;
    }
    if (x is num && y is num) return x == y;
    return x == y;
  }
}
