import 'academy_curriculum.dart';
import 'academy_duration.dart';

/// CSV import for curriculum rows (item 11). Rows become draft nodes only:
/// the status column is ignored, so an import can never publish content.
class AcademyCsvImport {
  static const maxRows = 2000;
  static const fieldKeys = {
    'id',
    'type',
    'title',
    'parentId',
    'description',
    'outcome',
    'body',
    'sourceRef',
    'durationMinutes',
    'durationSeconds',
  };

  /// RFC 4180 style: quoted fields, doubled quotes, and CRLF or LF line ends.
  static List<List<String>> parseCsv(String text) {
    var source = text;
    if (source.startsWith('﻿')) source = source.substring(1);
    final rows = <List<String>>[];
    var row = <String>[];
    var field = StringBuffer();
    var quoted = false;
    for (var i = 0; i < source.length; i++) {
      final c = source[i];
      if (quoted) {
        if (c == '"') {
          if (i + 1 < source.length && source[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          field.write(c);
        }
      } else if (c == '"') {
        quoted = true;
      } else if (c == ',') {
        row.add(field.toString());
        field = StringBuffer();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < source.length && source[i + 1] == '\n') i++;
        row.add(field.toString());
        field = StringBuffer();
        rows.add(row);
        row = <String>[];
      } else {
        field.write(c);
      }
    }
    if (quoted) throw const FormatException('اقتباس غير مغلق في ملف CSV');
    if (field.isNotEmpty || row.isNotEmpty) {
      row.add(field.toString());
      rows.add(row);
    }
    return rows.where((r) => !(r.length == 1 && r[0].trim().isEmpty)).toList();
  }

  /// Turns CSV text into draft nodes. [mapping] maps a header to a field name;
  /// without it, a header that is itself a field name is used. Bad rows are
  /// skipped with a warning naming the line, so one error never hides the rest.
  static ({List<Map<String, dynamic>> nodes, List<String> warnings}) toNodes(
          String text,
          {Map<String, String>? mapping,
          DateTime? now}) =>
      fromRows(parseCsv(text), mapping: mapping, now: now);

  /// Same rules for rows that already came from CSV or an Excel sheet.
  static ({List<Map<String, dynamic>> nodes, List<String> warnings}) fromRows(
      List<List<String>> rows,
      {Map<String, String>? mapping,
      DateTime? now}) {
    if (rows.isEmpty) throw const FormatException('الملف فارغ');
    if (rows.length - 1 > maxRows) {
      throw FormatException('الحد الأقصى $maxRows سطراً');
    }
    final header = [for (final h in rows.first) h.trim()];
    final columns = <int, String>{};
    final warnings = <String>[];
    for (var c = 0; c < header.length; c++) {
      final h = header[c];
      if (h == 'status') {
        warnings.add('عمود الحالة يُتجاهل: الاستيراد يضيف المسودات فقط');
        continue;
      }
      // A supplied mapping is used alone: a header missing from it is ignored.
      final field =
          mapping != null ? mapping[h] : (fieldKeys.contains(h) ? h : null);
      if (field == null || !fieldKeys.contains(field)) {
        warnings.add('عمود غير مستخدم: $h');
        continue;
      }
      columns[c] = field;
    }
    final mapped = columns.values.toSet();
    final missing =
        ['id', 'type', 'title'].where((f) => !mapped.contains(f)).toList();
    if (missing.isNotEmpty) {
      throw FormatException(
          'الأعمدة المطلوبة غير موجودة: ${missing.join('، ')}');
    }

    final nodes = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (var r = 1; r < rows.length; r++) {
      final line = r + 1;
      final values = <String, String>{};
      columns.forEach((c, field) {
        if (c < rows[r].length) values[field] = rows[r][c].trim();
      });
      final id = values['id'] ?? '';
      if (id.isEmpty) {
        warnings.add('السطر $line بلا معرف، تم تخطيه');
        continue;
      }
      if (!seen.add(id)) {
        warnings.add('السطر $line: معرّف مكرر "$id"، تم تخطيه');
        continue;
      }
      final type = values['type'] ?? '';
      if (!AcademyCurriculum.types.contains(type)) {
        warnings.add('السطر $line: نوع غير معروف "$type"، تم تخطيه');
        continue;
      }
      final title = values['title'] ?? '';
      if (title.isEmpty) {
        warnings.add('السطر $line: عنوان فارغ، تم تخطيه');
        continue;
      }
      var minutes = 30;
      final rawMinutes = values['durationMinutes'];
      final rawSeconds = values['durationSeconds'];
      final hasSeconds = rawSeconds != null && rawSeconds.isNotEmpty;
      if (!hasSeconds && rawMinutes != null && rawMinutes.isNotEmpty) {
        final parsed = int.tryParse(rawMinutes);
        if (parsed == null || parsed < 1 || parsed > 1440) {
          warnings.add('السطر $line: مدة غير صالحة، تم تخطيه');
          continue;
        }
        minutes = parsed;
      }
      int? seconds;
      if (hasSeconds) {
        seconds = int.tryParse(rawSeconds);
        if (seconds == null || seconds < 1 || seconds > 86400) {
          warnings.add('السطر $line: الثواني غير صالحة، تم تخطيه');
          continue;
        }
        minutes = AcademyDuration.legacyMinutes(seconds);
      }
      final parentId = values['parentId'];
      nodes.add(AcademyCurriculum.create(
        id: id,
        type: type,
        title: title,
        parentId: parentId == null || parentId.isEmpty ? null : parentId,
        description: values['description'] ?? '',
        outcome: values['outcome'] ?? '',
        body: values['body'] ?? '',
        sourceRef: values['sourceRef'] ?? '',
        durationMinutes: minutes,
        durationSeconds: seconds,
        now: now,
      ));
    }
    return (nodes: nodes, warnings: warnings);
  }

  static List<String> headers(String text) => headersOf(parseCsv(text));

  static List<String> headersOf(List<List<String>> rows) =>
      rows.isEmpty ? const [] : [for (final h in rows.first) h.trim()];

  /// The first data rows, for a preview before importing.
  static List<List<String>> sample(String text, {int rows = 5}) =>
      sampleOf(parseCsv(text), rows: rows);

  static List<List<String>> sampleOf(List<List<String>> all, {int rows = 5}) =>
      all.skip(1).take(rows).toList();

  /// Identity mapping for headers that are already field names.
  static Map<String, String> defaultMapping(List<String> headers) => {
        for (final h in headers)
          if (fieldKeys.contains(h)) h: h,
      };

  /// Required fields that are missing, or mapped more than once.
  static List<String> mappingIssues(Map<String, String> mapping) {
    final issues = <String>[];
    for (final f in ['id', 'type', 'title']) {
      if (!mapping.values.contains(f)) {
        issues.add('الحقل المطلوب غير مربوط: $f');
      }
    }
    final counts = <String, int>{};
    for (final f in mapping.values) {
      counts[f] = (counts[f] ?? 0) + 1;
    }
    for (final e in counts.entries) {
      if (e.value > 1) issues.add('الحقل ${e.key} مربوط أكثر من مرة');
    }
    return issues;
  }

  /// Field-by-field differences between a local record and an incoming one.
  static List<String> fieldDifferences(
      Map<String, dynamic> local, Map<String, dynamic> incoming) {
    const keys = [
      'type',
      'title',
      'parentId',
      'description',
      'outcome',
      'body',
      'sourceRef',
      'durationMinutes',
      'durationSeconds',
      'status',
      'archived',
    ];
    return [
      for (final k in keys)
        if ('${local[k]}' != '${incoming[k]}')
          '$k: "${local[k]}" ← "${incoming[k]}"',
    ];
  }

  /// One line per conflicting id, showing which fields differ.
  static List<String> conflictDetails(List<Map<String, dynamic>> local,
      List<Map<String, dynamic>> incoming, List<String> conflictIds,
      {int limit = 3}) {
    final localById = {for (final n in local) n['id'].toString(): n};
    final incomingById = {for (final n in incoming) n['id'].toString(): n};
    final out = <String>[];
    for (final id in conflictIds.take(limit)) {
      final a = localById[id];
      final b = incomingById[id];
      if (a == null || b == null) continue;
      out.add('$id: ${fieldDifferences(a, b).join('، ')}');
    }
    return out;
  }
}
