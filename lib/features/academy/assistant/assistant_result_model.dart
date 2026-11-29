class AssistantResultModel {
  const AssistantResultModel(
      this.answer, this.sources, this.quota, this.citationReview, this.local);
  final String? answer;
  final List<Map<String, dynamic>> sources;
  final Map<String, dynamic> quota, citationReview;
  final bool local;
  factory AssistantResultModel.fromMap(Map<dynamic, dynamic> m,
      {required bool local}) {
    if (m['scope'] !=
            (local
                ? 'published_lesson_source_search'
                : 'generated_assistance_not_verified_academic_evidence') ||
        m['sources'] is! List ||
        m['quota'] is! Map ||
        (!local && m['answer'] is! String)) {
      throw const FormatException('Invalid assistant result');
    }
    final sources = <Map<String, dynamic>>[];
    for (final raw in m['sources'] as List) {
      if (raw is! Map ||
          raw['id'] is! String ||
          raw['title'] is! String ||
          raw['excerpt'] is! String ||
          raw['paragraph'] is! int) {
        throw const FormatException('Invalid source');
      }
      sources.add(Map<String, dynamic>.from(raw));
    }
    return AssistantResultModel(
        local ? null : m['answer'] as String,
        List.unmodifiable(sources),
        Map<String, dynamic>.from(m['quota'] as Map),
        m['citationReview'] is Map
            ? Map<String, dynamic>.from(m['citationReview'] as Map)
            : {},
        local);
  }
}
