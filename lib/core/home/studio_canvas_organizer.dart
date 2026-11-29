import 'home_dynamic_cards.dart';
import 'studio_free_canvas.dart';

/// Repack editable cards for one viewport while preserving locked anchors.
/// No data removal, no modification to the other two viewport layouts.
class StudioCanvasOrganizer {
  static bool _overlaps(Map<String, int> a, Map<String, int> b) =>
      a['x']! < b['x']! + b['w']! &&
      b['x']! < a['x']! + a['w']! &&
      a['y']! < b['y']! + b['h']! &&
      b['y']! < a['y']! + a['h']!;

  static Map<String, dynamic> compact(
      Object? raw, Object? rawCards, String device) {
    final result = StudioFreeCanvas.normalize(raw);
    if (!StudioFreeCanvas.devices.containsKey(device)) {
      throw const FormatException('نوع الجهاز غير مدعوم.');
    }
    final cards = HomeDynamicCards.orderedCards(rawCards, device);
    final existing = StudioFreeCanvas.resolved(cards, result, device);
    final cols = StudioFreeCanvas.columns(device);
    final placements = <String, Map<String, int>>{};
    // Locked cards are positioned first: an editable card must not displace one.
    // Prefer the stored anchor, because resolved() may have shifted a locked
    // rectangle when an earlier editable rectangle overlapped it.
    final stored = (result[device] as Map)['tiles'] as Map;
    for (final card in cards.where((e) => e['locked'] == true)) {
      final id = card['id'] as String;
      final preferred = stored[id];
      Map<String, int>? anchor;
      if (preferred is Map &&
          preferred['x'] is int &&
          preferred['y'] is int &&
          preferred['w'] is int &&
          preferred['h'] is int) {
        final candidate = <String, int>{
          'x': preferred['x'] as int,
          'y': preferred['y'] as int,
          'w': preferred['w'] as int,
          'h': preferred['h'] as int,
        };
        if (!placements.values.any((e) => _overlaps(e, candidate))) {
          anchor = candidate;
        }
      }
      // A conflicting legacy locked anchor cannot be preserved safely;
      // in that case fail explicitly rather than silently moving the lock.
      if (anchor == null && preferred != null) {
        throw const FormatException(
            'مواضع بطاقات مقفلة متعارضة؛ افتح القفل وصحّح التخطيط يدويًا.');
      }
      final resolvedAnchor = anchor ?? existing[id];
      if (resolvedAnchor != null) {
        if (placements.values.any((e) => _overlaps(e, resolvedAnchor))) {
          throw const FormatException('تعارض بين مواضع البطاقات المقفلة.');
        }
        placements[id] = {...resolvedAnchor};
      }
    }
    for (final card in cards.where((e) => e['locked'] != true)) {
      final id = card['id'] as String;
      final previous = existing[id];
      if (previous == null) continue;
      final w = previous['w']!;
      final h = previous['h']!;
      var found = false;
      for (var y = 0; y <= StudioFreeCanvas.maxRows - h && !found; y++) {
        for (var x = 0; x <= cols - w; x++) {
          final target = <String, int>{'x': x, 'y': y, 'w': w, 'h': h};
          if (!placements.values
              .any((position) => _overlaps(position, target))) {
            placements[id] = target;
            found = true;
            break;
          }
        }
      }
      if (!found) {
        throw const FormatException('لا توجد مساحة كافية في التخطيط.');
      }
    }
    final deviceView = Map<String, dynamic>.from(result[device] as Map);
    deviceView['tiles'] = <String, dynamic>{
      for (final entry in placements.entries) entry.key: {...entry.value}
    };
    result[device] = deviceView;
    return result;
  }
}
