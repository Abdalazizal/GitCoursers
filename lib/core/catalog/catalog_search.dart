/// A permission-aware *navigation* index, not a search across private records.
/// It never indexes hidden modules, content bodies, or personal learner data.
class CatalogMatch {
  const CatalogMatch({required this.section, this.child, required this.score});
  final Map<String, dynamic> section;
  final Map<String, dynamic>? child;
  final int score;
  String get title => (child ?? section)['title']?.toString() ?? '';
  String get sectionId => section['id'].toString();
  String? get childId => child?['id']?.toString();
}

class CatalogSearch {
  static String normalize(String input) => input
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ـ', '')
      .trim()
      .toLowerCase();

  static List<CatalogMatch> find(
      List<Map<String, dynamic>> sections, String query,
      {int limit = 45}) {
    final search = normalize(query);
    if (search.isEmpty || limit <= 0) return const [];
    final tokens =
        search.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    final matches = <CatalogMatch>[];
    void consider(Map<String, dynamic> section, Map<String, dynamic>? child) {
      final record = child ?? section;
      final title = normalize(record['title']?.toString() ?? '');
      final description = normalize(record['description']?.toString() ?? '');
      final haystack = '$title $description';
      if (!tokens.every(haystack.contains)) return;
      final score = title == search
          ? 100
          : title.startsWith(search)
              ? 80
              : title.contains(search)
                  ? 60
                  : 25;
      matches.add(CatalogMatch(section: section, child: child, score: score));
    }

    for (final section in sections) {
      if (section['enabled'] == false) continue;
      consider(section, null);
      final rawChildren = section['children'];
      if (rawChildren is! List) continue;
      for (final child in rawChildren) {
        if (child is! Map || child['enabled'] == false) continue;
        consider(section, Map<String, dynamic>.from(child));
      }
    }
    matches.sort((a, b) {
      final diff = b.score.compareTo(a.score);
      return diff == 0 ? a.title.compareTo(b.title) : diff;
    });
    return matches.take(limit).toList();
  }
}
