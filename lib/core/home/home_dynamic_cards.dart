import 'studio_component_canvas.dart';
import 'studio_card_media.dart';
import 'studio_component_layout.dart';

/// Validated, offline-only user authored cards. No executable content or URLs.
class HomeDynamicCards {
  static const kinds = ['note', 'checklist', 'metric', 'quote'];
  static const maxCards = 128;

  /// Independent persisted positions. Legacy collections keep insertion order.
  static const deviceOrderKeys = <String, String>{
    'phone': 'orderPhone',
    'tablet': 'orderTablet',
    'desktop': 'orderDesktop',
  };
  static const deviceHeightKeys = <String, String>{
    'phone': 'phoneMinHeight',
    'tablet': 'tabletMinHeight',
    'desktop': 'desktopMinHeight',
  };
  static const componentKinds = [
    'text',
    'metric',
    'checklist',
    'quote',
    'divider',
    'progress',
    'badge',
    'live_metric',
    'heading',
    'spacer',
    'bar_chart',
    'action',
    'live_chart',
    'image',
    'cloud_metric',
    'remote_media'
  ];
  static const widths = ['full', 'half', 'third', 'two_thirds'];
  static const cloudSources = [
    'cloud_tasks',
    'cloud_completed',
    'cloud_average_score',
    'cloud_courses'
  ];
  static const dataSources = [
    'tasks_count',
    'results_count',
    'completed_tasks',
    'remaining_tasks',
    'completion_rate',
    'average_score'
  ];
  static const contexts = ['always', 'tasks', 'no_tasks', 'results'];

  /// Short, safe user-defined grouping labels. Never interpreted as code.
  static String normalizeGroup(Object? raw) {
    if (raw is! String) return '';
    final value = raw.trim();
    return value.length <= 32 && !value.contains(RegExp(r'[\x00-\x1F]'))
        ? value
        : '';
  }

  /// Bulk edits preserve locked cards; this is a UX safeguard, not authorization.
  static List<Map<String, dynamic>> updateGroup(Object? raw, String group,
      {String? fromGroup}) {
    final target = normalizeGroup(group);
    return [
      for (final card in normalize(raw))
        if (card['locked'] == true ||
            (fromGroup != null && card['group'] != fromGroup))
          card
        else
          {...card, 'group': target}
    ];
  }

