import 'knowledge_folders.dart';
import 'knowledge_studio.dart';
import 'knowledge_templates.dart';

/// Per-folder display choices, with inheritance from the parent folder, plus folder metrics
/// and read-only recommendations. Nothing here changes a summary. The only stored data is the
/// display choice itself.
class FolderViews {
  const FolderViews._();

  static const key = 'knowledge_folder_views_v1';
  static const maxRecords = 200;
  static const defaultLayout = 'list';
  static const defaultDensity = 'comfortable';
  static const layouts = {'list', 'cards'};
  static const densities = {'comfortable', 'compact'};

  /// Each row: {id, path, layout, density, template, updatedAt}. A null field means "inherit".
  /// [template] names a built-in summary template used when a new summary opens in the folder.
  /// The id equals the normalised path, so one folder has at most one row.
  static List<String> validate(List<Map<String, dynamic>> rows) {
    if (rows.length > maxRecords) {
      return ['العدد الأقصى لتخصيصات المجلدات هو $maxRecords'];
    }
    final seen = <String>{};
    for (final row in rows) {
      final path = row['path'];
      if (path is! String ||
          KnowledgeFolders.validatePath(path) != null ||
          KnowledgeFolders.normalizePath(path) != path) {
        return ['تخصيص مجلد غير صالح: $path'];
      }
      if (!seen.add(path)) return ['تخصيص مكرر للمجلد: $path'];
      if (row['id'] != path) return ['معرّف التخصيص لا يطابق المجلد: $path'];
      final layout = row['layout'];
      final density = row['density'];
      if (layout != null && !(layout is String && layouts.contains(layout))) {
        return ['تخطيط غير معروف: $layout'];
      }
      if (density != null &&
          !(density is String && densities.contains(density))) {
        return ['كثافة غير معروفة: $density'];
      }
      final template = row['template'];
      if (template != null &&
          !(template is String &&
              KnowledgeTemplates.builtIns.containsKey(template))) {
        return ['قالب غير معروف: $template'];
      }
      if (layout == null && density == null && template == null) {
        return ['تخصيص فارغ للمجلد: $path'];
      }
    }
    return [];
  }

  /// The layout and density a folder shows. Each field comes from the nearest folder on the
  /// path that sets it, and falls back to the default. [source] names that nearest folder, or
  /// is empty when nothing on the path sets anything.
  static ({String layout, String density, String? template, String source})
      effective(List<Map<String, dynamic>> rows, String path) {
    var layout = defaultLayout;
    var density = defaultDensity;
    String? template;
    var source = '';
    final norm = KnowledgeFolders.normalizePath(path);
    final segments =
        norm.isEmpty ? <String>[] : norm.split(KnowledgeFolders.separator);
    for (var i = 1; i <= segments.length; i++) {
      final ancestor = segments.take(i).join(KnowledgeFolders.separator);
      for (final row in rows) {
        if (row['path'] != ancestor) continue;
        if (row['layout'] is String) layout = row['layout'] as String;
        if (row['density'] is String) density = row['density'] as String;
        if (row['template'] is String) template = row['template'] as String;
        if (row['layout'] is String ||
            row['density'] is String ||
            row['template'] is String) {
          source = ancestor;
        }
      }
    }
    return (
      layout: layout,
      density: density,
      template: template,
      source: source
    );
  }

  /// Sets the choice for [path]. A folder with no choice left is removed, so it inherits again.
  static List<Map<String, dynamic>> set(
      List<Map<String, dynamic>> rows, String path,
      {String? layout, String? density, String? template, DateTime? now}) {
    final issue = KnowledgeFolders.validatePath(path);
    if (issue != null) throw FormatException(issue);
    if (layout != null && !layouts.contains(layout)) {
      throw FormatException('تخطيط غير معروف');
    }
    if (density != null && !densities.contains(density)) {
      throw FormatException('كثافة غير معروفة');
    }
    if (template != null &&
        !KnowledgeTemplates.builtIns.containsKey(template)) {
      throw FormatException('قالب غير معروف');
    }
    final norm = KnowledgeFolders.normalizePath(path);
    final others = rows.where((r) => r['path'] != norm).toList();
    if (layout == null && density == null && template == null) return others;
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    return [
      ...others,
      {
        'id': norm,
        'path': norm,
        'layout': layout,
        'density': density,
        'template': template,
        'updatedAt': time
      },
    ];
  }

