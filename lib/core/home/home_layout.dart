/// User-owned arrangement of cards in the first major section. Safe migrations
/// retain known card IDs only and append newly introduced cards by default.
class HomeLayout {
  static const densityModes = <String>[
    'airy',
    'comfortable',
    'balanced',
    'compact',
    'ultra'
  ];
  static const cardStyles = <String>['soft', 'outlined', 'tinted'];

  /// Breakpoints are based on the available content width, not device labels.
  /// Old settings remain the fallback until a user saves a profile explicitly.
  static const viewportIds = <String>['phone', 'tablet', 'desktop'];
  static String viewportForWidth(double width) => width < 600
      ? 'phone'
      : width < 1000
          ? 'tablet'
          : 'desktop';

  static Map<String, dynamic> normalizeProfiles(Object? raw) {
    if (raw is! Map) return <String, dynamic>{};
    final result = <String, dynamic>{};
    for (final id in viewportIds) {
      final entry = raw[id];
      if (entry is! Map) continue;
      final cards = entry['layoutCards'];
      if (cards is! List || cards.any((e) => e is! String)) continue;
      final columns = entry['layoutColumns'];
      final gap = entry['layoutGap'];
      result[id] = <String, dynamic>{
        'layoutCards': normalize(cards),
        'layoutDensity': densityModes.contains(entry['layoutDensity'])
            ? entry['layoutDensity']
            : 'comfortable',
        'layoutColumns':
            columns is int && columns >= 0 && columns <= 4 ? columns : 0,
        'layoutGap':
            gap is num && gap >= 4 && gap <= 30 ? gap.toDouble() : 12.0,
      };
    }
    return result;
  }

  /// A profile overrides only presentation data. Never touch lesson/task data.
  static Map<String, dynamic> forWidth(
      Map<String, dynamic> prefs, double width) {
    final profiles = normalizeProfiles(prefs['layoutProfiles']);
    final selected = profiles[viewportForWidth(width)];
    return selected is Map
        ? {...prefs, ...Map<String, dynamic>.from(selected)}
        : prefs;
  }

  static String densityName(String name) =>
      const {
        'airy': 'مريح واسع',
        'comfortable': 'مريح',
        'balanced': 'متوازن',
        'compact': 'مدمج',
        'ultra': 'فائق الكثافة',
      }[name] ??
      'مريح';
  static const customIds = <String>[
    'custom_1',
    'custom_2',
    'custom_3',
    'custom_4'
  ];
  static const ids = <String>[
    'welcome',
    'recommendation',
    'summary',
    'today',
    'focus',
    'alerts',
    'progress',
    'calendar',
    'activity',
    'shortcuts',
    'smart_day',
    'goals',
    'resume',
    'quick_actions',
    'health',
    'custom_1',
    'custom_2',
    'custom_3',
    'custom_4',
  ];
  static const labels = <String, String>{
    'welcome': 'الترحيب والمعلومات السياقية',
    'recommendation': 'بماذا أبدأ الآن؟',
    'summary': 'مؤشرات الإنجاز',
    'today': 'مهام اليوم',
    'focus': 'جلسات التركيز الفعلية',
    'alerts': 'التذكيرات القادمة',
    'progress': 'تقدم الدروس',
    'calendar': 'الجلسات القادمة',
    'activity': 'آخر الإنجازات',
    'shortcuts': 'الاختصارات',
    'smart_day': 'يومي الدراسي الذكي',
    'goals': 'أهدافي التعليمية',
    'resume': 'الاستكمال من نقطة التوقف',
    'quick_actions': 'الإجراءات السريعة',
    'health': 'صحة البيانات',
    'custom_1': 'بطاقة مخصصة ١',
    'custom_2': 'بطاقة مخصصة ٢',
    'custom_3': 'بطاقة مخصصة ٣',
    'custom_4': 'بطاقة مخصصة ٤',
  };
  static const presets = <String, List<String>>{
    'متوازن': ids,
    'دراسة مركزة': [
      'welcome',
      'recommendation',
      'today',
      'focus',
      'alerts',
      'progress',
      'summary',
      'calendar',
      'activity',
      'shortcuts'
    ],
    'تحليلات': [
      'welcome',
      'summary',
      'progress',
      'activity',
      'focus',
      'today',
      'recommendation',
      'calendar',
      'alerts',
      'shortcuts'
    ],
    'خفيف': ['welcome', 'smart_day', 'recommendation', 'quick_actions'],
    'مراجعة الاختبارات': [
      'welcome',
      'today',
      'recommendation',
      'focus',
      'progress',
      'goals',
      'alerts',
      'calendar',
      'shortcuts'
    ],
    'إدارة الوقت': [
      'welcome',
      'smart_day',
      'today',
      'calendar',
      'focus',
      'alerts',
      'quick_actions',
      'shortcuts'
    ],
    'إنجازاتي': [
      'welcome',
      'summary',
      'progress',
      'goals',
      'activity',
      'resume',
      'recommendation'
    ],
    'مسار الطالب': [
      'welcome',
      'smart_day',
      'goals',
      'resume',
      'recommendation',
      'today',
      'focus',
      'progress',
      'shortcuts'
    ],
  };

