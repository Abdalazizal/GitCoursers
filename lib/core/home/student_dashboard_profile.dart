import 'dart:convert';
import 'dashboard_layout.dart';
import 'student_visual_settings.dart';

/// Portable, versioned dashboard preferences. Never includes learner records.
class StudentDashboardProfile {
  static const schema = 'smart-horizons.student-dashboard.profile';
  static const version = 1;
  static const maxBytes = 32768;

  static String serialize(
          List<Map<String, dynamic>> layout, StudentVisualSettings visual) =>
      const JsonEncoder.withIndent('  ').convert({
        'schema': schema,
        'version': version,
        'layout': DashboardLayout.normalize(layout),
        'visual': visual.toJson(),
      });

  static ({List<Map<String, dynamic>> layout, StudentVisualSettings visual})
      parse(String raw) {
    if (utf8.encode(raw).length > maxBytes) {
      throw const FormatException('ملف التخصيص كبير جدًا');
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const FormatException('تنسيق JSON غير صالح');
    }
    if (decoded is! Map ||
        decoded['schema'] != schema ||
        decoded['version'] != version) {
      throw const FormatException('ملف التخصيص غير مدعوم');
    }
    final layout = decoded['layout'];
    final visual = decoded['visual'];
    if (layout is! List || visual is! Map) {
      throw const FormatException('بيانات التخصيص ناقصة');
    }
    // A foreign or corrupt profile cannot silently hide all dashboard panels.
    final normalized = DashboardLayout.normalize(layout);
    if (DashboardLayout.visibleOnly(normalized).isEmpty) {
      throw const FormatException('يجب إظهار قسم واحد على الأقل');
    }
    final settings = StudentVisualSettings.decode(jsonEncode(visual));
    return (layout: normalized, visual: settings);
  }
}
