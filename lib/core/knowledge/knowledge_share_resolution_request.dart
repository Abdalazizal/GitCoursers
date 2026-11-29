import 'knowledge_shared_revision.dart';

/// Captures the exact unsaved edit and the authoritative revision being compared.
class KnowledgeShareResolutionRequest {
  const KnowledgeShareResolutionRequest(
      {required this.id,
      required this.base,
      required this.current,
      required this.title,
      required this.markdown});
  final String id, title, markdown;
  final KnowledgeSharedRevision base, current;
  Map<String, dynamic> payload(Map<String, String> choices) => {
        'id': id,
        'baseRevision': base.revision,
        'expectedCurrentRevision': current.revision,
        'title': title,
        'markdown': markdown,
        'choices': Map<String, String>.from(choices)
      };
}
