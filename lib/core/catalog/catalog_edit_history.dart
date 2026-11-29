import 'dart:convert';
import '../storage/local_store.dart';
import 'section_repository.dart';

/// Device-local catalog undo/redo. Catalog and history commit atomically.
/// No educational content collections are touched.
class CatalogEditHistory {
  CatalogEditHistory(this.store);
  final LocalStore store;
  static const key = 'catalog_edit_history_v6205';
  static const limit = 12;
  List<Map<String, dynamic>> _decode(String? raw) {
    if (raw == null) return [];
    final records = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    for (final entry in records) {
      if (entry['before'] is! String ||
          entry['after'] is! String ||
          entry['undone'] is! bool ||
          entry['at'] is! String) {
        throw const FormatException('سجل تعديلات الأقسام غير صالح');
      }
    }
    return records;
  }

  List<Map<String, dynamic>> _catalog(String raw) {
    final rows = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    final issues = SectionRepository.check(rows);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return rows;
  }

  bool canUndo(String? current) {
    final active = _decode(store.read(key)).where((e) => e['undone'] == false);
    return active.isNotEmpty && active.last['after'] == current;
  }

  bool canRedo(String? current) {
    final undone = _decode(store.read(key)).where((e) => e['undone'] == true);
    return undone.isNotEmpty && undone.first['before'] == current;
  }

  Future<void> save(List<Map<String, dynamic>> rows, String? expected) async {
    final raw = store.read(key);
    final after = jsonEncode(rows);
    _catalog(after);
    if (expected == null) throw StateError('أعد تحميل الفهرس أولًا');
    _catalog(expected);
    if (store.read(SectionRepository.key) != expected) {
      throw StateError('تغير الفهرس؛ أعد التحميل');
    }
    if (after == expected) return;
    final history = _decode(raw).where((e) => e['undone'] == false).toList();
    if (history.isNotEmpty && history.last['after'] != expected) {
      history.clear();
    }
    history.add({
      'before': expected,
      'after': after,
      'undone': false,
      'at': DateTime.now().toUtc().toIso8601String()
    });
    if (history.length > limit) history.removeRange(0, history.length - limit);
    await _commit(after, history, expected, raw);
  }

  Future<void> move(String? expected, {required bool redo}) async {
    final raw = store.read(key);
    final history = _decode(raw);
    final index = redo
        ? history.indexWhere((e) => e['undone'] == true)
        : history.lastIndexWhere((e) => e['undone'] == false);
    if (index < 0 || history[index][redo ? 'before' : 'after'] != expected) {
      throw StateError('تغير الفهرس؛ أعد التحميل قبل الاستعادة');
    }
    final entry = history[index];
    final target = entry[redo ? 'after' : 'before'] as String;
    _catalog(target);
    entry['undone'] = !redo;
    await _commit(target, history, expected, raw);
  }

  Future<void> _commit(String catalog, List<Map<String, dynamic>> history,
          String? expected, String? historyRaw) =>
      store.writeCatalogHistory(
          catalog: catalog,
          history: jsonEncode(history),
          expectedCatalog: expected,
          expectedHistory: historyRaw);
}
