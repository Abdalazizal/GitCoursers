class AssistantResultModel {
  const AssistantResultModel(
      this.answer, this.sources, this.quota, this.citationReview, this.local,
      {this.mode = 'ask', this.extract = const [], this.prompts = const []});
  final String? answer;

  /// 'ask', 'summarize' or 'practice' (V6.207).
  final String mode;

  /// Local mode only: first sentence of each passage (summary) or fixed
  /// review prompts from section titles (practice). Never generated text.
  final List<String> extract, prompts;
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
    List<String> lines(Object? raw) {
      if (raw == null) return const [];
      if (raw is! List || raw.any((e) => e is! String)) {
        throw const FormatException('Invalid assistant lines');
      }
      return List.unmodifiable(raw.cast<String>());
    }

    final mode = m['mode'] ?? 'ask';
    if (mode is! String ||
        !const ['ask', 'summarize', 'practice'].contains(mode)) {
      throw const FormatException('Invalid assistant mode');
    }
    return AssistantResultModel(
        local ? null : m['answer'] as String,
        List.unmodifiable(sources),
        Map<String, dynamic>.from(m['quota'] as Map),
        m['citationReview'] is Map
            ? Map<String, dynamic>.from(m['citationReview'] as Map)
            : {},
        local,
        mode: mode,
        extract: lines(m['extract']),
        prompts: lines(m['prompts']));
  }
}