  static List<String> groups(Object? raw) {
    final values = normalize(raw)
        .map((card) => card['group'] as String)
        .where((group) => group.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return values;
  }

  static List<Map<String, dynamic>> components(Object? raw) {
    if (raw is! List) return [];
    final output = <Map<String, dynamic>>[];
    var imageCount = 0;
    for (final item in raw) {
      if (item is! Map ||
          output.length >= 24 ||
          !componentKinds.contains(item['type'])) {
        continue;
      }
      final content = item['content'];
      if (content is! String || content.length > 2000) continue;
      final isImage = item['type'] == 'image';
      final image = isImage ? StudioCardMedia.decode(item['data']) : null;
      if (isImage &&
          (image == null || ++imageCount > StudioCardMedia.maxCardImages)) {
        continue;
      }
      final n = item['value'];
      output.add({
        'type': item['type'],
        'content': content.trim(),
        if (image != null) 'data': item['data'],
        if (item['type'] == 'remote_media' &&
            item['assetId'] is String &&
            RegExp(r'^m_[A-Za-z0-9_-]{22}$')
                .hasMatch(item['assetId'] as String))
          'assetId': item['assetId'],
        'surfaceColor': color(item['surfaceColor'], '#202C46'),
        'surfaceEnabled': item['surfaceEnabled'] == true,
        'borderRadius': item['borderRadius'] is num &&
                (item['borderRadius'] as num).isFinite
            ? (item['borderRadius'] as num).toDouble().clamp(0.0, 28.0)
            : 8.0,
        'value': n is num && n.isFinite ? n.clamp(0, 100).toDouble() : 0.0,
        'source': item['type'] == 'cloud_metric'
            ? (cloudSources.contains(item['source'])
                ? item['source']
                : 'cloud_tasks')
            : (dataSources.contains(item['source'])
                ? item['source']
                : 'tasks_count'),
        'fontScale':
            item['fontScale'] is num && (item['fontScale'] as num).isFinite
                ? (item['fontScale'] as num).toDouble().clamp(0.75, 2.0)
                : 1.0,
        'accentColor': color(item['accentColor'], '#FFFFFF'),
        'customAccent': item['customAccent'] == true,
        'visible': item['visible'] != false,
        'gridSpan': StudioComponentLayout.normalizeSpan(item['gridSpan'])
      });
    }
    return output;
  }

  /// Strictly local chart data. Invalid values are ignored and bars are capped.
  /// Format: one labelled value per line, for example "رياضيات: 75".
  static List<Map<String, dynamic>> chartBars(Object? raw) {
    if (raw is! String) return [];
    final bars = <Map<String, dynamic>>[];
    for (final line in raw.split('\n')) {
      if (bars.length >= 8) break;
      final separator = line.lastIndexOf(':');
      if (separator <= 0) continue;
      final label = line.substring(0, separator).trim();
      final value = double.tryParse(line.substring(separator + 1).trim());
      if (label.isEmpty ||
          label.length > 36 ||
          value == null ||
          !value.isFinite) {
        continue;
      }
      bars.add({'label': label, 'value': value.clamp(0.0, 100.0).toDouble()});
    }
    return bars;
  }

  /// Effective foreground checked against both endpoints of a gradient.
  /// This returns a conservative high-contrast fallback when needed.
  static bool needsContrastCorrection(
      {required double startLuminance,
      required double endLuminance,
      required double foregroundLuminance,
      required bool gradientEnabled}) {
    double ratio(double a, double b) =>
        ((a > b ? a : b) + 0.05) / ((a < b ? a : b) + 0.05);
    return ratio(startLuminance, foregroundLuminance) < 4.5 ||
        (gradientEnabled && ratio(endLuminance, foregroundLuminance) < 4.5);
  }

  static String color(Object? value, String fallback) {
    if (value is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
      return fallback;
    }
    return value.toUpperCase();
  }

  static List<Map<String, dynamic>> starterComponents(String template) {
    switch (template) {
      case 'study':
        return [
          {'type': 'text', 'content': 'خطة المذاكرة', 'value': 0.0},
          {'type': 'checklist', 'content': 'مراجعة الدرس', 'value': 0.0},
          {'type': 'progress', 'content': 'التقدم', 'value': 25.0},
        ];
      case 'performance':
        return [
          {'type': 'metric', 'content': '0', 'value': 0.0},
          {'type': 'divider', 'content': '', 'value': 0.0},
          {'type': 'text', 'content': 'مؤشر قابل للتعديل', 'value': 0.0},
        ];
      case 'live_chart':
        return [
          {'type': 'heading', 'content': 'ملخص نشاط الطالب', 'value': 0.0},
          {
            'type': 'live_chart',
            'content': 'المهام ونتائج الاختبارات',
            'value': 0.0
          },
        ];
      case 'chart':
        return [
          {'type': 'heading', 'content': 'مؤشرات الدراسة', 'value': 0.0},
          {
            'type': 'bar_chart',
            'content': 'الإنجاز: 80\nالمراجعة: 60\nالتدريب: 45',
            'value': 0.0
          },
        ];
      case 'notes':
        return [
          {'type': 'quote', 'content': 'اكتب فكرة أو اقتباسًا', 'value': 0.0},
          {'type': 'text', 'content': 'ملاحظات إضافية', 'value': 0.0},
        ];
      default:
        return [];
    }
  }

  static Map<String, dynamic> normalizeCard(Map value) {
    final height = value['minHeight'];
    return {
      'id': value['id'],
      'title': (value['title'] as String).trim(),
      'body': (value['body'] as String).trim(),
      'kind': value['kind'],
      'visible': value['visible'] != false,
      'favorite': value['favorite'] == true,
      'locked': value['locked'] == true,
      'group': normalizeGroup(value['group']),
      for (final key in deviceOrderKeys.values) key: _rank(value[key]),
      'width': widths.contains(value['width']) ? value['width'] : 'full',
      'tabletSpan': _span(
          value['tabletSpan'],
          widthUnits(
              value['width'] is String ? value['width'] as String : null)),
      'desktopSpan': _span(
          value['desktopSpan'],
          widthUnits(
              value['width'] is String ? value['width'] as String : null)),
      'minHeight': _height(height, 120.0),
      for (final key in deviceHeightKeys.values)
        key: _height(value[key], _height(height, 120.0)),
      'components': components(value['components']),
      'componentLayout':
          StudioComponentLayout.normalizeMode(value['componentLayout']),
      'componentCanvasLayouts':
          StudioComponentCanvas.normalize(value['componentCanvasLayouts']),
      'padding': value['padding'] is num && (value['padding'] as num).isFinite
          ? (value['padding'] as num).toDouble().clamp(0.0, 40.0)
          : 12.0,
      'opacity': value['opacity'] is num && (value['opacity'] as num).isFinite
          ? (value['opacity'] as num).toDouble().clamp(0.2, 1.0)
          : 1.0,
      'alignment': const ['start', 'center', 'end'].contains(value['alignment'])
          ? value['alignment']
          : 'start',
      'gradientEndColor': color(value['gradientEndColor'], '#202C46'),
      'gradientStrength': value['gradientStrength'] is num &&
              (value['gradientStrength'] as num).isFinite
          ? (value['gradientStrength'] as num).toDouble().clamp(0.0, 1.0)
          : 0.0,
      'gradientAngle': value['gradientAngle'] is num &&
              (value['gradientAngle'] as num).isFinite
          ? (value['gradientAngle'] as num).toDouble().clamp(0.0, 360.0)
          : 0.0,
      'cornerRadius': value['cornerRadius'] is num &&
              (value['cornerRadius'] as num).isFinite
          ? (value['cornerRadius'] as num).toDouble().clamp(0.0, 40.0)
          : 16.0,
      'shadowStrength': value['shadowStrength'] is num &&
              (value['shadowStrength'] as num).isFinite
          ? (value['shadowStrength'] as num).toDouble().clamp(0.0, 1.0)
          : 0.0,
      'backgroundColor': color(value['backgroundColor'], '#202C46'),
      'foregroundColor': color(value['foregroundColor'], '#FFFFFF'),
      'context':
          contexts.contains(value['context']) ? value['context'] : 'always',
      'weekdays': normalizeWeekdays(value['weekdays']),
      'startMinute': _minute(value['startMinute']),
      'endMinute': _minute(value['endMinute']),
      'firstDate': _date(value['firstDate']),
      'lastDate': _date(value['lastDate']),
      'autoContrast': value['autoContrast'] != false,
      'startHour': value['startHour'] is int &&
              value['startHour'] >= 0 &&
              value['startHour'] < 24
          ? value['startHour']
          : 0,
      'endHour': value['endHour'] is int &&
              value['endHour'] >= 1 &&
              value['endHour'] <= 24
          ? value['endHour']
          : 24,
    };
  }

  /// A six-column layout that can be independently configured for tablet and desktop.
  /// On narrow screens cards always occupy the full row for legibility.
  static int adaptiveUnits(Map<String, dynamic> card, double availableWidth) {
    if (availableWidth < 600) return 6;
    final fallback = widthUnits(card['width'] as String?);
    return availableWidth < 1024
        ? _span(card['tabletSpan'], fallback)
        : _span(card['desktopSpan'], fallback);
  }

  static double _height(Object? raw, double fallback) =>
      raw is num && raw.isFinite ? raw.clamp(90, 600).toDouble() : fallback;

  /// Responsive minimum height independent of the card's global fallback.
  static double heightForDevice(Map<String, dynamic> card, String device) {
    final fallback = _height(card['minHeight'], 120.0);
    final key = deviceHeightKeys[device];
    return key == null ? fallback : _height(card[key], fallback);
  }

  static int _rank(Object? value) =>
      value is int && value >= 0 && value < maxCards ? value : -1;

  static int _span(Object? value, int fallback) =>
      value is int && value >= 1 && value <= 6 ? value : fallback;

  static int _minute(Object? v) => v is int && v >= 0 && v < 60 ? v : 0;
  static String _date(Object? v) {
    if (v is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) return '';
    final parsed = DateTime.tryParse(v);
    return parsed != null && parsed.toIso8601String().substring(0, 10) == v
        ? v
        : '';
  }

  /// User-entered inclusive windows are rejected rather than silently lost.
  static bool validDateWindow(String first, String last) {
    final a = first.trim();
    final b = last.trim();
    return (a.isEmpty || _date(a) == a) &&
        (b.isEmpty || _date(b) == b) &&
        (a.isEmpty || b.isEmpty || a.compareTo(b) <= 0);
  }

  static bool inDateRange(Map<String, dynamic> card, DateTime now) {
    final day =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final first = _date(card['firstDate']);
    final last = _date(card['lastDate']);
    return (first.isEmpty || day.compareTo(first) >= 0) &&
        (last.isEmpty || day.compareTo(last) <= 0) &&
        (first.isEmpty || last.isEmpty || first.compareTo(last) <= 0);
  }

  static List<int> normalizeWeekdays(Object? raw) {
    if (raw is! List) return [1, 2, 3, 4, 5, 6, 7];
    final days = raw
        .whereType<int>()
        .where((n) => n >= 1 && n <= 7)
        .toSet()
        .toList()
      ..sort();
    return days;
  }

  static bool visibleForContext(
    Map<String, dynamic> card,
    DateTime now, {
    required bool hasTasks,
    required bool hasResults,
  }) {
    if (!visibleNow(card, now)) return false;
    final days = normalizeWeekdays(card['weekdays']);
    // For an overnight schedule, hours after midnight belong to the prior day.
    final start = card['startHour'] as int? ?? 0;
    final end = card['endHour'] as int? ?? 24;
    final startTime = start * 60 + _minute(card['startMinute']);
    final endTime = end * 60 + _minute(card['endMinute']);
    final nowTime = now.hour * 60 + now.minute;
    final weekday = startTime > endTime && nowTime < endTime
        ? now.subtract(const Duration(days: 1)).weekday
        : now.weekday;
    if (!days.contains(weekday)) return false;
    // Overnight windows are assigned to their starting calendar day.
    final effectiveDay =
        weekday == now.weekday ? now : now.subtract(const Duration(days: 1));
    if (!inDateRange(card, effectiveDay)) return false;
    switch (card['context']) {
      case 'tasks':
        return hasTasks;
      case 'no_tasks':
        return !hasTasks;
      case 'results':
        return hasResults;
      default:
        return true;
    }
  }

  static bool visibleNow(Map<String, dynamic> card, DateTime now) {
    if (card['visible'] != true) return false;
    final start = card['startHour'] as int? ?? 0;
    final end = card['endHour'] as int? ?? 24;
    final startTime = start * 60 + _minute(card['startMinute']);
    final endTime = end * 60 + _minute(card['endMinute']);
    final nowTime = now.hour * 60 + now.minute;
    return startTime < endTime
        ? nowTime >= startTime && nowTime < endTime
        : startTime > endTime
            ? nowTime >= startTime || nowTime < endTime
            : true;
  }

  static List<Map<String, dynamic>> normalize(Object? raw) {
    if (raw is! List) return [];
    final result = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final value in raw) {
      if (value is! Map || result.length >= maxCards) continue;
      final id = value['id'];
      final title = value['title'];
      final body = value['body'];
      final kind = value['kind'];
      if (id is! String ||
          !RegExp(r'^dc_[0-9]{1,12}$').hasMatch(id) ||
          seen.contains(id) ||
          title is! String ||
          title.trim().isEmpty ||
          title.length > 55 ||
          body is! String ||
          body.length > 2000 ||
          !kinds.contains(kind)) {
        continue;
      }
      seen.add(id);
      result.add(normalizeCard(value));
    }
    return result;
  }

