/// Deterministic, offline-first absolute grid positions for the student card
/// studio. This engine is pure Dart: it never executes configuration as code.
/// Every viewport is independent; invalid, duplicate and overlapping stored
/// rectangles are repaired by deterministic first-fit placement.
class StudioFreeCanvas {
  static const devices = <String, int>{'phone': 4, 'tablet': 8, 'desktop': 12};
  static const rowPixels = 76.0;
  static const maxRows = 1536;

  static int columns(String device) => devices[device] ?? 4;

  static int _int(Object? value, int fallback, int low, int high) =>
      value is int && value >= low && value <= high ? value : fallback;

  static Map<String, dynamic> normalize(Object? raw) {
    final input = raw is Map ? raw : const {};
    return {
      for (final device in devices.keys)
        device: _normalizeDevice(input[device], device)
    };
  }

  static Map<String, dynamic> _normalizeDevice(Object? raw, String device) {
    final input = raw is Map ? raw : const {};
    final columns = StudioFreeCanvas.columns(device);
    final original = input['tiles'] is Map ? input['tiles'] as Map : const {};
    final tiles = <String, dynamic>{};
    for (final entry in original.entries) {
      if (tiles.length >= 128) break;
      if (entry.key is! String ||
          !RegExp(r'^dc_[0-9]{1,12}$').hasMatch(entry.key) ||
          entry.value is! Map) {
        continue;
      }
      final value = entry.value as Map;
      final x = _int(value['x'], -1, 0, columns - 1);
      final y = _int(value['y'], -1, 0, maxRows - 1);
      final w = _int(value['w'], -1, 1, columns);
      final h = _int(value['h'], -1, 2, 12);
      if (x < 0 ||
          y < 0 ||
          w < 0 ||
          h < 0 ||
          x + w > columns ||
          y + h > maxRows) {
        continue;
      }
      tiles[entry.key as String] = {'x': x, 'y': y, 'w': w, 'h': h};
    }
    return <String, dynamic>{
      'enabled': input['enabled'] == true,
      'tiles': tiles
    };
  }

  static bool enabled(Object? raw, String device) =>
      (normalize(raw)[device] as Map)['enabled'] == true;

  static bool _overlaps(Map<String, int> a, Map<String, int> b) =>
      a['x']! < b['x']! + b['w']! &&
      b['x']! < a['x']! + a['w']! &&
      a['y']! < b['y']! + b['h']! &&
      b['y']! < a['y']! + a['h']!;

  static Map<String, int>? _rect(Object? raw, int cols) {
    if (raw is! Map) return null;
    final x = raw['x'], y = raw['y'], w = raw['w'], h = raw['h'];
    if (x is! int ||
        y is! int ||
        w is! int ||
        h is! int ||
        x < 0 ||
        y < 0 ||
        w < 1 ||
        h < 2 ||
        w > cols ||
        h > 12 ||
        x + w > cols ||
        y + h > maxRows) {
      return null;
    }
    return {'x': x, 'y': y, 'w': w, 'h': h};
  }

  static int _defaultWidth(Map<String, dynamic> card, String device, int cols) {
    if (device == 'phone') return cols;
    final span = device == 'tablet' ? card['tabletSpan'] : card['desktopSpan'];
    final units = span is int && span >= 1 && span <= 6 ? span : 6;
    return ((units * cols) / 6).ceil().clamp(1, cols).toInt();
  }

