import 'dart:convert';

/// UI preferences only. Stored separately from scores, lessons and plan data.
class StudentVisualSettings {
  const StudentVisualSettings(
      {this.density = 'comfortable',
      this.accent = 'ocean',
      this.activityLimit = 5,
      this.showTrends = true,
      this.showQuickAccess = true,
      this.tooltipSeconds = 3,
      this.motionLevel = 'subtle',
      this.performanceMode = false});

  static const key = 'student_dashboard_visual_v399';
  final String density; // comfortable, balanced, compact
  final String accent; // ocean, emerald, violet
  final int activityLimit;
  final bool showTrends;
  final bool showQuickAccess;

  /// A finite tooltip duration; never indefinitely cover adjacent controls.
  final int tooltipSeconds; // 1, 2, 3, 5, 7, 10
  final String motionLevel; // off, subtle, rich
  final bool performanceMode;

  StudentVisualSettings copyWith(
          {String? density,
          String? accent,
          int? activityLimit,
          bool? showTrends,
          bool? showQuickAccess,
          int? tooltipSeconds,
          String? motionLevel,
          bool? performanceMode}) =>
      StudentVisualSettings(
          density: density ?? this.density,
          accent: accent ?? this.accent,
          activityLimit: activityLimit ?? this.activityLimit,
          showTrends: showTrends ?? this.showTrends,
          showQuickAccess: showQuickAccess ?? this.showQuickAccess,
          tooltipSeconds: tooltipSeconds ?? this.tooltipSeconds,
          motionLevel: motionLevel ?? this.motionLevel,
          performanceMode: performanceMode ?? this.performanceMode);

  Map<String, dynamic> toJson() => {
        'density': density,
        'accent': accent,
        'activityLimit': activityLimit,
        'showTrends': showTrends,
        'showQuickAccess': showQuickAccess,
        'tooltipSeconds': tooltipSeconds,
        'motionLevel': motionLevel,
        'performanceMode': performanceMode,
      };
  String encode() => jsonEncode(toJson());

  static StudentVisualSettings decode(String? raw) {
    if (raw == null || raw.isEmpty) return const StudentVisualSettings();
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return const StudentVisualSettings();
      final density = data['density'];
      final accent = data['accent'];
      final n = data['activityLimit'];
      return StudentVisualSettings(
        density: {'comfortable', 'balanced', 'compact'}.contains(density)
            ? density as String
            : 'comfortable',
        accent: {'ocean', 'emerald', 'violet'}.contains(accent)
            ? accent as String
            : 'ocean',
        activityLimit: n is int && const [3, 5, 10, 20, 30].contains(n)
            ? n
            : n is int && n > 30
                ? 30
                : n is int && n < 3
                    ? 3
                    : 5,
        showTrends: data['showTrends'] != false,
        showQuickAccess: data['showQuickAccess'] != false,
        tooltipSeconds:
            const {1, 2, 3, 5, 7, 10}.contains(data['tooltipSeconds'])
                ? data['tooltipSeconds'] as int
                : 3,
        motionLevel:
            const {'off', 'subtle', 'rich'}.contains(data['motionLevel'])
                ? data['motionLevel'] as String
                : 'subtle',
        performanceMode: data['performanceMode'] == true,
      );
    } catch (_) {
      return const StudentVisualSettings();
    }
  }
}
