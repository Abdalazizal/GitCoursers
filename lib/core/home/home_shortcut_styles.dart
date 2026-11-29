/// Labels and colours for the home shortcuts. Stored only as presentation
/// choices; a shortcut's target and its permissions are never changed here.
class HomeShortcutStyles {
  static const colors = <String>[
    'default',
    'red',
    'orange',
    'green',
    'blue',
    'purple'
  ];
  static const maxLabelLength = 20;
  static const icons = <String>[
    'default',
    'star',
    'bolt',
    'book',
    'task',
    'chart',
    'search',
    'flag'
  ];

  /// Keeps only known shortcut IDs with a valid colour and a label of 1 to 20 characters.
  static Map<String, Map<String, String>> normalize(
      Object? raw, Set<String> knownIds) {
    if (raw is! Map) return {};
    final result = <String, Map<String, String>>{};
    raw.forEach((key, value) {
      if (key is! String || !knownIds.contains(key) || value is! Map) return;
      final label = value['label'];
      final color = value['color'];
      final entry = <String, String>{};
      if (label is String) {
        final clean = label.trim();
        if (clean.isNotEmpty && clean.length <= maxLabelLength) {
          entry['label'] = clean;
        }
      }
      if (color is String && colors.contains(color) && color != 'default') {
        entry['color'] = color;
      }
      final icon = value['icon'];
      if (icon is String && icons.contains(icon) && icon != 'default') {
        entry['icon'] = icon;
      }
      if (entry.isNotEmpty) result[key] = entry;
    });
    return result;
  }

  /// Returns the new styles with one shortcut changed. Throws for an unknown ID, a bad label or colour.
  static Map<String, Map<String, String>> withStyle(
      Map<String, Map<String, String>> styles, String id, Set<String> knownIds,
      {String? label, String? color, String? icon}) {
    if (!knownIds.contains(id)) throw const FormatException('اختصار غير معروف');
    final next = {
      for (final e in styles.entries) e.key: Map<String, String>.from(e.value)
    };
    final entry = <String, String>{};
    final clean = label?.trim() ?? '';
    if (clean.length > maxLabelLength) {
      throw const FormatException('الاسم أطول من 20 حرفاً');
    }
    if (clean.isNotEmpty) entry['label'] = clean;
    if (color != null && color != 'default') {
      if (!colors.contains(color)) throw const FormatException('لون غير مدعوم');
      entry['color'] = color;
    }
    if (icon != null && icon != 'default') {
      if (!icons.contains(icon)) {
        throw const FormatException('أيقونة غير مدعومة');
      }
      entry['icon'] = icon;
    }
    if (entry.isEmpty) {
      next.remove(id);
    } else {
      next[id] = entry;
    }
    return next;
  }

  /// The label to show: the custom label when set, otherwise the default name.
  static String displayName(
      String id, Map<String, Map<String, String>> styles, String fallback) {
    final label = styles[id]?['label'];
    return label == null || label.isEmpty ? fallback : label;
  }
}
