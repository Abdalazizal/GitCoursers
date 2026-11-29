import 'dart:convert';

import 'studio_design_transfer.dart';
import 'studio_design_versions.dart';

/// Three-way, design-only merge. No learning records or media bytes can enter
/// this engine. Conflicts are returned for human review, never overwritten.
/// A baseline is saved only after a successful confirmed cloud operation.
class StudioDesignMerge {
  const StudioDesignMerge(
      {required this.settings,
      required this.conflicts,
      required this.localChanges,
      required this.remoteChanges});
  final Map<String, dynamic> settings;

  /// Metadata paths only, never private texts or card contents.
  final List<String> conflicts;
  final int localChanges;
  final int remoteChanges;
  bool get safeToApply => conflicts.isEmpty;
}

class StudioDesignSync {
  static const maxBaselineBytes = 680000;
  static const _missing = _Absent();

  static Map<String, dynamic>? anchor(Object? raw) {
    if (raw is! Map ||
        raw.length != 3 ||
        raw['revision'] is! int ||
        raw['ownerUid'] is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{1,128}$')
            .hasMatch(raw['ownerUid'] as String) ||
        (raw['revision'] as int) < 0 ||
        (raw['revision'] as int) >= 1000000000 ||
        raw['design'] is! String ||
        utf8.encode(raw['design'] as String).length > maxBaselineBytes) {
      return null;
    }
    try {
      final settings = StudioDesignTransfer.decode(raw['design'] as String);
      if (settings.isEmpty) return null;
      return {
        'revision': raw['revision'],
        'design': raw['design'],
        'ownerUid': raw['ownerUid']
      };
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic> saveAnchor(
      int revision, String encryptedSourceJson,
      {required String ownerUid}) {
    final value = anchor({
      'revision': revision,
      'design': encryptedSourceJson,
      'ownerUid': ownerUid
    });
    if (value == null) throw const FormatException('مرجع المزامنة غير صالح.');
    return value;
  }

  static Object? _stable(Object? value) {
    if (value is Map) {
      final keys = value.keys.whereType<String>().toList()..sort();
      if (keys.length != value.length) {
        throw const FormatException('مفاتيح تصميم غير صالحة.');
      }
      return <String, dynamic>{
        for (final key in keys) key: _stable(value[key])
      };
    }
    if (value is List) return value.map(_stable).toList();
    return value;
  }

  static bool _eq(Object? a, Object? b) =>
      identical(a, b) ||
      (a is num && b is num && a == b) ||
      (a is! _Absent &&
          b is! _Absent &&
          jsonEncode(_stable(a)) == jsonEncode(_stable(b)));

  static Object? _get(Map map, String key) =>
      map.containsKey(key) ? map[key] : _missing;

  static Object? _select(Object? base, Object? local, Object? remote,
      String path, List<String> conflicts) {
    if (_eq(local, remote)) return local;
    if (_eq(local, base)) return remote;
    if (_eq(remote, base)) return local;
    conflicts.add(path);
    return base; // never used for an unsafe apply
  }

  static Map<String, Object?> _cards(Object? raw) {
    if (raw is _Absent) return {};
    if (raw is! List) throw const FormatException('بطاقات غير صالحة للمزامنة.');
    final cards = <String, Object?>{};
    for (final card in raw) {
      if (card is! Map ||
          card['id'] is! String ||
          !RegExp(r'^dc_[0-9]{1,12}$').hasMatch(card['id'] as String) ||
          cards.containsKey(card['id'])) {
        throw const FormatException('معرفات البطاقات غير صالحة أو مكررة.');
      }
      cards[card['id'] as String] = card;
    }
    return cards;
  }

  static List<String> _order(Object? raw) => _cards(raw).keys.toList();

  /// Merge independent cards by ID. Concurrent edits to the same card or
  /// contradictory reorderings are reported, not silently chosen. The remote
  /// payload must already have passed StudioDesignTransfer.decode().
  static Object? _mergeCards(
      Object? base, Object? local, Object? remote, List<String> conflicts) {
    if (_eq(local, remote)) return local;
    if (_eq(local, base)) return remote;
    if (_eq(remote, base)) return local;
    final before = _cards(base);
    final left = _cards(local);
    final right = _cards(remote);
    final merged = <String, Object?>{};
    for (final id in {...before.keys, ...left.keys, ...right.keys}) {
      final selected = _select(
          before.containsKey(id) ? before[id] : _missing,
          left.containsKey(id) ? left[id] : _missing,
          right.containsKey(id) ? right[id] : _missing,
          'dynamicCards/$id',
          conflicts);
      if (selected is! _Absent) merged[id] = selected;
    }
    final baseOrder = _order(base);
    final leftOrder = _order(local);
    final rightOrder = _order(remote);
    // Compare only common IDs: independent card addition must not count as
    // a reorder. If both reorder common cards differently, require review.
    List<String> commonOrder(List<String> order, Set<String> common) =>
        order.where(common.contains).toList();
    final common = before.keys
        .toSet()
        .intersection(left.keys.toSet())
        .intersection(right.keys.toSet());
    final bo = commonOrder(baseOrder, common);
    final lo = commonOrder(leftOrder, common);
    final ro = commonOrder(rightOrder, common);
    final selectedOrder = _select(bo, lo, ro, 'dynamicCards/order', conflicts);
    final preferred = selectedOrder is List ? selectedOrder.cast<String>() : bo;
    // Existing relative order first, then new IDs from both sides.
    final mergedOrder = <String>[
      ...preferred,
      ...leftOrder,
      ...rightOrder,
    ].where(merged.containsKey).toSet().toList();
    return mergedOrder.map((id) => merged[id]).toList();
  }

  static StudioDesignMerge merge(
      {required Map<String, dynamic> baseline,
      required Map<String, dynamic> local,
      required Map<String, dynamic> remote}) {
    for (final source in [baseline, local, remote]) {
      if (source.keys
          .any((k) => !StudioDesignVersions.designKeys.contains(k))) {
        throw const FormatException('بيانات خارج نطاق التصميم في المزامنة.');
      }
    }
    final conflicts = <String>[];
    final combined = <String, dynamic>{};
    var localChanges = 0;
    var remoteChanges = 0;
    for (final key in StudioDesignVersions.designKeys.toList()..sort()) {
      final b = _get(baseline, key);
      final l = _get(local, key);
      final r = _get(remote, key);
      if (!_eq(l, b)) localChanges++;
      if (!_eq(r, b)) remoteChanges++;
      final chosen = key == 'dynamicCards'
          ? _mergeCards(b, l, r, conflicts)
          : _select(b, l, r, key, conflicts);
      if (chosen is! _Absent) combined[key] = chosen;
    }
    if (conflicts.isEmpty && combined.isNotEmpty) {
      // The canonical design import is the final integrity/shape boundary.
      final encoded = StudioDesignTransfer.encode(combined);
      StudioDesignTransfer.decode(encoded);
    }
    return StudioDesignMerge(
        settings: combined,
        conflicts: conflicts,
        localChanges: localChanges,
        remoteChanges: remoteChanges);
  }
}

class _Absent {
  const _Absent();
}
