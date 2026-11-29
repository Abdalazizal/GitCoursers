import 'dart:convert';

import 'section_records.dart';

/// Unified section control (V6.206 phase 2, axis 3) for the generic section
/// records used by every catalog entry without a dedicated module.
///
/// Pure functions over the stored list: every operation returns a new list and
/// never mutates its input, so the screen can compare-and-set the stored raw
/// value and offer undo/redo safely. Records stay backward compatible: all new
/// fields are optional and older stored lists are read unchanged.
///
/// Fields used (all optional except id/title):
///   id, title, body, extra, tags (comma separated), status (new|active|done),
///   priority (1 high, 2 normal, 3 low), kind, createdAt, updatedAt,
///   archivedAt (archive), deletedAt (trash), pinned (bool), history (list).
abstract final class SectionRecordOps {
  static const statuses = <String>['new', 'active', 'done'];
  static const statusLabels = <String, String>{
    'new': 'جديد',
    'active': 'قيد العمل',
    'done': 'مكتمل',
  };
  static const priorityLabels = <int, String>{
    1: 'عالية',
    2: 'عادية',
    3: 'منخفضة'
  };

  /// Bounded so a single record cannot grow the stored list without limit.
  static const maxHistory = 10;
  static const maxImportRows = 5000;
  static const maxLogEntries = 200;

  // ---------------------------------------------------------------- states --

  static bool isTrashed(Map<String, dynamic> r) =>
      r['deletedAt'] is String && (r['deletedAt'] as String).isNotEmpty;
  static bool isPinned(Map<String, dynamic> r) => r['pinned'] == true;

  /// Visible in normal work: neither archived nor in the trash.
  static bool isLive(Map<String, dynamic> r) =>
      !isTrashed(r) && !SectionRecords.isArchived(r);

  static String viewOf(Map<String, dynamic> r) => isTrashed(r)
      ? 'trash'
      : SectionRecords.isArchived(r)
          ? 'archived'
          : 'active';

  // ------------------------------------------------------------------ tags --

  static final _tagSplit = RegExp(r'[,،;؛\n]');

  /// Tags of a record: split on Arabic/Latin commas and semicolons, trimmed,
  /// de-duplicated (case and diacritics insensitive), order preserved.
  static List<String> tagsOf(Map<String, dynamic> r) {
    final raw = r['tags'];
    final parts = raw is List
        ? raw.map((e) => e.toString())
        : (raw?.toString() ?? '').split(_tagSplit);
    final seen = <String>{};
    final out = <String>[];
    for (final part in parts) {
      final tag = part.trim();
      if (tag.isEmpty || tag.length > 40) continue;
      if (seen.add(SectionRecords.normalized(tag))) out.add(tag);
    }
    return out;
  }