  /// Complete collision-free layout, including invisible cards, to prevent
  /// cards jumping when visibility or schedule changes.
  static Map<String, Map<String, int>> resolved(
      Object? cards, Object? raw, String device) {
    final cols = columns(device);
    final entries = cards is List ? cards.whereType<Map>().toList() : <Map>[];
    final view = normalize(raw)[device] as Map;
    final stored = view['tiles'] as Map;
    final occupied = <String, Map<String, int>>{};
    final pending = <Map>[];
    // Reserve locked anchors first. An earlier editable tile must never
    // displace a later locked tile during collision repair.
    final bounded = entries.take(128).toList();
    for (final card in [
      ...bounded.where((c) => c['locked'] == true),
      ...bounded.where((c) => c['locked'] != true),
    ]) {
      final id = card['id'];
      if (id is! String || occupied.containsKey(id)) continue;
      final rect = _rect(stored[id], cols);
      if (rect != null &&
          !occupied.values.any((other) => _overlaps(rect, other))) {
        occupied[id] = rect;
      } else {
        pending.add(card);
      }
    }
    for (final card in pending) {
      final id = card['id'];
      if (id is! String) continue;
      final w = _defaultWidth(Map<String, dynamic>.from(card), device, cols);
      final desiredHeight = card['${device}MinHeight'] ?? card['minHeight'];
      final h = desiredHeight is num
          ? (desiredHeight / rowPixels).ceil().clamp(2, 12).toInt()
          : 2;
      bool placed = false;
      for (var y = 0; y <= maxRows - h && !placed; y++) {
        for (var x = 0; x <= cols - w; x++) {
          final candidate = {'x': x, 'y': y, 'w': w, 'h': h};
          if (!occupied.values.any((other) => _overlaps(candidate, other))) {
            occupied[id] = candidate;
            placed = true;
            break;
          }
        }
      }
    }
    return occupied;
  }

  static Map<String, dynamic> toggle(Object? raw, String device, bool value) {
    final next = normalize(raw);
    if (!devices.containsKey(device)) return next;
    final view = Map<String, dynamic>.from(next[device] as Map);
    view['enabled'] = value;
    next[device] = view;
    return next;
  }

  /// Atomic move/resize. A rejected action returns a map equal to the input.
  /// Locked cards cannot be moved OR resized; no other card may be displaced.
  static Map<String, dynamic> change(
      Object? raw, Object? cards, String device, String id,
      {int dx = 0, int dy = 0, int dw = 0, int dh = 0}) {
    final next = normalize(raw);
    if (!devices.containsKey(device)) return next;
    final entries = cards is List ? cards.whereType<Map>().toList() : <Map>[];
    final card = entries.where((c) => c['id'] == id).toList();
    if (card.length != 1 || card.single['locked'] == true) return next;
    final positions = resolved(entries, next, device);
    final before = positions[id];
    if (before == null) return next;
    final cols = columns(device);
    final candidate = {
      'x': before['x']! + dx,
      'y': before['y']! + dy,
      'w': before['w']! + dw,
      'h': before['h']! + dh
    };
    if (_rect(candidate, cols) == null ||
        positions.entries.any(
            (entry) => entry.key != id && _overlaps(candidate, entry.value))) {
      return next;
    }
    positions[id] = candidate;
    final view = Map<String, dynamic>.from(next[device] as Map);
    view['tiles'] = <String, dynamic>{
      for (final item in positions.entries)
        item.key: Map<String, int>.from(item.value)
    };
    next[device] = view;
    return next;
  }

  /// Preview a move/resize without writing settings; the same collision and
  /// lock rules as [change] apply. Useful for a drag affordance and tests.
  static bool canChange(Object? raw, Object? cards, String device, String id,
      {int dx = 0, int dy = 0, int dw = 0, int dh = 0}) {
    if (dx == 0 && dy == 0 && dw == 0 && dh == 0) return false;
    final before = normalize(raw);
    final after =
        change(raw, cards, device, id, dx: dx, dy: dy, dw: dw, dh: dh);
    final left = (before[device] as Map?)?['tiles'];
    final right = (after[device] as Map?)?['tiles'];
    if (left is! Map || right is! Map) return false;
    // A successful operation materializes all resolved positions; the
    // candidate must actually have changed, not merely another repair.
    final original = resolved(cards, before, device)[id];
    final updated = resolved(cards, after, device)[id];
    if (original == null || updated == null) return false;
    for (final key in const ['x', 'y', 'w', 'h']) {
      if (original[key] != updated[key]) return true;
    }
    return false;
  }

  static Map<String, dynamic> reset(Object? raw, String device) {
    final next = normalize(raw);
    if (!devices.containsKey(device)) return next;
    next[device] = {
      'enabled': (next[device] as Map)['enabled'] == true,
      'tiles': <String, dynamic>{}
    };
    return next;
  }
}
