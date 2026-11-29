/// Independent component-level spatial canvas, expressed in 1/1000 of card width.
/// Unlike the parent card-grid, rectangles can move at one-unit precision.
/// It is purely a layout engine: it never evaluates user-authored code.
class StudioComponentCanvas {
  static const devices = <String>['phone', 'tablet', 'desktop'];
  static const width = 1000;
  static const maxY = 8000;
  static const maxComponents = 24;
  static const minWidth = 180;
  static const minHeight = 110;

  static Map<String, int>? _rect(Object? raw) {
    if (raw is! Map) return null;
    final x = raw['x'], y = raw['y'], w = raw['w'], h = raw['h'];
    if (x is! int ||
        y is! int ||
        w is! int ||
        h is! int ||
        x < 0 ||
        y < 0 ||
        w < minWidth ||
        h < minHeight ||
        x + w > width ||
        y + h > maxY) {
      return null;
    }
    return {'x': x, 'y': y, 'w': w, 'h': h};
  }

  static bool _overlap(Map<String, int> a, Map<String, int> b) =>
      a['x']! < b['x']! + b['w']! &&
      b['x']! < a['x']! + a['w']! &&
      a['y']! < b['y']! + b['h']! &&
      b['y']! < a['y']! + a['h']!;

  static Map<String, dynamic> normalize(Object? raw) {
    final input = raw is Map ? raw : const {};
    final output = <String, dynamic>{};
    for (final device in devices) {
      final value = input[device] is Map ? input[device] as Map : const {};
      final stored = value['rects'] is Map ? value['rects'] as Map : const {};
      final rects = <String, dynamic>{};
      for (final item in stored.entries) {
        if (rects.length >= maxComponents) break;
        final id = int.tryParse(item.key.toString());
        final rect = _rect(item.value);
        if (id == null ||
            id < 0 ||
            id >= maxComponents ||
            id.toString() != item.key ||
            rect == null) {
          continue;
        }
        rects[id.toString()] = rect;
      }
      output[device] = <String, dynamic>{
        'enabled': value['enabled'] == true,
        'rects': rects
      };
    }
    return output;
  }

