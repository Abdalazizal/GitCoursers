/// In-memory results for the current screen only. Never treated as an overall
/// ranking or persisted across accounts/restarts.
class AcademyRecommendationWalkBuffer {
  static const limit = 100;
  final _rows = <String, Map<String, dynamic>>{};
  bool truncated = false;
  void clear() {
    _rows.clear();
    truncated = false;
  }

  void addAll(List<Map<String, dynamic>> rows) {
    for (final r in rows) {
      final key = '${r['courseId']}/${r['cohortId']}/${r['lessonId']}';
      if (!_rows.containsKey(key) && _rows.length >= limit) {
        truncated = true;
        continue;
      }
      _rows[key] = Map<String, dynamic>.unmodifiable(r);
    }
  }

  List<Map<String, dynamic>> get ranked {
    final values = _rows.values.toList();
    values.sort((a, b) {
      final returned = (b['returned'] as int).compareTo(a['returned'] as int);
      if (returned != 0) return returned;
      final remaining =
          (b['remaining'] as int).compareTo(a['remaining'] as int);
      if (remaining != 0) return remaining;
      return '${a['courseId']}/${a['cohortId']}/${a['lessonId']}'
          .compareTo('${b['courseId']}/${b['cohortId']}/${b['lessonId']}');
    });
    return List.unmodifiable(values);
  }
}