  /// Moves the choices of [from] and every folder below it to [to], matching a folder rename.
  /// A choice already stored under the target path is replaced by the moved one.
  static List<Map<String, dynamic>> renamePaths(
      List<Map<String, dynamic>> rows, String from, String to) {
    final source = KnowledgeFolders.normalizePath(from);
    final target = KnowledgeFolders.normalizePath(to);
    final moved = <Map<String, dynamic>>[];
    final kept = <Map<String, dynamic>>[];
    for (final row in rows) {
      final path = '${row['path']}';
      if (KnowledgeFolders.isWithin(path, source)) {
        final next = target + path.substring(source.length);
        moved.add({...row, 'id': next, 'path': next});
      } else {
        kept.add(row);
      }
    }
    final movedPaths = {for (final r in moved) r['path']};
    return [...kept.where((r) => !movedPaths.contains(r['path'])), ...moved];
  }

  /// Days after which an untouched draft counts as stale.
  static const staleDays = 30;

  static bool _isStale(Map<String, dynamic> doc, DateTime cutoff) {
    final edited = DateTime.tryParse('${doc['updatedAt']}');
    return KnowledgeStudio.statusOf(doc) == 'draft' &&
        edited != null &&
        edited.isBefore(cutoff);
  }

  /// Counts for one folder and everything below it. Archived summaries count only in
  /// [archived] and [versions]. Everything else counts active summaries.
  static ({
    int total,
    int archived,
    Map<String, int> byStatus,
    int staleDrafts,
    int untagged,
    int versions
  }) metrics(List<Map<String, dynamic>> docs, String path, {DateTime? now}) {
    final cutoff = (now ?? DateTime.now())
        .toUtc()
        .subtract(const Duration(days: staleDays));
    final inside = docs
        .where((d) => KnowledgeFolders.isWithin(
            KnowledgeFolders.normalizePath('${d['folder']}'),
            KnowledgeFolders.normalizePath(path)))
        .toList();
    final active = inside.where((d) => d['archived'] != true).toList();
    final byStatus = {for (final s in KnowledgeStudio.statuses) s: 0};
    for (final d in active) {
      final s = KnowledgeStudio.statusOf(d);
      byStatus[s] = (byStatus[s] ?? 0) + 1;
    }
    return (
      total: active.length,
      archived: inside.length - active.length,
      byStatus: byStatus,
      staleDrafts: active.where((d) => _isStale(d, cutoff)).length,
      untagged: active.where((d) => (d['tags'] as List).isEmpty).length,
      versions:
          inside.fold<int>(0, (sum, d) => sum + ((d['version'] as int?) ?? 0)),
    );
  }

  /// Suggestions only. Each one names the summaries it is about, and acting on it selects them
  /// without changing anything. The user still confirms any archive or move.
  static List<({String kind, String text, Set<String> ids})> recommendations(
      List<Map<String, dynamic>> docs,
      {DateTime? now}) {
    final cutoff = (now ?? DateTime.now())
        .toUtc()
        .subtract(const Duration(days: staleDays));
    final active = docs.where((d) => d['archived'] != true).toList();
    final stale = {
      for (final d in active)
        if (_isStale(d, cutoff)) d['id'].toString()
    };
    final untagged = {
      for (final d in active)
        if ((d['tags'] as List).isEmpty) d['id'].toString()
    };
    final out = <({String kind, String text, Set<String> ids})>[];
    if (stale.isNotEmpty) {
      out.add((
        kind: 'stale_drafts',
        text: '${stale.length} مسودة لم تُحدَّث منذ $staleDays يومًا',
        ids: stale
      ));
    }
    if (untagged.isNotEmpty) {
      out.add((
        kind: 'untagged',
        text: '${untagged.length} ملخصًا بلا وسوم؛ الوسوم تسهّل البحث والتصفية',
        ids: untagged
      ));
    }
    for (final group in KnowledgeFolders.duplicates(docs)) {
      out.add((
        kind: 'duplicates',
        text:
            'تكرار «${group.first['title']}» في ${KnowledgeFolders.normalizePath('${group.first['folder']}')} (${group.length})',
        ids: {for (final d in group) d['id'].toString()},
      ));
    }
    return out;
  }
}
