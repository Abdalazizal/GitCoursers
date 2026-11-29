/// Review hints based only on missed, self-graded questions with explicit links.
/// No inferred mastery and no fuzzy matching of lesson titles.
class LessonReviewRecommendations {
  static List<Map<String, dynamic>> fromHistory({
    required List<Map<String, dynamic>> history,
    required List<Map<String, dynamic>> links,
    required List<Map<String, dynamic>> nodes,
  }) {
    final nodeById = <String, Map<String, dynamic>>{
      for (final node in nodes)
        if ((node['id']?.toString() ?? '').isNotEmpty)
          node['id'].toString(): node,
    };
    final questionToNodes = <String, Set<String>>{};
    for (final link in links) {
      if (link['collectionKey']?.toString() != 'stage3_questions') continue;
      final questionId = link['recordId']?.toString() ?? '';
      final nodeId = link['nodeId']?.toString() ?? '';
      if (questionId.isEmpty || !nodeById.containsKey(nodeId)) continue;
      questionToNodes.putIfAbsent(questionId, () => <String>{}).add(nodeId);
    }
    final counts = <String, int>{};
    for (final attempt in history) {
      if (attempt['grading'] != 'self_reported' || attempt['missed'] is! List) {
        continue;
      }
      for (final item in attempt['missed'] as List) {
        if (item is! Map) continue;
        final id = item['questionId']?.toString() ?? '';
        if (id.isEmpty) continue; // Older attempts cannot be linked reliably.
        for (final nodeId in questionToNodes[id] ?? <String>{}) {
          counts.update(nodeId, (count) => count + 1, ifAbsent: () => 1);
        }
      }
    }
    final result = <Map<String, dynamic>>[
      for (final entry in counts.entries)
        {
          'nodeId': entry.key,
          'title': nodeById[entry.key]!['title']?.toString() ?? '',
          'missedCount': entry.value
        },
    ];
    result.sort((a, b) {
      final difference =
          (b['missedCount'] as int).compareTo(a['missedCount'] as int);
      return difference != 0
          ? difference
          : (a['title'] as String).compareTo(b['title'] as String);
    });
    return result;
  }
}
