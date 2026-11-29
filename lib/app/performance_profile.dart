import 'package:flutter/widgets.dart';

/// Rendering budget, separate from the chosen palette, fonts and layout.
/// Smooth is deliberately the safe default for older Android phones and web.
/// A saved user's colors, navigation style and content are never modified.
enum PerformanceProfile { smooth, balanced, showcase }

extension PerformanceProfileDetails on PerformanceProfile {
  String get label => switch (this) {
        PerformanceProfile.smooth => 'انسيابي',
        PerformanceProfile.balanced => 'متوازن',
        PerformanceProfile.showcase => 'فاخر بالكامل',
      };

  String get description => switch (this) {
        PerformanceProfile.smooth =>
          'سلاسة التمرير أولًا؛ ألوان فاخرة بلا ظلال وحركات مكلفة.',
        PerformanceProfile.balanced => 'مؤثرات هادئة مع المحافظة على أداء جيد.',
        PerformanceProfile.showcase =>
          'كل المؤثرات البصرية؛ مناسب للأجهزة القوية.',
      };

  bool get animateEntrance => this != PerformanceProfile.smooth;
  bool get animateHover => this != PerformanceProfile.smooth;
  bool get paintDecorativeWaves => this != PerformanceProfile.smooth;
  bool get usePanelGradient => this != PerformanceProfile.smooth;
  bool get useLargeShadows => this == PerformanceProfile.showcase;
  double get panelElevationCap => switch (this) {
        PerformanceProfile.smooth => 0,
        PerformanceProfile.balanced => 1,
        PerformanceProfile.showcase => 6,
      };

  static PerformanceProfile fromStored(Object? value) =>
      PerformanceProfile.values.firstWhere(
        (candidate) => candidate.name == value,
        orElse: () => PerformanceProfile.smooth,
      );
}

/// Shared rendering preference. Tests and standalone previews without a scope
/// retain the legacy balanced appearance rather than getting implicit mocks.
class PerformanceScope extends InheritedWidget {
  const PerformanceScope(
      {super.key, required this.profile, required super.child});

  final PerformanceProfile profile;

  static PerformanceProfile of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PerformanceScope>()?.profile ??
      PerformanceProfile.balanced;

  @override
  bool updateShouldNotify(PerformanceScope oldWidget) =>
      profile != oldWidget.profile;
}
