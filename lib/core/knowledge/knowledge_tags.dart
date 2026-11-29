import '../catalog/section_records.dart';
import 'knowledge_studio.dart';

/// Tag rules for knowledge summaries: counts, suggestions while typing, and merging of
/// synonyms. Two tags are the same when they match after SectionRecords.normalized.
class KnowledgeTags {
  const KnowledgeTags._();

  static const maxTagLength = 48;
  static const maxSuggestions = 8;

  /// Distinct tags with the number of summaries that carry them. The display name is the
  /// first spelling seen. Sorted by count (highest first), then by name.
  static List<({String name, int count})> counts(
      List<Map<String, dynamic>> docs) {
    final names = <String, String>{};
    final counts = <String, int>{};
    for (final doc in docs) {
      final seen = <String>{};
      for (final raw in (doc['tags'] as List?) ?? const []) {
        final name = raw.toString().trim();
        if (name.isEmpty) continue;
        final key = SectionRecords.normalized(name);
        names.putIfAbsent(key, () => name);
        if (seen.add(key)) counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    final result = [
      for (final e in counts.entries) (name: names[e.key]!, count: e.value)
    ];
    result.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.name.compareTo(b.name);
    });
    return result;
  }

  /// Known tags that contain [fragment] (after normalising), leaving out [exclude].
  /// Tags that start with the fragment come first. Empty fragment gives no suggestions.
  static List<String> suggest(Iterable<String> known, String fragment,
      {Iterable<String> exclude = const []}) {
    final wanted = SectionRecords.normalized(fragment.trim());
    if (wanted.isEmpty) return const [];
    final skip = {for (final e in exclude) SectionRecords.normalized(e.trim())};
    final starts = <String>[];
    final inside = <String>[];
    final seen = <String>{};
    for (final name in known) {
      final key = SectionRecords.normalized(name);
      if (key.isEmpty || skip.contains(key) || !seen.add(key)) continue;
      if (key.startsWith(wanted)) {
        starts.add(name);
      } else if (key.contains(wanted)) {
        inside.add(name);
      }
    }
    return [...starts, ...inside].take(maxSuggestions).toList();
  }

  /// Message for an unusable target name, or null when the name can be used.
  static String? validateTarget(String from, String into) {
    final name = into.trim();
    if (name.isEmpty) return 'اكتب اسم الوسم الهدف';
    if (name.length > maxTagLength) {
      return 'الوسم الهدف أطول من $maxTagLength حرفًا';
    }
    if (SectionRecords.normalized(name) ==
        SectionRecords.normalized(from.trim())) {
      return 'الوسم الهدف هو الوسم نفسه';
    }
    return null;
  }

  /// Replaces every spelling of [from] in the summaries by [into]. Summaries are changed
  /// without a new version: tags are metadata. Duplicates created by the merge are removed.
  /// Returns the full list with the changed summaries, and how many changed.
  static ({List<Map<String, dynamic>> docs, int changed}) merge(
      List<Map<String, dynamic>> docs, String from, String into,
      {DateTime? now}) {
    final issue = validateTarget(from, into);
    if (issue != null) throw FormatException(issue);
    final source = SectionRecords.normalized(from.trim());
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    var changed = 0;
    final result = <Map<String, dynamic>>[];
    for (final doc in docs) {
      final tags = ((doc['tags'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
      final hit = tags.any((t) => SectionRecords.normalized(t) == source);
      if (!hit) {
        result.add(doc);
        continue;
      }
      final replaced = [
        for (final t in tags)
          SectionRecords.normalized(t) == source ? into.trim() : t
      ];
      final next = {
        ...doc,
        'tags': KnowledgeStudio.cleanTags(replaced),
        'updatedAt': time
      };
      if (KnowledgeStudio.validate([next]).isNotEmpty) {
        throw FormatException('تعذّر دمج الوسوم: ${doc['title']}');
      }
      result.add(next);
      changed++;
    }
    return (docs: result, changed: changed);
  }
}
