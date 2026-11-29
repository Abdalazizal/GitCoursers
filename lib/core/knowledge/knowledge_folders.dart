import '../catalog/section_records.dart';

/// Hierarchical folders for knowledge summaries. A path is its segments joined by "/",
/// such as "عام/رياضيات". Folders are classification: moving or renaming them creates no
/// new version, the same rule as tags.
class KnowledgeFolders {
  const KnowledgeFolders._();

  static const separator = '/';
  static const maxDepth = 4;
  static const maxSegmentLength = 40;
  static const maxPathLength = 80;

  /// Trims each segment and drops empty ones, so " عام / رياضيات //" becomes "عام/رياضيات".
  static String normalizePath(String raw) => raw
      .split(separator)
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .join(separator);

  /// Message for an unusable path, or null when the path can be used.
  static String? validatePath(String raw) {
    final path = normalizePath(raw);
    if (path.isEmpty) return 'اكتب اسم المجلد';
    final segments = path.split(separator);
    if (segments.length > maxDepth) {
      return 'عمق المجلد أكثر من $maxDepth مستويات';
    }
    if (segments.any((s) => s.length > maxSegmentLength)) {
      return 'اسم مستوى المجلد أطول من $maxSegmentLength حرفًا';
    }
    if (path.length > maxPathLength) {
      return 'المسار أطول من $maxPathLength حرفًا';
    }
    return null;
  }

  /// True when [folder] is [base] or lies below it.
  static bool isWithin(String folder, String base) =>
      folder == base || folder.startsWith('$base$separator');

  static String _pathOf(Map<String, dynamic> doc) =>
      normalizePath(doc['folder']?.toString() ?? '');

  static int _compareSegments(String a, String b) {
    final x = a.split(separator);
    final y = b.split(separator);
    for (var i = 0; i < x.length && i < y.length; i++) {
      final c = x[i].compareTo(y[i]);
      if (c != 0) return c;
    }
    return x.length.compareTo(y.length);
  }

  /// Every folder, including parents that hold no summary of their own, in tree order.
  /// [own] counts summaries directly in the folder; [total] includes everything below it.
  static List<({String path, int depth, int own, int total})> tree(
      List<Map<String, dynamic>> docs) {
    final paths = <String>{};
    for (final doc in docs) {
      final path = _pathOf(doc);
      if (path.isEmpty) continue;
      final segments = path.split(separator);
      for (var i = 1; i <= segments.length; i++) {
        paths.add(segments.take(i).join(separator));
      }
    }
    final sorted = paths.toList()..sort(_compareSegments);
    return [
      for (final path in sorted)
        (
          path: path,
          depth: path.split(separator).length - 1,
          own: docs.where((d) => _pathOf(d) == path).length,
          total: docs.where((d) => isWithin(_pathOf(d), path)).length,
        ),
    ];
  }

  /// Moves the summaries with [ids] into [target]. Only the folder changes, so no version is
  /// created, but the summary's updated time is set so sync sees the change.
  static ({List<Map<String, dynamic>> docs, int changed}) move(
      List<Map<String, dynamic>> docs, Set<String> ids, String target,
      {DateTime? now}) {
    final issue = validatePath(target);
    if (issue != null) throw FormatException(issue);
    final path = normalizePath(target);
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    var changed = 0;
    final result = <Map<String, dynamic>>[];
    for (final doc in docs) {
      if (ids.contains(doc['id']?.toString()) && _pathOf(doc) != path) {
        result.add({...doc, 'folder': path, 'updatedAt': time});
        changed++;
      } else {
        result.add(doc);
      }
    }
    return (docs: result, changed: changed);
  }

  /// Renames [from] and every folder below it so they start with [to]. Refuses a target
  /// inside the source, and any result that breaks the path rules.
  static ({List<Map<String, dynamic>> docs, int changed}) rename(
      List<Map<String, dynamic>> docs, String from, String to,
      {DateTime? now}) {
    final source = normalizePath(from);
    if (source.isEmpty) {
      throw const FormatException('المجلد المراد تسميته غير محدد');
    }
    final target = normalizePath(to);
    final issue = validatePath(target);
    if (issue != null) throw FormatException(issue);
    if (isWithin(target, source)) {
      throw const FormatException('لا يمكن نقل المجلد داخل نفسه');
    }
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    var changed = 0;
    final result = <Map<String, dynamic>>[];
    for (final doc in docs) {
      final path = _pathOf(doc);
      if (!isWithin(path, source)) {
        result.add(doc);
        continue;
      }
      final next = target + path.substring(source.length);
      if (validatePath(next) != null) {
        throw FormatException('المسار الناتج غير صالح: $next');
      }
      result.add({...doc, 'folder': next, 'updatedAt': time});
      changed++;
    }
    return (docs: result, changed: changed);
  }

  /// Groups of active summaries that share a title inside the same folder. Titles are compared
  /// after SectionRecords.normalized. Nothing is removed: the user decides what to do.
  static List<List<Map<String, dynamic>>> duplicates(
      List<Map<String, dynamic>> docs) {
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final doc in docs) {
      if (doc['archived'] == true) continue;
      final title = SectionRecords.normalized(doc['title']?.toString() ?? '');
      groups.putIfAbsent('${_pathOf(doc)}\u0000$title', () => []).add(doc);
    }
    return [
      for (final group in groups.values)
        if (group.length > 1) group
    ];
  }
}
