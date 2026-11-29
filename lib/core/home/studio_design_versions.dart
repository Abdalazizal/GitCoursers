import 'dart:convert';
import 'home_dynamic_cards.dart';
import 'studio_card_media.dart';

/// Explicit, bounded and persistent snapshots of design-only settings.
/// A snapshot is NOT a server audit record or an automatic backup of courses.
/// Its purpose is deterministic local rollback, including the design's cards.
class StudioDesignVersions {
  static const maxVersions = 5;
  static const maxOneBytes = 2600000;
  static const maxAllBytes = 6200000;
  static const designKeys = <String>{
    'layoutCards',
    'layoutProfiles',
    'layoutDensity',
    'layoutColumns',
    'layoutGap',
    'cardIcons',
    'cardTitles',
    'cardStyles',
    'cardCorners',
    'cardWidth',
    'cardScale',
    'cardColors',
    'cardMinHeights',
    'cardGradients',
    'cardShadows',
    'cardTextColors',
    'cardIconColors',
    'cardBorderColors',
    'cardGradientEnds',
    'cardGradientAngles',
    'cardOpacity',
    'cardVisibilityRules',
    'cardContextRules',
    'customCardContent',
    'customCardKinds',
    'dynamicCards',
    'studioCanvasLayouts',
    'savedLayouts',
  };

  static Map<String, dynamic> extract(Map<String, dynamic> preferences) =>
      jsonDecode(jsonEncode(<String, dynamic>{
        for (final key in designKeys)
          if (preferences.containsKey(key)) key: preferences[key],
      })) as Map<String, dynamic>;

  static int _size(Object value) => utf8.encode(jsonEncode(value)).length;

  /// Reject unknown and unbounded stored versions instead of loading them.
  static List<Map<String, dynamic>> normalize(Object? raw) {
    if (raw is! List) return [];
    final versions = <Map<String, dynamic>>[];
    final ids = <String>{};
    var total = 0;
    for (final item in raw) {
      if (versions.length >= maxVersions || item is! Map) continue;
      final id = item['id'];
      final name = item['name'];
      final created = item['createdAt'];
      final data = item['design'];
      if (id is! String ||
          !RegExp(r'^sv_[0-9]{1,18}$').hasMatch(id) ||
          !ids.add(id) ||
          name is! String ||
          name.trim().isEmpty ||
          name.length > 48 ||
          name.contains(RegExp(r'[\x00-\x1F]')) ||
          created is! String ||
          created.length > 40 ||
          DateTime.tryParse(created) == null ||
          data is! Map ||
          data.isEmpty ||
          data.keys.any((k) => k is! String || !designKeys.contains(k)) ||
          (data.containsKey('dynamicCards') &&
              !StudioCardMedia.withinBudget(data['dynamicCards']))) {
        continue;
      }
      try {
        final size = _size(item);
        if (size > maxOneBytes || total + size > maxAllBytes) continue;
        final copy = jsonDecode(jsonEncode(item)) as Map<String, dynamic>;
        versions.add(copy);
        total += size;
      } catch (_) {
        continue;
      }
    }
    return versions;
  }

  /// Failure is atomic and explicit: never evict a user's saved version.
  static List<Map<String, dynamic>> capture(Object? raw,
      Map<String, dynamic> preferences, String label, DateTime now) {
    final old = normalize(raw);
    final name = label.trim();
    if (name.isEmpty ||
        name.length > 48 ||
        name.contains(RegExp(r'[\x00-\x1F]'))) {
      throw const FormatException('اسم النسخة يجب أن يكون من 1 إلى 48 حرفًا.');
    }
    if (old.length >= maxVersions) {
      throw const FormatException('وصلت إلى خمس نسخ؛ احذف نسخة بعد مراجعتها.');
    }
    final design = extract(preferences);
    if (design.isEmpty ||
        !StudioCardMedia.withinBudget(design['dynamicCards'])) {
      throw const FormatException('التصميم أو الصور غير صالحة للحفظ.');
    }
    var serial = now.microsecondsSinceEpoch;
    while (old.any((e) => e['id'] == 'sv_$serial')) {
      serial++;
    }
    final entry = <String, dynamic>{
      'id': 'sv_$serial',
      'name': name,
      'createdAt': now.toIso8601String(),
      'design': design
    };
    if (_size(entry) > maxOneBytes || _size([...old, entry]) > maxAllBytes) {
      throw const FormatException('نسخ التصميم تتجاوز السعة المحلية الآمنة.');
    }
    return [...old, entry];
  }

  static List<Map<String, dynamic>> remove(Object? raw, String id) => [
        for (final item in normalize(raw))
          if (item['id'] != id) item
      ];

  /// Restore only allowlisted design fields. Keep study data and snapshots.
  /// The caller should show a diff and require confirmation before saving.
  static Map<String, dynamic> restore(
      Object? raw, String id, Map<String, dynamic> current) {
    final match = normalize(raw).where((e) => e['id'] == id).toList();
    if (match.length != 1) {
      throw const FormatException('النسخة غير موجودة أو تالفة.');
    }
    final design = match.single['design'] as Map;
    return {...current, ...extract(Map<String, dynamic>.from(design))};
  }

  /// Metadata only: never disclose content, image bytes or private notes.
  static Map<String, dynamic> comparison(
      Object? raw, String id, Map<String, dynamic> current) {
    final version = normalize(raw).where((e) => e['id'] == id).toList();
    if (version.length != 1) throw const FormatException('النسخة غير متاحة.');
    final saved = version.single['design'] as Map;
    final changed = <String>[];
    for (final key in designKeys) {
      if (jsonEncode(saved[key]) != jsonEncode(current[key])) changed.add(key);
    }
    return <String, dynamic>{
      'changedKeys': changed,
      'changedSections': changed.length,
      'currentCards':
          HomeDynamicCards.normalize(current['dynamicCards']).length,
      'savedCards': HomeDynamicCards.normalize(saved['dynamicCards']).length,
      'currentGroups': HomeDynamicCards.groups(current['dynamicCards']).length,
      'savedGroups': HomeDynamicCards.groups(saved['dynamicCards']).length,
    };
  }
}
