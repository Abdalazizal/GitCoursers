import 'code_snippets.dart';
import 'knowledge_templates.dart';

/// Priority and change log for code snippets. A snippet has no record of its own, so its
/// metadata is kept here, keyed by [CodeSnippet.contentKey]. Editing a snippet's text gives
/// it a new key, so its priority starts again at normal. Removing a summary leaves its rows
/// unused; they do not show anywhere.
class CodeSnippetMeta {
  static const key = 'code_snippet_meta_v1';
  static const maxRecords = 1000;
  static const maxChangeLog = 20;

  static List<String> validate(List<Map<String, dynamic>> rows) {
    if (rows.length > maxRecords) {
      return ['العدد الأقصى لأولويات المقتطفات هو $maxRecords'];
    }
    final errors = <String>[];
    final ids = <String>{};
    for (final row in rows) {
      final id = row['id'];
      if (id is! String || id.isEmpty || !ids.add(id)) {
        errors.add('معرّف مقتطف مكرر أو غير صالح');
        continue;
      }
      final priority = row['priority'];
      if (priority is! String ||
          !KnowledgeTemplates.priorities.contains(priority)) {
        errors.add('أولوية مقتطف غير صالحة: $id');
      }
      final color = row['color'];
      if (color != null && !KnowledgeTemplates.colors.contains(color)) {
        errors.add('لون مقتطف غير صالح: $id');
      }
      final log = row['changeLog'];
      if (log is! List ||
          log.length > maxChangeLog ||
          !log.every((e) => e is Map)) {
        errors.add('سجل مقتطف غير صالح: $id');
      }
    }
    return errors;
  }

  static Map<String, dynamic>? _rowOf(
          List<Map<String, dynamic>> rows, CodeSnippet snippet) =>
      rows.where((r) => r['id'] == snippet.contentKey).firstOrNull;

  static String priorityOf(
          List<Map<String, dynamic>> rows, CodeSnippet snippet) =>
      (_rowOf(rows, snippet)?['priority'] as String?) ?? 'normal';

  static String colorOf(List<Map<String, dynamic>> rows, CodeSnippet snippet) =>
      (_rowOf(rows, snippet)?['color'] as String?) ?? 'default';

  /// A new row for [snippet] with [priority], keeping the newest log entries.
  static Map<String, dynamic> setPriority(
          List<Map<String, dynamic>> rows, CodeSnippet snippet, String priority,
          {DateTime? now}) =>
      _update(rows, snippet, action: 'priority', priority: priority, now: now);

  /// A new row for [snippet] with [color] (one of KnowledgeTemplates.colors).
  static Map<String, dynamic> setColor(
          List<Map<String, dynamic>> rows, CodeSnippet snippet, String color,
          {DateTime? now}) =>
      _update(rows, snippet, action: 'color', color: color, now: now);

  static Map<String, dynamic> _update(
      List<Map<String, dynamic>> rows, CodeSnippet snippet,
      {required String action,
      String? priority,
      String? color,
      DateTime? now}) {
    if (priority != null && !KnowledgeTemplates.priorities.contains(priority)) {
      throw FormatException('أولوية مقتطف غير صالحة');
    }
    if (color != null && !KnowledgeTemplates.colors.contains(color)) {
      throw FormatException('لون مقتطف غير صالح');
    }
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    final previous = _rowOf(rows, snippet);
    final log = previous == null
        ? <Map<String, dynamic>>[]
        : (previous['changeLog'] as List).cast<Map<String, dynamic>>();
    final all = [
      ...log,
      {'at': time, 'action': action, 'by': KnowledgeTemplates.localEditor}
    ];
    return {
      'id': snippet.contentKey,
      'documentId': snippet.documentId,
      'priority': priority ?? priorityOf(rows, snippet),
      if (color != null || previous?['color'] != null)
        'color': color ?? previous?['color'],
      'updatedAt': time,
      'changeLog': all.length > maxChangeLog
          ? all.sublist(all.length - maxChangeLog)
          : all
    };
  }

  /// Rows with the given snippets' old rows replaced by [updated].
  static List<Map<String, dynamic>> replaceRows(
      List<Map<String, dynamic>> rows, List<Map<String, dynamic>> updated) {
    final keys = {for (final u in updated) u['id']};
    return [...rows.where((r) => !keys.contains(r['id'])), ...updated];
  }

  static int _rank(String priority) => switch (priority) {
        'high' => 3,
        'low' => 1,
        _ => 2,
      };

  /// Higher priority first. Snippets with the same priority keep their document order.
  static List<CodeSnippet> sortByPriority(
      List<CodeSnippet> list, List<Map<String, dynamic>> rows) {
    final indexed = [for (var i = 0; i < list.length; i++) (i: i, s: list[i])];
    indexed.sort((a, b) {
      final byRank =
          _rank(priorityOf(rows, b.s)).compareTo(_rank(priorityOf(rows, a.s)));
      return byRank != 0 ? byRank : a.i.compareTo(b.i);
    });
    return [for (final e in indexed) e.s];
  }
}
