import 'dart:convert';
import 'home_shortcut_profiles.dart';
import 'home_shortcut_styles.dart';

/// Versioned, data-only shortcut export. No code, URLs, permissions or credentials.
class HomeShortcutTransfer {
  static const version = 1;
  static const maxBytes = 65536;

  static String export(
          {required Object? shortcuts,
          required Object? styles,
          required Object? profiles,
          required Set<String> known}) =>
      const JsonEncoder.withIndent('  ').convert({
        'format': 'smart_horizons_shortcuts',
        'version': version,
        'shortcuts': HomeShortcutProfiles.cleanIds(shortcuts, known),
        'styles': HomeShortcutStyles.normalize(styles, known),
        'profiles': HomeShortcutProfiles.normalize(profiles, known),
      });

  static Map<String, dynamic> parse(String source, Set<String> known) {
    if (utf8.encode(source).length > maxBytes) {
      throw const FormatException('ملف الاختصارات أكبر من الحجم المسموح');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('بيانات JSON غير صحيحة');
    }
    if (decoded is! Map ||
        decoded['format'] != 'smart_horizons_shortcuts' ||
        decoded['version'] != version ||
        decoded['shortcuts'] is! List ||
        decoded['styles'] is! Map ||
        decoded['profiles'] is! Map) {
      throw const FormatException('صيغة الاختصارات غير مدعومة');
    }
    return {
      'shortcuts': HomeShortcutProfiles.cleanIds(decoded['shortcuts'], known),
      'shortcutStyles': HomeShortcutStyles.normalize(decoded['styles'], known),
      'shortcutProfiles':
          HomeShortcutProfiles.normalize(decoded['profiles'], known),
    };
  }
}
