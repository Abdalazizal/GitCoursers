import 'dart:convert';
import 'home_shortcut_profiles.dart';
import 'home_shortcut_styles.dart';
import 'home_shortcut_automation.dart';
import 'home_shortcut_transfer.dart';

/// Data-only shortcut policies: no arbitrary commands, code, or network calls.
class HomeShortcutAdvanced {
  static const layouts = ['list', 'grid2', 'grid3'];
  static const sizes = ['small', 'medium', 'large'];
  static String layout(Object? value) =>
      layouts.contains(value) ? value as String : 'list';
  static String size(Object? value) =>
      sizes.contains(value) ? value as String : 'medium';

  static List<Map<String, dynamic>> usage(Object? raw, Set<String> known) {
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .take(2000)
        .map((r) => <String, dynamic>{
              'id': r['id'],
              'at': r['at'],
            })
        .where((r) =>
            r['id'] is String &&
            known.contains(r['id']) &&
            r['at'] is String &&
            DateTime.tryParse(r['at'] as String) != null)
        .toList();
  }

  static List<Map<String, dynamic>> record(
      Object? raw, String id, DateTime at, Set<String> known) {
    final entries = usage(raw, known);
    if (!known.contains(id)) return entries;
    entries.add({'id': id, 'at': at.toIso8601String()});
    return entries.length > 2000
        ? entries.sublist(entries.length - 2000)
        : entries;
  }

  static Map<String, int> counts(Object? raw, Set<String> known) {
    final result = <String, int>{};
    for (final event in usage(raw, known)) {
      final id = event['id'] as String;
      result[id] = (result[id] ?? 0) + 1;
    }
    return result;
  }

  /// Rules have explicit weekday, minute-of-day interval and context; all optional.
  static List<Map<String, dynamic>> rules(Object? raw, Set<String> known) {
    if (raw is! List) return [];
    final result = <Map<String, dynamic>>[];
    for (final r in raw.whereType<Map>()) {
      if (result.length >= 40) break;
      final id = r['id'];
      final day = r['weekday'];
      final from = r['from'];
      final to = r['to'];
      final context = r['context'];
      if (id is! String ||
          !known.contains(id) ||
          day is! int ||
          day < 0 ||
          day > 7 ||
          from is! int ||
          to is! int ||
          from < 0 ||
          to > 1440 ||
          from >= to ||
          !['any', 'study', 'exams', 'urgent', 'automatic'].contains(context)) {
        continue;
      }
      result.add({
        'id': id,
        'weekday': day,
        'from': from,
        'to': to,
        'context': context
      });
    }
    return result;
  }

  static List<String> active(
      {required Object? raw,
      required DateTime now,
      required String context,
      required Set<String> known}) {
    final minute = now.hour * 60 + now.minute;
    return rules(raw, known)
        .where((r) =>
            (r['weekday'] == 0 || r['weekday'] == now.weekday) &&
            minute >= (r['from'] as int) &&
            minute < (r['to'] as int) &&
            (r['context'] == 'any' ||
                r['context'] == context ||
                context == 'automatic' && r['context'] == 'automatic'))
        .map((r) => r['id'] as String)
        .toSet()
        .toList();
  }

  /// A workflow is an ordered list of known navigation actions, max 6 steps.
  static Map<String, List<String>> workflows(Object? raw, Set<String> known) {
    if (raw is! Map) return {};
    final result = <String, List<String>>{};
    for (final entry in raw.entries) {
      if (result.length >= 12) break;
      if (entry.key is! String ||
          (entry.key as String).trim().isEmpty ||
          (entry.key as String).length > 32 ||
          entry.value is! List) {
        continue;
      }
      final actions = (entry.value as List).whereType<String>().toList();
      if (actions.isEmpty ||
          actions.length > 6 ||
          actions.any((a) => !known.contains(a))) {
        continue;
      }
      result[entry.key as String] = actions;
    }
    return result;
  }

  /// V2 is the single canonical portable backup. Private usage events are excluded.
  static String backup(
      {required Map<String, dynamic> settings, required Set<String> known}) {
    final payload = <String, dynamic>{
      'format': 'smart_horizons_shortcuts_advanced', 'version': 2,
      'shortcuts': HomeShortcutProfiles.cleanIds(settings['shortcuts'], known),
      'styles': HomeShortcutStyles.normalize(settings['shortcutStyles'], known),
      'profiles':
          HomeShortcutProfiles.normalize(settings['shortcutProfiles'], known),
      'rules': rules(settings['shortcutRules'], known),
      'workflows': workflows(settings['shortcutWorkflows'], known),
      'layout': layout(settings['shortcutLayout']),
      'size': size(settings['shortcutSize']),
      'context': HomeShortcutAutomation.context(settings['shortcutContext']),
      'density': HomeShortcutAutomation.density(settings['shortcutDensity']),
      // Tracking consent is device-local and never imported from a backup.
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Map<String, dynamic> restore(String source, Set<String> known) {
    if (utf8.encode(source).length > 65536) {
      throw const FormatException('حجم النسخة الاحتياطية كبير');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } catch (_) {
      throw const FormatException('JSON غير صالح');
    }
    // Read old V5.43 clipboard backups without losing their styles/profiles.
    // Missing modern fields are left unchanged by the caller's settings merge.
    if (decoded is Map && decoded['format'] == 'smart_horizons_shortcuts') {
      return HomeShortcutTransfer.parse(source, known);
    }
    if (decoded is! Map ||
        decoded['format'] != 'smart_horizons_shortcuts_advanced' ||
        (decoded['version'] != 1 && decoded['version'] != 2) ||
        decoded['shortcuts'] is! List ||
        decoded['rules'] is! List ||
        decoded['workflows'] is! Map) {
      throw const FormatException('تنسيق النسخة غير مدعوم');
    }
    final v2 = decoded['version'] == 2;
    if (v2 && (decoded['styles'] is! Map || decoded['profiles'] is! Map)) {
      throw const FormatException(
          'النسخة غير مكتملة: ملفات الاختصارات أو أنماطها مفقودة');
    }
    return {
      'shortcuts': HomeShortcutProfiles.cleanIds(decoded['shortcuts'], known),
      if (v2)
        'shortcutStyles':
            HomeShortcutStyles.normalize(decoded['styles'], known),
      if (v2)
        'shortcutProfiles':
            HomeShortcutProfiles.normalize(decoded['profiles'], known),
      'shortcutRules': rules(decoded['rules'], known),
      'shortcutWorkflows': workflows(decoded['workflows'], known),
      'shortcutLayout': layout(decoded['layout']),
      'shortcutSize': size(decoded['size']),
      if (v2)
        'shortcutContext': HomeShortcutAutomation.context(decoded['context']),
      if (v2)
        'shortcutDensity': HomeShortcutAutomation.density(decoded['density']),
    };
  }
}
