import 'home_shortcut_styles.dart';

/// Offline shortcut workspaces. Only known destinations can be restored.
/// Profiles never grant permissions or alter the underlying destination.
class HomeShortcutProfiles {
  static const maxProfiles = 8;
  static const maxNameLength = 32;
  static const presets = <String, List<String>>{
    'study': ['learning', 'open_lesson', 'summary', 'books', 'resume', 'focus'],
    'planning': ['day', 'planner', 'add_task', 'alerts', 'goals', 'coach'],
    'analysis': ['dashboard', 'assessments', 'doctor', 'search', 'workspace'],
  };

  static List<String> cleanIds(Object? raw, Set<String> known) {
    if (raw is! List) return <String>[];
    final result = <String>[];
    for (final id in raw) {
      if (id is String && known.contains(id) && !result.contains(id)) {
        result.add(id);
      }
    }
    return result;
  }

  static Map<String, Map<String, dynamic>> normalize(
      Object? raw, Set<String> known) {
    if (raw is! Map) return {};
    final result = <String, Map<String, dynamic>>{};
    for (final entry in raw.entries) {
      if (result.length >= maxProfiles) break;
      final name = entry.key;
      final value = entry.value;
      if (name is! String ||
          value is! Map ||
          name.trim().isEmpty ||
          name.trim().length > maxNameLength) {
        continue;
      }
      result[name.trim()] = <String, dynamic>{
        'shortcuts': cleanIds(value['shortcuts'], known),
        'styles': HomeShortcutStyles.normalize(value['styles'], known),
      };
    }
    return result;
  }

  static Map<String, Map<String, dynamic>> save(Object? existing, String name,
      Object? shortcuts, Object? styles, Set<String> known) {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > maxNameLength) {
      throw const FormatException('اسم الملف يجب أن يكون من 1 إلى 32 حرفاً');
    }
    final profiles = normalize(existing, known);
    if (!profiles.containsKey(clean) && profiles.length >= maxProfiles) {
      throw const FormatException('الحد الأقصى ثمانية ملفات');
    }
    profiles[clean] = {
      'shortcuts': cleanIds(shortcuts, known),
      'styles': HomeShortcutStyles.normalize(styles, known),
    };
    return profiles;
  }
}
