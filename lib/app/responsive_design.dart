import 'dart:math' as math;

/// The shared layout thresholds for the academy's visual system.
///
/// These helpers intentionally depend on *available content width* instead
/// of device categories: an open desktop rail and a large text setting can
/// reduce the usable space as much as a narrow tablet would.
class HorizonResponsiveDesign {
  const HorizonResponsiveDesign._();

  /// Layout count for compact metric cards. Large accessibility text requires
  /// wider cards so figures and Arabic titles are never squeezed into slivers.
  static int metrics(double availableWidth, {double textScale = 1}) {
    if (!availableWidth.isFinite || availableWidth <= 0) return 1;
    final minimum = textScale >= 1.6
        ? 270.0
        : textScale >= 1.3
            ? 230.0
            : 164.0;
    return math.max(
        1, math.min(4, ((availableWidth + 10) / (minimum + 10)).floor()));
  }

  static int actions(double availableWidth, {double textScale = 1}) {
    if (!availableWidth.isFinite || availableWidth <= 0) return 1;
    final minimum = textScale >= 1.5 ? 260.0 : 168.0;
    return math.max(
        1, math.min(4, ((availableWidth + 10) / (minimum + 10)).floor()));
  }

  /// Rich content cards in the library, course gallery, and results layouts.
  static int content(double availableWidth, {double textScale = 1}) {
    if (!availableWidth.isFinite || availableWidth <= 0) return 1;
    final minimum = textScale >= 1.4 ? 330.0 : 268.0;
    return math.max(
        1, math.min(4, ((availableWidth + 12) / (minimum + 12)).floor()));
  }

  static int analytics(double availableWidth, {double textScale = 1}) {
    if (!availableWidth.isFinite || availableWidth <= 0) return 1;
    final minimum = textScale >= 1.5 ? 440.0 : 335.0;
    return math.max(
        1, math.min(3, ((availableWidth + 12) / (minimum + 12)).floor()));
  }

  static bool split(double availableWidth,
          {double breakpoint = 1080, double textScale = 1}) =>
      availableWidth.isFinite &&
      availableWidth >= breakpoint &&
      textScale < 1.5;

  static double pageInset(double availableWidth) {
    if (availableWidth < 370) return 12;
    if (availableWidth < 900) return 16;
    return 22;
  }
}
