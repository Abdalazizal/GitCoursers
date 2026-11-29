import 'dart:convert';

/// Order, visibility and width of the learner dashboard's main sections.
/// Pure rules: the screen reads and writes this through LocalStore.
class DashboardLayout {
  static const key = 'learner_dashboard_layout_v1';

  /// Main sections in their default order, with the label shown to the learner.
  static const sections = <String, String>{
    'summary': 'ملخص دراستك والمؤشرات',
    'next': 'الخطوة التالية',
    'progress': 'نسبة الإنجاز',
    'week': 'إنجازات هذا الأسبوع',
    'resume': 'أكمل من حيث توقفت',
    'urgent': 'المهام العاجلة',
    'plan': 'خطة اليوم',
    'upcoming': 'المهام القادمة',
    'shortcuts': 'وصول سريع',
    'goals': 'أهدافي',
    'recent': 'آخر نشاط',
  };

  /// Sections short enough to sit beside another one on wide screens.
  static const halfAllowed = {
    'next',
    'progress',
    'resume',
    'urgent',
    'upcoming',
    'shortcuts',
    'goals'
  };

  /// Monday first, matching the order of the weekly counts.
  static const weekdayNames = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد'
  ];

  static String labelOf(String id) => sections[id] ?? id;

  static List<Map<String, dynamic>> defaults() => [
        for (final id in sections.keys)
          {'id': id, 'visible': true, 'width': 'full'},
      ];

  /// Keeps known sections only, once each, in the stored order. Missing
  /// sections are appended in their default order, so no section is lost.
  static List<Map<String, dynamic>> normalize(dynamic raw) {
    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is! Map) continue;
        final id = e['id'];
        if (id is! String || !sections.containsKey(id) || !seen.add(id)) {
          continue;
        }
        final visible = e['visible'] is bool ? e['visible'] as bool : true;
        final half = e['width'] == 'half' && halfAllowed.contains(id);
        out.add(
            {'id': id, 'visible': visible, 'width': half ? 'half' : 'full'});
      }
    }
    for (final d in defaults()) {
      if (seen.add(d['id'] as String)) out.add(d);
    }
    return out;
  }

  /// Moves one section by [delta] places; a move past either end changes nothing.
  static List<Map<String, dynamic>> move(
      List<Map<String, dynamic>> layout, String id, int delta) {
    final list = [
      for (final s in layout) {...s}
    ];
    final from = list.indexWhere((s) => s['id'] == id);
    if (from < 0) throw const FormatException('القسم غير موجود');
    final to = from + delta;
    if (to < 0 || to >= list.length) return list;
    final item = list.removeAt(from);
    list.insert(to, item);
    return list;
  }

  static List<Map<String, dynamic>> setVisible(
          List<Map<String, dynamic>> layout, String id, bool visible) =>
      [
        for (final s in layout)
          if (s['id'] == id) {...s, 'visible': visible} else {...s}
      ];

  static List<Map<String, dynamic>> setWidth(
      List<Map<String, dynamic>> layout, String id, String width) {
    if (width != 'full' && width != 'half') {
      throw const FormatException('العرض غير صالح');
    }
    if (width == 'half' && !halfAllowed.contains(id)) {
      throw FormatException('لا يمكن عرض "${labelOf(id)}" بنصف الصفحة');
    }
    return [
      for (final s in layout)
        if (s['id'] == id) {...s, 'width': width} else {...s}
    ];
  }

  static List<Map<String, dynamic>> visibleOnly(
          List<Map<String, dynamic>> layout) =>
      [
        for (final s in layout)
          if (s['visible'] == true) s
      ];

  static String encode(List<Map<String, dynamic>> layout) =>
      jsonEncode(normalize(layout));

  /// A stored value that cannot be read gives the default layout.
  static List<Map<String, dynamic>> decode(String? raw) {
    if (raw == null || raw.isEmpty) return defaults();
    try {
      return normalize(jsonDecode(raw));
    } catch (_) {
      return defaults();
    }
  }
}
