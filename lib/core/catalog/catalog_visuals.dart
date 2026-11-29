import 'package:flutter/material.dart';

/// Shared presentation tokens; values are stored per section, not hardcoded routes.
class CatalogVisuals {
  static const icons = <String, IconData>{
    'school': Icons.school_outlined,
    'book': Icons.menu_book_outlined,
    'science': Icons.science_outlined,
    'quiz': Icons.quiz_outlined,
    'calendar': Icons.calendar_month_outlined,
    'notifications': Icons.notifications_outlined,
    'folder': Icons.folder_outlined,
    'note': Icons.edit_note_outlined,
    'people': Icons.people_outline,
    'robot': Icons.smart_toy_outlined,
    'chart': Icons.insights_outlined,
    'settings': Icons.tune,
    'video': Icons.video_library_outlined,
    'project': Icons.account_tree_outlined,
    'home': Icons.home_outlined,
    'star': Icons.workspace_premium_outlined,
    'terminal': Icons.terminal_outlined,
    'edit_note': Icons.edit_note_outlined,
    'local_library': Icons.local_library_outlined,
    'calendar_month': Icons.calendar_month_outlined,
    'smart_toy': Icons.smart_toy_outlined,
    'emoji_events': Icons.emoji_events_outlined,
    'groups': Icons.groups_outlined,
    'work': Icons.work_outline,
    'person': Icons.person_outline,
    'dashboard': Icons.space_dashboard_outlined,
    'analytics': Icons.analytics_outlined,
    'route': Icons.route_outlined,
    'today': Icons.today_outlined,
    'urgent': Icons.priority_high_outlined,
    'history': Icons.history_outlined,
    'brain': Icons.psychology_alt_outlined,
    'shortcuts': Icons.tune_outlined,
    'summary': Icons.summarize_outlined,
    'lab': Icons.biotech_outlined,
    'library': Icons.local_library_outlined,
    'assessment': Icons.fact_check_outlined,
    'profile': Icons.account_circle_outlined,
    'community': Icons.forum_outlined,
    'tasks': Icons.task_alt_outlined,
    'focus': Icons.timer_outlined,
    'achievements': Icons.emoji_events_outlined,
    'lesson': Icons.cast_for_education_outlined,
    'files': Icons.file_copy_outlined,
    'chat': Icons.chat_bubble_outline,
    'search': Icons.manage_search_outlined,
    'backup': Icons.backup_outlined,
    'security': Icons.security_outlined,
    'design': Icons.palette_outlined,
    'exam': Icons.assignment_turned_in_outlined,
    'flashcards': Icons.style_outlined,
    'media': Icons.perm_media_outlined,
    'schedule': Icons.event_note_outlined,
    'target': Icons.flag_outlined,
    'report': Icons.bar_chart_outlined,
    'network': Icons.hub_outlined,
    'code': Icons.code_outlined,
    'workshop': Icons.construction_outlined,
    'help': Icons.help_outline,
  };
  static IconData icon(Object? value) =>
      icons[value?.toString()] ?? Icons.dashboard_customize_outlined;