  /// Only explicitly approved local aggregates are available to authored cards.
  /// Never evaluate arbitrary expressions or load user-provided URLs.
  static String liveMetric(
    Map<String, dynamic> component, {
    required int tasksCount,
    required int resultsCount,
    int completedTasks = 0,
    double averageScore = 0,
  }) {
    switch (component['source']) {
      case 'results_count':
        return resultsCount.clamp(0, 999999).toString();
      case 'completed_tasks':
        return completedTasks.clamp(0, 999999).toString();
      case 'remaining_tasks':
        return (tasksCount - completedTasks).clamp(0, 999999).toString();
      case 'completion_rate':
        return tasksCount <= 0
            ? '0%'
            : '${((completedTasks / tasksCount) * 100).clamp(0, 100).round()}%';
      case 'average_score':
        return '${averageScore.clamp(0, 100).round()}%';
      default:
        return tasksCount.clamp(0, 999999).toString();
    }
  }

  /// Sort by a viewport-specific rank, breaking ties by original collection
  /// index. Invalid/legacy ranks fall back to that index without reordering data.
  static List<Map<String, dynamic>> orderedCards(Object? raw, String device) {
    final cards = normalize(raw);
    final key = deviceOrderKeys[device] ?? deviceOrderKeys['phone']!;
    final indexed = cards.asMap().entries.toList();
    int rank(MapEntry<int, Map<String, dynamic>> entry) {
      final value = entry.value[key];
      return value is int && value >= 0 && value < maxCards ? value : entry.key;
    }

    indexed.sort((a, b) {
      final order = rank(a).compareTo(rank(b));
      return order != 0 ? order : a.key.compareTo(b.key);
    });
    return [for (final entry in indexed) entry.value];
  }

