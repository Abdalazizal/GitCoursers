import 'dart:math' as math;

/// Shape of a page transition across the app.
enum MotionStyle { fade, slide, scale }

/// One motion scale for every route, list and reveal in the app. Pure Dart so
/// the timing rules can be tested without a widget tree. Reduced-motion
/// preferences from the operating system are applied by the widgets, not here.
class MotionPrefs {
  const MotionPrefs({
    this.enabled = true,
    this.rich = false,
    this.style = MotionStyle.slide,
    this.stagger = false,
  });

  static const defaults = MotionPrefs();
  static const maxStaggerSteps = 12;

  /// Master switch. Off means every transition and reveal is instant.
  final bool enabled;

  /// Subtle (false) or rich (true) timing and travel distance.
  final bool rich;
  final MotionStyle style;

  /// Whether list items reveal one after another.
  final bool stagger;

  Duration get duration =>
      !enabled ? Duration.zero : Duration(milliseconds: rich ? 280 : 150);

  Duration get reverseDuration =>
      !enabled ? Duration.zero : Duration(milliseconds: rich ? 190 : 110);

  /// Vertical travel in logical pixels for slide and list reveals.
  double get travel => !enabled
      ? 0
      : rich
          ? 24
          : 8;

  /// Delay before list item [index] starts. Items past the cap share one delay
  /// so long lists do not wait on their last rows.
  Duration staggerDelay(int index) {
    if (!enabled || !stagger || index <= 0) return Duration.zero;
    final steps = math.min(index, maxStaggerSteps);
    return Duration(milliseconds: steps * (rich ? 40 : 20));
  }

  MotionPrefs copyWith(
          {bool? enabled, bool? rich, MotionStyle? style, bool? stagger}) =>
      MotionPrefs(
        enabled: enabled ?? this.enabled,
        rich: rich ?? this.rich,
        style: style ?? this.style,
        stagger: stagger ?? this.stagger,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'rich': rich,
        'style': style.name,
        'stagger': stagger,
      };

  /// Missing or invalid values fall back to defaults; booleans must be real
  /// booleans, so the string "false" does not switch anything off.
  static MotionPrefs fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    final name = raw['style'];
    var style = defaults.style;
    for (final candidate in MotionStyle.values) {
      if (candidate.name == name) style = candidate;
    }
    return MotionPrefs(
      enabled:
          raw['enabled'] is bool ? raw['enabled'] as bool : defaults.enabled,
      rich: raw['rich'] is bool ? raw['rich'] as bool : defaults.rich,
      style: style,
      stagger:
          raw['stagger'] is bool ? raw['stagger'] as bool : defaults.stagger,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MotionPrefs &&
      other.enabled == enabled &&
      other.rich == rich &&
      other.style == style &&
      other.stagger == stagger;

  @override
  int get hashCode => Object.hash(enabled, rich, style, stagger);
}
