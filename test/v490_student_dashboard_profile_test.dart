import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/student_dashboard_profile.dart';
import 'package:smart_horizons_academy/core/home/dashboard_layout.dart';
import 'package:smart_horizons_academy/core/home/student_visual_settings.dart';

void main() {
  test('roundtrip preserves order, visibility and visual preferences', () {
    final rows = DashboardLayout.move(DashboardLayout.defaults(), 'plan', -1);
    final hidden = DashboardLayout.setVisible(rows, 'recent', false);
    final visual =
        const StudentVisualSettings(density: 'compact', accent: 'violet');
    final restored = StudentDashboardProfile.parse(
        StudentDashboardProfile.serialize(hidden, visual));
    expect(restored.layout.first['id'], hidden.first['id']);
    expect(restored.layout.last['visible'], false);
    expect(restored.visual.density, 'compact');
    expect(restored.visual.accent, 'violet');
  });
  test('rejects unsupported profile', () {
    expect(() => StudentDashboardProfile.parse('{"version":1}'),
        throwsFormatException);
  });
  test('rejects empty visibility', () {
    final hidden = [
      for (final row in DashboardLayout.defaults()) {...row, 'visible': false}
    ];
    expect(
        () => StudentDashboardProfile.parse(StudentDashboardProfile.serialize(
            hidden, const StudentVisualSettings())),
        throwsFormatException);
  });
  test('rejects oversized and invalid JSON', () {
    expect(() => StudentDashboardProfile.parse('x' * 40000),
        throwsFormatException);
    expect(
        () => StudentDashboardProfile.parse('{broken'), throwsFormatException);
  });
}