  /// Reorder by drag-and-drop for one device only, without moving locked cards.
  /// [toIndex] is the final list index (adjusted for the removed item).
  /// Locked card positions and all other device orders remain untouched.
  static List<Map<String, dynamic>> reorderForDevice(
      Object? raw, String device, int fromIndex, int toIndex) {
    final original = normalize(raw);
    if (!deviceOrderKeys.containsKey(device)) return original;
    final ordered = orderedCards(original, device);
    if (fromIndex < 0 ||
        fromIndex >= ordered.length ||
        toIndex < 0 ||
        toIndex >= ordered.length ||
        ordered[fromIndex]['locked'] == true ||
        ordered[toIndex]['locked'] == true ||
        fromIndex == toIndex) {
      return original;
    }
    // Move among editable slots, so a locked card does not shift when another
    // card crosses it. The rank is rewritten only for the selected viewport.
    final free = ordered.where((e) => e['locked'] != true).toList();
    final movingId = ordered[fromIndex]['id'];
    final targetId = ordered[toIndex]['id'];
    final sourcePosition = free.indexWhere((e) => e['id'] == movingId);
    final targetPosition = free.indexWhere((e) => e['id'] == targetId);
    if (sourcePosition < 0 || targetPosition < 0) return original;
    free.insert(targetPosition, free.removeAt(sourcePosition));
    var nextFree = 0;
    final ranks = <String, int>{};
    for (var index = 0; index < ordered.length; index++) {
      final card =
          ordered[index]['locked'] == true ? ordered[index] : free[nextFree++];
      ranks[card['id'] as String] = index;
    }
    final key = deviceOrderKeys[device]!;
    return [
      for (final card in original) {...card, key: ranks[card['id']]!}
    ];
  }