  /// Validate an imported wire representation *before* lossy normalization.
  static bool valid(Object? raw, int count) {
    if (raw is! Map ||
        raw.keys.any((k) => k is! String || !devices.contains(k))) {
      return false;
    }
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is! Map ||
          value.keys.any((k) => k != 'enabled' && k != 'rects') ||
          value['enabled'] != null && value['enabled'] is! bool) {
        return false;
      }
      final rects = value['rects'];
      if (rects == null) continue;
      if (rects is! Map || rects.length > maxComponents) return false;
      for (final rect in rects.entries) {
        final index = int.tryParse(rect.key.toString());
        if (index == null ||
            index < 0 ||
            index >= count ||
            index.toString() != rect.key ||
            _rect(rect.value) == null) {
          return false;
        }
      }
    }
    return true;
  }

  static bool enabled(Object? raw, String device) =>
      devices.contains(device) &&
      (normalize(raw)[device] as Map)['enabled'] == true;

  /// Resolve in stable component order. Invalid/colliding positions are never
  /// retained; all 24 components get a deterministic fallback without overlap.
  static Map<int, Map<String, int>> resolved(
      int count, Object? raw, String device) {
    final safeCount = count.clamp(0, maxComponents).toInt();
    final view =
        normalize(raw)[devices.contains(device) ? device : 'phone'] as Map;
    final saved = view['rects'] as Map;
    final result = <int, Map<String, int>>{};
    for (var index = 0; index < safeCount; index++) {
      final rect = _rect(saved['$index']);
      if (rect != null && !result.values.any((r) => _overlap(r, rect))) {
        result[index] = rect;
      }
    }
    final isPhone = device == 'phone';
    final w = isPhone ? 1000 : 480;
    final h = isPhone ? 160 : 180;
    for (var index = 0; index < safeCount; index++) {
      if (result.containsKey(index)) continue;
      bool placed = false;
      for (var y = 0; y + h <= maxY && !placed; y += h + 20) {
        for (var x = 0; x + w <= width; x += w + 20) {
          final trial = {'x': x, 'y': y, 'w': w, 'h': h};
          if (!result.values.any((r) => _overlap(r, trial))) {
            result[index] = trial;
            placed = true;
            break;
          }
        }
      }
      if (!placed) throw StateError('مساحة المكونات غير كافية');
    }
    return result;
  }

  static int bottom(int count, Object? raw, String device) {
    final positions = resolved(count, raw, device);
    var maxBottom = 0;
    for (final rect in positions.values) {
      final end = rect['y']! + rect['h']!;
      if (end > maxBottom) maxBottom = end;
    }
    return maxBottom;
  }

  static Map<String, dynamic> toggle(Object? raw, String device, bool enabled) {
    final next = normalize(raw);
    if (!devices.contains(device)) return next;
    final view = Map<String, dynamic>.from(next[device] as Map);
    view['enabled'] = enabled;
    next[device] = view;
    return next;
  }

  /// Reject rather than displace an adjacent component. No partial save.
  static Map<String, dynamic> change(
      Object? raw, int count, String device, int index,
      {int dx = 0, int dy = 0, int dw = 0, int dh = 0, bool locked = false}) {
    final next = normalize(raw);
    if (locked ||
        !devices.contains(device) ||
        index < 0 ||
        index >= count ||
        count > maxComponents) {
      return next;
    }
    final positions = resolved(count, next, device);
    final before = positions[index];
    if (before == null) return next;
    final candidate = <String, int>{
      'x': before['x']! + dx,
      'y': before['y']! + dy,
      'w': before['w']! + dw,
      'h': before['h']! + dh
    };
    if (_rect(candidate) == null ||
        positions.entries
            .any((e) => e.key != index && _overlap(e.value, candidate))) {
      return next;
    }
    positions[index] = candidate;
    final view = Map<String, dynamic>.from(next[device] as Map);
    view['rects'] = <String, dynamic>{
      for (final entry in positions.entries) '${entry.key}': entry.value
    };
    next[device] = view;
    return next;
  }

  /// Repack every component while preserving its dimensions. It is explicitly
  /// requested in the editor; no automatic movement of locked card content.
  /// The packing order is deterministic and cannot cause a collision.
  static Map<String, dynamic> pack(Object? raw, int count, String device,
      {bool locked = false}) {
    final next = normalize(raw);
    if (locked ||
        !devices.contains(device) ||
        count < 0 ||
        count > maxComponents) {
      return next;
    }
    final original = resolved(count, next, device);
    final placed = <int, Map<String, int>>{};
    for (var index = 0; index < count; index++) {
      final rect = original[index]!;
      final w = rect['w']!, h = rect['h']!;
      bool found = false;
      for (var y = 0; y + h <= maxY && !found; y += 20) {
        for (var x = 0; x + w <= width; x += 20) {
          final candidate = <String, int>{'x': x, 'y': y, 'w': w, 'h': h};
          if (!placed.values.any((existing) => _overlap(existing, candidate))) {
            placed[index] = candidate;
            found = true;
            break;
          }
        }
      }
      if (!found) throw StateError('لا توجد مساحة كافية لتنظيم جميع المكونات');
    }
    final view = Map<String, dynamic>.from(next[device] as Map);
    view['rects'] = <String, dynamic>{
      for (final entry in placed.entries) '${entry.key}': entry.value
    };
    next[device] = view;
    return next;
  }

  /// Snap only origins to a 20/1000 grid. Preserve dimensions, boundaries,
  /// locked cards and any geometry that would overlap after snapping.
  static Map<String, dynamic> snap(Object? raw, int count, String device,
      {bool locked = false}) {
    final next = normalize(raw);
    if (locked ||
        !devices.contains(device) ||
        count < 0 ||
        count > maxComponents) {
      return next;
    }
    final positions = resolved(count, next, device);
    for (var index = 0; index < count; index++) {
      final before = positions[index]!;
      final x = ((before['x']! / 20).round() * 20)
          .clamp(0, width - before['w']!)
          .toInt();
      final y = ((before['y']! / 20).round() * 20)
          .clamp(0, maxY - before['h']!)
          .toInt();
      final candidate = <String, int>{...before, 'x': x, 'y': y};
      if (!positions.entries.any(
          (other) => other.key != index && _overlap(other.value, candidate))) {
        positions[index] = candidate;
      }
    }
    final view = Map<String, dynamic>.from(next[device] as Map);
    view['rects'] = <String, dynamic>{
      for (final entry in positions.entries) '${entry.key}': entry.value
    };
    next[device] = view;
    return next;
  }

  /// Removing or reordering components resets *only* coordinate caches. This
  /// prevents an old index from being silently assigned to the wrong content.
  static Map<String, dynamic> clearCoordinates(Object? raw) {
    final next = normalize(raw);
    for (final device in devices) {
      final view = Map<String, dynamic>.from(next[device] as Map);
      view['rects'] = <String, dynamic>{};
      next[device] = view;
    }
    return next;
  }
}
