import 'dart:convert';

import 'academy_curriculum.dart';

/// Per-section display settings for the academy studio. Each curriculum type
/// (field, discipline, track, ...) keeps its own sort, state filter, archive
/// visibility, item expansion and density. Stored locally; invalid values
/// fall back to defaults so one bad field never blocks the studio.
class StudioSectionPrefs {
  const StudioSectionPrefs({
    this.sort = 'order',
    this.state = 'all',
    this.showArchived = false,
    this.expandItems = false,
    this.density = 'comfortable',
  });

  static const defaults = StudioSectionPrefs();
  static const densities = <String, String>{
    'comfortable': 'مريح',
    'compact': 'مضغوط',
  };

  final String sort;
  final String state;
  final bool showArchived;
  final bool expandItems;
  final String density;

  StudioSectionPrefs copyWith(
          {String? sort,
          String? state,
          bool? showArchived,
          bool? expandItems,
          String? density}) =>
      StudioSectionPrefs(
        sort: sort ?? this.sort,
        state: state ?? this.state,
        showArchived: showArchived ?? this.showArchived,
        expandItems: expandItems ?? this.expandItems,
        density: density ?? this.density,
      );

  /// Returns the same settings with every unknown value replaced by its default.
  StudioSectionPrefs get normalized => StudioSectionPrefs(
        sort: AcademyCurriculum.sortModes.containsKey(sort)
            ? sort
            : defaults.sort,
        state: state == 'all' || AcademyCurriculum.states.contains(state)
            ? state
            : defaults.state,
        showArchived: showArchived,
        expandItems: expandItems,
        density: densities.containsKey(density) ? density : defaults.density,
      );

  Map<String, dynamic> toJson() => {
        'sort': sort,
        'state': state,
        'showArchived': showArchived,
        'expandItems': expandItems,
        'density': density,
      };

  static StudioSectionPrefs fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    return StudioSectionPrefs(
      sort: raw['sort'] is String ? raw['sort'] as String : defaults.sort,
      state: raw['state'] is String ? raw['state'] as String : defaults.state,
      showArchived: raw['showArchived'] == true,
      expandItems: raw['expandItems'] == true,
      density: raw['density'] is String
          ? raw['density'] as String
          : defaults.density,
    ).normalized;
  }

  @override
  bool operator ==(Object other) =>
      other is StudioSectionPrefs &&
      other.sort == sort &&
      other.state == state &&
      other.showArchived == showArchived &&
      other.expandItems == expandItems &&
      other.density == density;

  @override
  int get hashCode =>
      Object.hash(sort, state, showArchived, expandItems, density);
}

/// Reads and writes the per-section map. Only known curriculum types are kept.
class StudioSectionPrefsStore {
  const StudioSectionPrefsStore._();
  static const key = 'academy_studio_section_prefs_v1';

  static Map<String, StudioSectionPrefs> decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return {};
    final Object? data;
    try {
      data = jsonDecode(raw);
    } catch (_) {
      return {};
    }
    if (data is! Map) return {};
    return {
      for (final type in AcademyCurriculum.types)
        if (data.containsKey(type))
          type: StudioSectionPrefs.fromJson(data[type]),
    };
  }

  static String encode(Map<String, StudioSectionPrefs> prefs) {
    final out = <String, dynamic>{};
    for (final type in AcademyCurriculum.types) {
      final value = prefs[type];
      if (value != null) out[type] = value.normalized.toJson();
    }
    return jsonEncode(out);
  }

  /// Settings for [type]; defaults when nothing is stored for it.
  static StudioSectionPrefs forType(
          Map<String, StudioSectionPrefs> prefs, String type) =>
      prefs[type] ?? StudioSectionPrefs.defaults;
}