  /// Scope-aware group actions never silently alter protected cards.
  static List<Map<String, dynamic>> setGroupFavorite(
          Object? raw, String group, bool favorite) =>
      [
        for (final card in normalize(raw))
          if (card['locked'] == true || card['group'] != group)
            card
          else
            {...card, 'favorite': favorite},
      ];

  static List<Map<String, dynamic>> setGroupVisibility(
          Object? raw, String group, bool visible) =>
      [
        for (final card in normalize(raw))
          if (card['locked'] == true || card['group'] != group)
            card
          else
            {...card, 'visible': visible},
      ];

  /// Duplicate through a validated boundary, keeping within maxCards and 55
  /// title characters; the clone is editable and never steals the source ID.
  static List<Map<String, dynamic>> duplicate(Object? raw, String id) {
    final cards = normalize(raw);
    if (cards.length >= maxCards) return cards;
    final index = cards.indexWhere((e) => e['id'] == id);
    if (index < 0 || cards[index]['locked'] == true) return cards;
    final entry = cards[index];
    final title = entry['title'] as String;
    const suffix = ' (نسخة)';
    final trimmed = title.length + suffix.length <= 55
        ? title
        : title.substring(0, 55 - suffix.length);
    cards.insert(index + 1, {
      ...entry,
      'id': nextId(cards),
      'title': '$trimmed$suffix',
      'locked': false
    });
    return normalize(cards);
  }