  /// If a section was never assigned an icon, use its identity or meaning.
  /// The fallback preserves existing IDs, themes and saved user preferences.
  static const mainDefaults = <String, String>{
    'section_01': 'home',
    'section_02': 'school',
    'section_03': 'lesson',
    'section_04': 'summary',
    'section_05': 'lab',
    'section_06': 'exam',
    'section_07': 'library',
    'section_08': 'calendar',
    'section_09': 'notifications',
    'section_10': 'robot',
    'section_11': 'achievements',
    'section_12': 'community',
    'section_13': 'project',
    'section_14': 'profile',
    'section_15': 'settings',
    'section_16': 'people',
    'section_17': 'school',
    'section_18': 'video',
    'section_19': 'brain',
    'section_20': 'robot',
    'section_21': 'science',
    'section_22': 'assessment',
    'section_23': 'lesson',
    'section_24': 'security',
    'section_25': 'science',
    'section_26': 'achievements',
    'section_27': 'library',
    'section_28': 'network',
    'section_29': 'analytics',
    'section_30': 'work',
    'section_31': 'security',
    'section_32': 'settings',
  };
  static const homeDefaults = <String, String>{
    'section_01_item_01': 'dashboard',
    'section_01_item_02': 'analytics',
    'section_01_item_03': 'route',
    'section_01_item_04': 'today',
    'section_01_item_05': 'urgent',
    'section_01_item_06': 'history',
    'section_01_item_07': 'brain',
    'section_01_item_08': 'shortcuts',
  };
  static IconData forEntry(Map<String, dynamic> entry, {String? parentId}) {
    final choice = entry['icon']?.toString();
    if (choice != null && icons.containsKey(choice) && choice != 'folder') {
      return icons[choice]!;
    }
    final id = entry['id']?.toString() ?? '';
    final fallback = homeDefaults[id] ?? mainDefaults[id];
    if (fallback != null) return icons[fallback]!;
    final title = (entry['title'] ?? '').toString();
    const keywords = <String, String>{
      'اختبار': 'exam',
      'تقييم': 'assessment',
      'ملخص': 'summary',
      'محاضر': 'video',
      'فيديو': 'video',
      'صوت': 'media',
      'ملف': 'files',
      'كتاب': 'book',
      'مكتبة': 'library',
      'مراجعة': 'flashcards',
      'خطة': 'today',
      'تقويم': 'calendar',
      'تنبيه': 'notifications',
      'تقرير': 'report',
      'تحليل': 'analytics',
      'إنجاز': 'achievements',
      'مشروع': 'project',
      'شبك': 'network',
      'برمج': 'code',
      'تجرب': 'science',
      'مختبر': 'lab',
      'مجتمع': 'community',
      'نقاش': 'chat',
      'درس': 'lesson',
      'بحث': 'search',
      'إعداد': 'settings',
      'أمان': 'security',
      'نسخ': 'backup',
      'هدف': 'target',
      'وقت': 'focus',
      'مهمة': 'tasks',
    };
    for (final entry in keywords.entries) {
      if (title.contains(entry.key)) return icons[entry.value]!;
    }
    final parent = mainDefaults[parentId];
    return icons[parent] ?? icons[choice] ?? Icons.grid_view_rounded;
  }

  static Color? color(Object? value) {
    final hex = value?.toString().replaceAll('#', '');
    if (hex == null || !RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
    return Color(int.parse('FF$hex', radix: 16));
  }

  /// Fifteen distinct, harmonious colors, one per main section (section_01 to section_15).
  static const sectionPalette = <int>[
    0xFFD4537E,
    0xFF378ADD,
    0xFF1D9E75,
    0xFFEF9F27,
    0xFF7F77DD,
    0xFFE24B4A,
    0xFF0F6E56,
    0xFF534AB7,
    0xFF993C1D,
    0xFF185FA5,
    0xFF639922,
    0xFFBA7517,
    0xFF993556,
    0xFF0C447C,
    0xFF3B6D11,
  ];

  /// Position of a main section (section_NN -> NN); 0 when the id has no number.
  static int sectionPosition(Object? id) {
    final match = RegExp(r'section_(\d+)').firstMatch(id?.toString() ?? '');
    return match == null ? 0 : int.parse(match.group(1)!);
  }

  /// A section keeps its saved color when it has one; otherwise it gets its own palette color.
  static Color sectionColor(Map<String, dynamic> section) {
    final saved = color(section['color']);
    if (saved != null) return saved;
    final position = sectionPosition(section['id']);
    return Color(sectionPalette[
        (position <= 0 ? 0 : position - 1) % sectionPalette.length]);
  }

  /// Each main section has its own shape, cycling through five distinct forms.
  static ShapeBorder sectionShape(Map<String, dynamic> section) {
    final position = sectionPosition(section['id']);
    return switch ((position <= 0 ? 0 : position - 1) % 5) {
      0 => const CircleBorder(),
      1 => RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      2 => BeveledRectangleBorder(borderRadius: BorderRadius.circular(10)),
      3 => const RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
              topLeft: Radius.circular(18),
              bottomRight: Radius.circular(18),
              topRight: Radius.circular(4),
              bottomLeft: Radius.circular(4))),
      _ => RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    };
  }

  static const presets = <String, String>{
    'بنفسجي': '7952E8',
    'أزرق': '3155D9',
    'زمردي': '008E78',
    'برتقالي': 'D76B19',
    'وردي': 'C13B81',
    'تركوازي': '087E8B',
  };
}