  /// Tag usage among live records, most used first then alphabetical.
  static List<MapEntry<String, int>> tagCounts(
      List<Map<String, dynamic>> records) {
    final counts = <String, int>{};
    final display = <String, String>{};
    for (final r in records.where(isLive)) {
      for (final tag in tagsOf(r)) {
        final key = SectionRecords.normalized(tag);
        display.putIfAbsent(key, () => tag);
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    final list = [
      for (final e in counts.entries) MapEntry(display[e.key]!, e.value)
    ]..sort((a, b) => b.value != a.value
        ? b.value.compareTo(a.value)
        : a.key.compareTo(b.key));
    return list;
  }

  // ------------------------------------------------------------ mutations --

  static List<Map<String, dynamic>> _copy(List<Map<String, dynamic>> rows) =>
      [for (final r in rows) Map<String, dynamic>.from(r)];

  static List<Map<String, dynamic>> _mapIds(List<Map<String, dynamic>> rows,
      Set<String> ids, Map<String, dynamic> Function(Map<String, dynamic>) f) {
    var hit = 0;
    final next = <Map<String, dynamic>>[];
    for (final r in rows) {
      final copy = Map<String, dynamic>.from(r);
      if (ids.contains(r['id']?.toString())) {
        hit++;
        next.add(f(copy));
      } else {
        next.add(copy);
      }
    }
    if (hit == 0) {
      throw const FormatException('لم يعد أي من السجلات المحددة موجودًا.');
    }
    return next;
  }

  /// Moves records to the trash (soft delete). Pinned state is cleared so a
  /// restored record does not reappear at the top unexpectedly.
  static List<Map<String, dynamic>> trash(
          List<Map<String, dynamic>> rows, Set<String> ids, DateTime now) =>
      _mapIds(
          rows,
          ids,
          (r) => {
                ...r,
                'deletedAt': now.toIso8601String(),
                'pinned': false,
                'updatedAt': now.toIso8601String(),
              });

  static List<Map<String, dynamic>> restoreFromTrash(
          List<Map<String, dynamic>> rows, Set<String> ids, DateTime now) =>
      _mapIds(
          rows,
          ids,
          (r) => {
                ...r,
                'deletedAt': null,
                'updatedAt': now.toIso8601String(),
              });

  /// Permanent deletion: only records already in the trash can be purged.
  /// A live or archived record in [ids] is an error, never silently removed.
  static List<Map<String, dynamic>> purge(
      List<Map<String, dynamic>> rows, Set<String> ids) {
    final targets =
        rows.where((r) => ids.contains(r['id']?.toString())).toList();
    if (targets.isEmpty) {
      throw const FormatException('لم يعد أي من السجلات المحددة موجودًا.');
    }
    if (targets.any((r) => !isTrashed(r))) {
      throw const FormatException(
          'الحذف النهائي متاح فقط للسجلات الموجودة في سلة المحذوفات.');
    }
    return [
      for (final r in rows)
        if (!ids.contains(r['id']?.toString())) Map<String, dynamic>.from(r)
    ];
  }

  /// Purges every trashed record (explicit "empty trash").
  static List<Map<String, dynamic>> emptyTrash(
          List<Map<String, dynamic>> rows) =>
      [
        for (final r in rows)
          if (!isTrashed(r)) Map<String, dynamic>.from(r)
      ];

  static List<Map<String, dynamic>> setArchived(List<Map<String, dynamic>> rows,
          Set<String> ids, bool archived, DateTime now) =>
      _mapIds(rows, ids,
          (r) => SectionRecords.setArchived(r, archived: archived, now: now));

  static List<Map<String, dynamic>> setPinned(
          List<Map<String, dynamic>> rows, Set<String> ids, bool pinned) =>
      _mapIds(rows, ids, (r) => {...r, 'pinned': pinned});

  static List<Map<String, dynamic>> setStatus(List<Map<String, dynamic>> rows,
      Set<String> ids, String status, DateTime now) {
    if (!statuses.contains(status)) {
      throw const FormatException('حالة غير معروفة.');
    }
    return _mapIds(
        rows, ids, (r) => _withHistory(r, {...r, 'status': status}, now));
  }

  static List<Map<String, dynamic>> setPriority(List<Map<String, dynamic>> rows,
      Set<String> ids, int priority, DateTime now) {
    if (!priorityLabels.containsKey(priority)) {
      throw const FormatException('أولوية غير معروفة.');
    }
    return _mapIds(
        rows, ids, (r) => _withHistory(r, {...r, 'priority': priority}, now));
  }

  /// Adds tags to the selected records without duplicating existing ones.
  static List<Map<String, dynamic>> addTags(List<Map<String, dynamic>> rows,
      Set<String> ids, String tags, DateTime now) {
    final extra = tagsOf({'tags': tags});
    if (extra.isEmpty) {
      throw const FormatException('أدخل وسمًا واحدًا على الأقل.');
    }
    return _mapIds(rows, ids, (r) {
      final merged = tagsOf({
        'tags': [...tagsOf(r), ...extra]
      });
      return _withHistory(r, {...r, 'tags': merged.join('، ')}, now);
    });
  }

  /// A copy inserted right after the original, with a new id, as a fresh live
  /// record (no history, not pinned, not archived or trashed).
  static List<Map<String, dynamic>> duplicate(
      List<Map<String, dynamic>> rows, String id, String newId, DateTime now) {
    if (rows.any((r) => r['id']?.toString() == newId)) {
      throw const FormatException('معرّف النسخة مستخدم بالفعل.');
    }
    final index = rows.indexWhere((r) => r['id']?.toString() == id);
    if (index < 0) throw const FormatException('السجل غير موجود.');
    final source = rows[index];
    final copy = <String, dynamic>{
      ...source,
      'id': newId,
      'title': 'نسخة من ${source['title'] ?? ''}'.trim(),
      'createdAt': now.toIso8601String(),
      'updatedAt': now.toIso8601String(),
      'pinned': false,
      'archivedAt': null,
      'deletedAt': null,
    }..remove('history');
    return _copy(rows)..insert(index + 1, copy);
  }

  // -------------------------------------------------------------- history --

  static const _versioned = [
    'title',
    'body',
    'extra',
    'tags',
    'status',
    'priority'
  ];

  static Map<String, dynamic> _snapshot(Map<String, dynamic> r) => {
        for (final k in _versioned)
          if (r.containsKey(k)) k: r[k],
        'savedAt': r['updatedAt'],
      };

  static bool _sameContent(Map<String, dynamic> a, Map<String, dynamic> b) =>
      _versioned.every((k) => '${a[k] ?? ''}' == '${b[k] ?? ''}');

  /// Returns [next] stamped with updatedAt; when content changed, the previous
  /// version of [old] is pushed onto a bounded history (newest first).
  static Map<String, dynamic> _withHistory(
      Map<String, dynamic> old, Map<String, dynamic> next, DateTime now) {
    if (_sameContent(old, next)) return next;
    final history = [
      _snapshot(old),
      ...((old['history'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e)),
    ].take(maxHistory).toList();
    return {...next, 'history': history, 'updatedAt': now.toIso8601String()};
  }

  /// Insert a new record (at the top) or replace an existing one by id,
  /// keeping its createdAt, pin/archive/trash state and version history.
  static List<Map<String, dynamic>> upsert(List<Map<String, dynamic>> rows,
      Map<String, dynamic> record, DateTime now) {
    final title = record['title']?.toString().trim() ?? '';
    if (title.isEmpty) throw const FormatException('العنوان مطلوب.');
    if (title.length > 300) {
      throw const FormatException('العنوان أطول من 300 حرف.');
    }
    final id = record['id']?.toString() ?? '';
    if (id.isEmpty) throw const FormatException('معرّف السجل مفقود.');
    final next = _copy(rows);
    final index = next.indexWhere((r) => r['id']?.toString() == id);
    if (index < 0) {
      next.insert(0, {
        ...record,
        'createdAt': record['createdAt'] ?? now.toIso8601String(),
        'updatedAt': now.toIso8601String(),
      });
      return next;
    }
    final old = next[index];
    next[index] = _withHistory(
        old,
        {
          ...old,
          ...record,
          'createdAt': old['createdAt'] ?? record['createdAt'],
        },
        now);
    return next;
  }

  static List<Map<String, dynamic>> historyOf(Map<String, dynamic> r) =>
      ((r['history'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  /// Restores version [versionIndex] (0 = most recent previous version). The
  /// current content is itself kept in history, so restoring is reversible.
  static List<Map<String, dynamic>> restoreVersion(
      List<Map<String, dynamic>> rows,
      String id,
      int versionIndex,
      DateTime now) {
    return _mapIds(rows, {id}, (r) {
      final history = historyOf(r);
      if (versionIndex < 0 || versionIndex >= history.length) {
        throw const FormatException('الإصدار المطلوب غير موجود.');
      }
      final version = history[versionIndex];
      final restored = {...r};
      for (final k in _versioned) {
        if (version.containsKey(k)) restored[k] = version[k];
      }
      return _withHistory(r, restored, now);
    });
  }

  // ---------------------------------------------------------------- query --

  /// Applies a [SectionQuery]: view, statuses, priority, tags, text search,
  /// then pinned records first and the query's ordered sort keys.
  static List<Map<String, dynamic>> query(
      List<Map<String, dynamic>> rows, SectionQuery q) {
    final wantedTags = {for (final t in q.tags) SectionRecords.normalized(t)};
    final out = rows.where((r) {
      if (viewOf(r) != q.view) return false;
      if (q.statuses.isNotEmpty && !q.statuses.contains(r['status'])) {
        return false;
      }
      if (q.priority != null && (r['priority'] ?? 2) != q.priority) {
        return false;
      }
      if (wantedTags.isNotEmpty) {
        final own = {for (final t in tagsOf(r)) SectionRecords.normalized(t)};
        if (!wantedTags.every(own.contains)) return false;
      }
      return SectionRecords.matches(r, q.text);
    }).toList();
    int compareBy(Map<String, dynamic> a, Map<String, dynamic> b, String key) {
      switch (key) {
        case 'title':
          return SectionRecords.normalized('${a['title'] ?? ''}')
              .compareTo(SectionRecords.normalized('${b['title'] ?? ''}'));
        case 'priority':
          return ((a['priority'] as num?) ?? 2)
              .compareTo((b['priority'] as num?) ?? 2);
        case 'status':
          return statuses
              .indexOf('${a['status']}')
              .compareTo(statuses.indexOf('${b['status']}'));
        case 'created':
          return '${a['createdAt'] ?? ''}'.compareTo('${b['createdAt'] ?? ''}');
        default: // 'updated'
          return '${a['updatedAt'] ?? ''}'.compareTo('${b['updatedAt'] ?? ''}');
      }
    }

    // Stable sort: equal records keep their stored (manual) order.
    final indexed = [for (var i = 0; i < out.length; i++) (i, out[i])];
    indexed.sort((x, y) {
      final pin = (isPinned(y.$2) ? 1 : 0) - (isPinned(x.$2) ? 1 : 0);
      if (pin != 0) return pin;
      for (final s in q.sort) {
        final c = compareBy(x.$2, y.$2, s.key);
        if (c != 0) return s.descending ? -c : c;
      }
      return x.$1.compareTo(y.$1);
    });
    return [for (final e in indexed) e.$2];
  }

  /// Moves a record one position within the stored (manual) order.
  static List<Map<String, dynamic>> moveBy(
      List<Map<String, dynamic>> rows, String id, int delta) {
    final next = _copy(rows);
    final from = next.indexWhere((r) => r['id']?.toString() == id);
    if (from < 0) throw const FormatException('السجل غير موجود.');
    final to = (from + delta).clamp(0, next.length - 1);
    if (to == from) return next;
    next.insert(to, next.removeAt(from));
    return next;
  }

  // ------------------------------------------------------------- CSV/JSON --

  static const csvColumns = <String>[
    'id',
    'title',
    'body',
    'extra',
    'tags',
    'status',
    'priority',
    'createdAt',
    'updatedAt',
    'archivedAt',
    'deletedAt',
    'pinned',
  ];

  static String _csvCell(Object? v) {
    final s = v?.toString() ?? '';
    // Neutralise spreadsheet formulas (CSV injection) and quote when needed.
    final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(s) ? "'$s" : s;
    return RegExp(r'[",\r\n]').hasMatch(safe)
        ? '"${safe.replaceAll('"', '""')}"'
        : safe;
  }

  /// RFC 4180 CSV with a UTF-8 BOM so Excel opens Arabic text correctly.
  static String toCsv(List<Map<String, dynamic>> rows) {
    final b = StringBuffer('﻿')
      ..write(csvColumns.join(','))
      ..write('\r\n');
    for (final r in rows) {
      b
        ..write(csvColumns.map((c) => _csvCell(r[c])).join(','))
        ..write('\r\n');
    }
    return b.toString();
  }

  /// Parses RFC 4180 CSV (quoted fields, embedded commas, quotes and line
  /// breaks; CRLF or LF). Returns the rows as lists of cells.
  static List<List<String>> parseCsv(String text) {
    var s = text.startsWith('﻿') ? text.substring(1) : text;
    s = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (quoted) {
        if (ch == '"') {
          if (i + 1 < s.length && s[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(ch);
        }
      } else if (ch == '"' && cell.isEmpty) {
        quoted = true;
      } else if (ch == ',') {
        row.add(cell.toString());
        cell.clear();
      } else if (ch == '\n') {
        row.add(cell.toString());
        cell.clear();
        if (!(row.length == 1 && row.first.isEmpty)) rows.add(row);
        row = <String>[];
      } else {
        cell.write(ch);
      }
    }
    if (quoted) {
      throw const FormatException('ملف CSV غير مكتمل: علامة اقتباس غير مغلقة.');
    }
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }

  /// Imports CSV (with a header row) or a JSON list of records. Rows whose id
  /// matches an existing record update it (keeping history); other rows are
  /// added as new records. Invalid rows are skipped and reported, never
  /// partially written.
  static SectionImportResult import(
      List<Map<String, dynamic>> rows, String text, DateTime now,
      {required String Function(int) newId}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('لا يوجد محتوى للاستيراد.');
    }
    final incoming = <Map<String, dynamic>>[];
    if (trimmed.startsWith('[')) {
      final decoded = jsonDecode(trimmed);
      if (decoded is! List) {
        throw const FormatException('يجب أن يكون JSON قائمة سجلات.');
      }
      for (final e in decoded) {
        incoming.add(e is Map ? Map<String, dynamic>.from(e) : const {});
      }
    } else {
      final table = parseCsv(trimmed);
      if (table.isEmpty) throw const FormatException('ملف CSV فارغ.');
      final header = [for (final h in table.first) h.trim()];
      if (!header.contains('title')) {
        throw const FormatException('يلزم عمود title في السطر الأول.');
      }
      for (final cells in table.skip(1)) {
        incoming.add({
          for (var i = 0; i < header.length && i < cells.length; i++)
            if (header[i].isNotEmpty) header[i]: cells[i],
        });
      }
    }
    if (incoming.length > maxImportRows) {
      throw FormatException('عدد السجلات يتجاوز الحد ($maxImportRows).');
    }
    var next = _copy(rows);
    var added = 0, updated = 0;
    final skipped = <String>[];
    final seen = <String>{};
    for (var i = 0; i < incoming.length; i++) {
      final src = incoming[i];
      final line = i + 1;
      final title = src['title']?.toString().trim() ?? '';
      if (title.isEmpty) {
        skipped.add('السجل $line: العنوان فارغ.');
        continue;
      }
      var id = src['id']?.toString().trim() ?? '';
      if (id.isNotEmpty && !seen.add(id)) {
        skipped.add('السجل $line: المعرّف $id مكرر داخل الملف.');
        continue;
      }
      final status = statuses.contains(src['status']) ? src['status'] : 'new';
      final priority = int.tryParse('${src['priority'] ?? ''}');
      final record = <String, dynamic>{
        'title': title,
        'body': src['body']?.toString() ?? '',
        'extra': src['extra']?.toString() ?? '',
        'tags': tagsOf(src).join('، '),
        'status': status,
        'priority': priorityLabels.containsKey(priority) ? priority : 2,
      };
      final exists =
          id.isNotEmpty && next.any((r) => r['id']?.toString() == id);
      if (!exists) id = id.isNotEmpty ? id : newId(i);
      try {
        next = upsert(next, {...record, 'id': id}, now);
        exists ? updated++ : added++;
      } on FormatException catch (e) {
        skipped.add('السجل $line: ${e.message}');
      }
    }
    return SectionImportResult(next,
        added: added, updated: updated, skipped: skipped);
  }

  // ------------------------------------------------------------ audit log --

  /// Appends an operation to a bounded log (newest first).
  static List<Map<String, dynamic>> logAppend(List<Map<String, dynamic>> log,
      String action, Iterable<String> ids, DateTime now,
      {String? note}) {
    final list = ids.toList();
    return [
      {
        'at': now.toIso8601String(),
        'action': action,
        'count': list.length,
        'ids': list.take(20).toList(),
        if (note != null) 'note': note,
      },
      ...log.map((e) => Map<String, dynamic>.from(e)),
    ].take(maxLogEntries).toList();
  }

  static const actionLabels = <String, String>{
    'add': 'إضافة',
    'edit': 'تعديل',
    'duplicate': 'تكرار',
    'archive': 'أرشفة',
    'unarchive': 'إلغاء الأرشفة',
    'trash': 'نقل إلى السلة',
    'restore': 'استعادة من السلة',
    'purge': 'حذف نهائي',
    'empty_trash': 'إفراغ السلة',
    'pin': 'تثبيت',
    'unpin': 'إلغاء التثبيت',
    'status': 'تغيير الحالة',
    'priority': 'تغيير الأولوية',
    'tag': 'إضافة وسوم',
    'move': 'إعادة ترتيب',
    'import': 'استيراد',
    'version': 'استعادة إصدار',
    'undo': 'تراجع',
    'redo': 'إعادة تطبيق',
  };
}

class SectionImportResult {
  const SectionImportResult(this.records,
      {required this.added, required this.updated, required this.skipped});
  final List<Map<String, dynamic>> records;
  final int added, updated;
  final List<String> skipped;
}

class SectionSort {
  const SectionSort(this.key, {this.descending = false});
  static const keys = <String, String>{
    'updated': 'آخر تعديل',
    'created': 'تاريخ الإنشاء',
    'title': 'العنوان',
    'priority': 'الأولوية',
    'status': 'الحالة',
  };
  final String key;
  final bool descending;
  Map<String, dynamic> toJson() => {'key': key, 'desc': descending};
  static SectionSort? fromJson(Object? raw) {
    if (raw is! Map || !keys.containsKey(raw['key'])) return null;
    return SectionSort(raw['key'] as String, descending: raw['desc'] == true);
  }
}

/// A complete, serialisable view of the records: used both live and for the
/// user's saved filters.
class SectionQuery {
  const SectionQuery({
    this.view = 'active',
    this.text = '',
    this.statuses = const {},
    this.tags = const [],
    this.priority,
    this.sort = const [SectionSort('updated', descending: true)],
  });
  static const views = <String, String>{
    'active': 'النشطة',
    'archived': 'المؤرشفة',
    'trash': 'سلة المحذوفات',
  };
  final String view, text;
  final Set<String> statuses;
  final List<String> tags;
  final int? priority;
  final List<SectionSort> sort;

  SectionQuery copyWith({
    String? view,
    String? text,
    Set<String>? statuses,
    List<String>? tags,
    int? Function()? priority,
    List<SectionSort>? sort,
  }) =>
      SectionQuery(
        view: view ?? this.view,
        text: text ?? this.text,
        statuses: statuses ?? this.statuses,
        tags: tags ?? this.tags,
        priority: priority == null ? this.priority : priority(),
        sort: sort ?? this.sort,
      );

  Map<String, dynamic> toJson() => {
        'view': view,
        'text': text,
        'statuses': statuses.toList()..sort(),
        'tags': tags,
        if (priority != null) 'priority': priority,
        'sort': [for (final s in sort) s.toJson()],
      };

  static SectionQuery fromJson(Object? raw) {
    if (raw is! Map) return const SectionQuery();
    final view =
        views.containsKey(raw['view']) ? raw['view'] as String : 'active';
    final statuses = {
      for (final s in (raw['statuses'] as List? ?? const []))
        if (SectionRecordOps.statuses.contains(s)) s as String
    };
    final sort = [
      for (final s in (raw['sort'] as List? ?? const []))
        if (SectionSort.fromJson(s) != null) SectionSort.fromJson(s)!
    ];
    final p = raw['priority'];
    return SectionQuery(
      view: view,
      text: raw['text']?.toString() ?? '',
      statuses: statuses,
      tags: [for (final t in (raw['tags'] as List? ?? const [])) t.toString()],
      priority:
          p is int && SectionRecordOps.priorityLabels.containsKey(p) ? p : null,
      sort: sort.isEmpty
          ? const [SectionSort('updated', descending: true)]
          : sort,
    );
  }
}