  /// Atomic, deterministic bulk operations; invalid data is normalized first.
  /// The caller must persist the returned collection through HomeLayoutService.
  static List<Map<String, dynamic>> setAllVisibility(
          Object? raw, bool visible) =>
      [
        for (final card in normalize(raw))
          {
            ...card,
            'visible': card['locked'] == true ? card['visible'] : visible
          },
      ];

  static List<Map<String, dynamic>> applyDevicePreset(
      Object? raw, String preset) {
    final spans = switch (preset) {
      'compact' => [3, 2],
      'balanced' => [3, 3],
      'comfortable' => [6, 6],
      _ => null,
    };
    if (spans == null) return normalize(raw);
    return [
      for (final card in normalize(raw))
        {
          ...card,
          'tabletSpan': card['locked'] == true ? card['tabletSpan'] : spans[0],
          'desktopSpan': card['locked'] == true ? card['desktopSpan'] : spans[1]
        }
    ];
  }

  static List<Map<String, dynamic>> searchCards(
    Object? raw,
    String query, {
    String visibility = 'all',
    String group = 'all',
  }) {
    final needle = query.trim().toLowerCase();
    return normalize(raw).where((card) {
      if (group != 'all' && card['group'] != group) return false;
      if (visibility == 'favorite' && card['favorite'] != true) return false;
      if (visibility == 'locked' && card['locked'] != true) return false;
      if (visibility == 'visible' && card['visible'] != true) return false;
      if (visibility == 'hidden' && card['visible'] == true) return false;
      final parts = components(card['components']);
      final haystack = '${card['title']} ${card['body']} '
              '${parts.map((part) => part['content']).join(' ')}'
          .toLowerCase();
      return haystack.contains(needle);
    }).toList();
  }

  static int widthUnits(String? width) {
    switch (width) {
      case 'third':
        return 1;
      case 'half':
        return 3;
      case 'two_thirds':
        return 4;
      default:
        return 6;
    }
  }

  static String nextId(List<Map<String, dynamic>> cards) {
    final used = cards.map((e) => e['id']).toSet();
    for (var i = 1; i <= 999999; i++) {
      final id = 'dc_$i';
      if (!used.contains(id)) return id;
    }
    throw StateError('Card identifier space exhausted');
  }
}