  /// Restorable user layouts. Only recognized card IDs and safe styling
  /// values are retained, so imported presets cannot inject arbitrary UI.
  static Map<String, dynamic> normalizeSavedLayouts(Object? raw) {
    if (raw is! Map) return {};
    final result = <String, dynamic>{};
    for (final entry in raw.entries) {
      final name = entry.key;
      if (name is! String ||
          name.trim().isEmpty ||
          name.length > 40 ||
          entry.value is! Map ||
          result.length >= 8) {
        continue;
      }
      final data = entry.value as Map;
      final gradients =
          data['cardGradients'] is Map ? data['cardGradients'] as Map : {};
      final shadows =
          data['cardShadows'] is Map ? data['cardShadows'] as Map : {};
      final palette =
          data['cardColors'] is Map ? data['cardColors'] as Map : {};
      final widths = data['cardWidth'] is Map ? data['cardWidth'] as Map : {};
      final scales = data['cardScale'] is Map ? data['cardScale'] as Map : {};
      final icons = data['cardIcons'] is Map ? data['cardIcons'] as Map : {};
      final titles = data['cardTitles'] is Map ? data['cardTitles'] as Map : {};
      final styles = data['cardStyles'] is Map ? data['cardStyles'] as Map : {};
      final corners =
          data['cardCorners'] is Map ? data['cardCorners'] as Map : {};
      result[name] = <String, dynamic>{
        'layoutCards': normalize(data['layoutCards']),
        'layoutProfiles': normalizeProfiles(data['layoutProfiles']),
        'layoutDensity': densityModes.contains(data['layoutDensity'])
            ? data['layoutDensity']
            : 'comfortable',
        'layoutColumns': data['layoutColumns'] is int &&
                (data['layoutColumns'] as int) >= 0 &&
                (data['layoutColumns'] as int) <= 4
            ? data['layoutColumns']
            : 0,
        'layoutGap': data['layoutGap'] is num &&
                (data['layoutGap'] as num) >= 4 &&
                (data['layoutGap'] as num) <= 30
            ? (data['layoutGap'] as num).toDouble()
            : 12.0,
        'cardTextColors': {
          for (final e in (data['cardTextColors'] is Map
              ? (data['cardTextColors'] as Map).entries
              : const <MapEntry<dynamic, dynamic>>[]))
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is String &&
                RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(e.value as String))
              (e.key as String): (e.value as String).toUpperCase()
        },
        'cardIconColors': {
          for (final e in (data['cardIconColors'] is Map
              ? (data['cardIconColors'] as Map).entries
              : const <MapEntry<dynamic, dynamic>>[]))
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is String &&
                RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(e.value as String))
              (e.key as String): (e.value as String).toUpperCase()
        },
        'cardBorderColors': {
          for (final e in (data['cardBorderColors'] is Map
              ? (data['cardBorderColors'] as Map).entries
              : const <MapEntry<dynamic, dynamic>>[]))
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is String &&
                RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(e.value as String))
              (e.key as String): (e.value as String).toUpperCase()
        },
        'cardGradientEnds': {
          for (final e in (data['cardGradientEnds'] is Map
              ? (data['cardGradientEnds'] as Map).entries
              : const <MapEntry<dynamic, dynamic>>[]))
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is String &&
                RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(e.value as String))
              (e.key as String): (e.value as String).toUpperCase()
        },
        'cardOpacity': {
          for (final e in (data['cardOpacity'] is Map
              ? (data['cardOpacity'] as Map).entries
              : const <MapEntry<dynamic, dynamic>>[]))
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is num &&
                (e.value as num) >= 0.2 &&
                (e.value as num) <= 1)
              (e.key as String): (e.value as num).toDouble()
        },
        'cardGradientAngles': {
          for (final e in (data['cardGradientAngles'] is Map
              ? (data['cardGradientAngles'] as Map).entries
              : const <MapEntry<dynamic, dynamic>>[]))
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is num &&
                (e.value as num) >= 0 &&
                (e.value as num) <= 360)
              (e.key as String): (e.value as num).toDouble()
        },
        'cardGradients': {
          for (final e in gradients.entries)
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is num &&
                (e.value as num) >= 0 &&
                (e.value as num) <= 1)
              (e.key as String): (e.value as num).toDouble()
        },
        'cardShadows': {
          for (final e in shadows.entries)
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is num &&
                (e.value as num) >= 0 &&
                (e.value as num) <= 1)
              (e.key as String): (e.value as num).toDouble()
        },
        'cardColors': {
          for (final color in palette.entries)
            if (color.key is String &&
                ids.contains(color.key) &&
                color.value is String &&
                RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(color.value as String))
              (color.key as String): (color.value as String).toUpperCase()
        },
        'cardWidth': {
          for (final width in widths.entries)
            if (width.key is String &&
                ids.contains(width.key) &&
                ['full', 'half'].contains(width.value))
              (width.key as String): width.value as String
        },
        'cardIcons': {
          for (final e in icons.entries)
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is String &&
                RegExp(r'^[a-z_]{2,32}$').hasMatch(e.value as String))
              (e.key as String): e.value as String
        },
        'cardTitles': {
          for (final e in titles.entries)
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is String &&
                (e.value as String).trim().isNotEmpty &&
                (e.value as String).length <= 55)
              (e.key as String): (e.value as String).trim()
        },
        'cardStyles': {
          for (final e in styles.entries)
            if (e.key is String &&
                ids.contains(e.key) &&
                cardStyles.contains(e.value))
              (e.key as String): e.value as String
        },
        'cardCorners': {
          for (final e in corners.entries)
            if (e.key is String &&
                ids.contains(e.key) &&
                e.value is num &&
                (e.value as num) >= 6 &&
                (e.value as num) <= 40)
              (e.key as String): (e.value as num).toDouble()
        },
        'cardScale': {
          for (final scale in scales.entries)
            if (scale.key is String &&
                ids.contains(scale.key) &&
                scale.value is num &&
                (scale.value as num) >= .85 &&
                (scale.value as num) <= 1.3)
              (scale.key as String): (scale.value as num).toDouble()
        },
      };
    }
    return result;
  }

  static Map<String, dynamic> snapshot(Map<String, dynamic> prefs) => {
        'layoutCards': normalize(prefs['layoutCards']),
        'layoutProfiles': normalizeProfiles(prefs['layoutProfiles']),
        'layoutDensity': densityModes.contains(prefs['layoutDensity'])
            ? prefs['layoutDensity']
            : 'comfortable',
        'layoutColumns': prefs['layoutColumns'] ?? 0,
        'layoutGap': prefs['layoutGap'] ?? 12.0,
        'cardIcons':
            Map<String, dynamic>.from(prefs['cardIcons'] as Map? ?? {}),
        'cardTitles':
            Map<String, dynamic>.from(prefs['cardTitles'] as Map? ?? {}),
        'cardStyles':
            Map<String, dynamic>.from(prefs['cardStyles'] as Map? ?? {}),
        'cardCorners':
            Map<String, dynamic>.from(prefs['cardCorners'] as Map? ?? {}),
        'cardColors':
            Map<String, dynamic>.from(prefs['cardColors'] as Map? ?? {}),
        'cardTextColors':
            Map<String, dynamic>.from(prefs['cardTextColors'] as Map? ?? {}),
        'cardIconColors':
            Map<String, dynamic>.from(prefs['cardIconColors'] as Map? ?? {}),
        'cardBorderColors':
            Map<String, dynamic>.from(prefs['cardBorderColors'] as Map? ?? {}),
        'cardGradientEnds':
            Map<String, dynamic>.from(prefs['cardGradientEnds'] as Map? ?? {}),
        'cardOpacity':
            Map<String, dynamic>.from(prefs['cardOpacity'] as Map? ?? {}),
        'cardGradientAngles': Map<String, dynamic>.from(
            prefs['cardGradientAngles'] as Map? ?? {}),
        'cardGradients':
            Map<String, dynamic>.from(prefs['cardGradients'] as Map? ?? {}),
        'cardShadows':
            Map<String, dynamic>.from(prefs['cardShadows'] as Map? ?? {}),
        'cardWidth':
            Map<String, dynamic>.from(prefs['cardWidth'] as Map? ?? {}),
        'cardScale':
            Map<String, dynamic>.from(prefs['cardScale'] as Map? ?? {}),
      };

  static List<String> normalize(Object? raw) {
    if (raw is! List) return [...ids.where((id) => !customIds.contains(id))];
    final seen = <String>{};
    return [
      for (final element in raw)
        if (element is String && ids.contains(element) && seen.add(element))
          element
    ];
  }

  static List<String> setVisible(
      List<String> current, String id, bool visible) {
    if (!ids.contains(id)) throw const FormatException('Unknown card');
    final next = normalize(current)..remove(id);
    if (visible) next.add(id);
    return next;
  }

  /// Flutter onReorderItem passes an already-adjusted destination index.
  /// Keep the legacy reorder method below for callers with onReorder semantics.
  static List<String> reorderAdjusted(List<String> current, int from, int to) {
    final next = normalize(current);
    if (from < 0 || from >= next.length || to < 0 || to >= next.length) {
      throw RangeError('Invalid adjusted card position');
    }
    next.insert(to, next.removeAt(from));
    return next;
  }

  /// Number of columns for the available width. Raw 0 means automatic: about
  /// one column per 260 logical pixels, capped at 4. Explicit values are clamped.
  static int columnsForWidth(double available, int raw) {
    if (raw > 0) return raw.clamp(1, 4);
    final auto = (available / 260).floor();
    return auto.clamp(1, 4);
  }

  /// Keeps only recognized card IDs with a valid width mode ("full" or "half").
  static Map<String, String> normalizeCardWidths(Object? raw) {
    if (raw is! Map) return {};
    return {
      for (final e in raw.entries)
        if (e.key is String &&
            ids.contains(e.key) &&
            (e.value == 'full' || e.value == 'half'))
          (e.key as String): e.value as String,
    };
  }

  /// Width in logical pixels for one card. "full" spans the row; "half" takes
  /// one half of the row when there are at least two columns; otherwise a
  /// single grid column is used.
  static double widthForCard(String id, double available, int columns,
      double gap, Map<String, String> widths) {
    final mode = widths[id];
    if (mode == 'full' || columns <= 1) return available;
    final unit = (available - gap * (columns - 1)) / columns;
    if (mode == 'half') return (available - gap) / 2;
    return unit;
  }

  static List<String> reorder(List<String> current, int from, int to) {
    final next = normalize(current);
    if (from < 0 || from >= next.length || to < 0 || to > next.length) {
      throw RangeError('Invalid card position');
    }
    if (to > from) to--;
    next.insert(to, next.removeAt(from));
    return next;
  }
}
