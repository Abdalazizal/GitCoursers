/// Authoritative shared document revision returned by the server.
class KnowledgeSharedRevision {
  const KnowledgeSharedRevision(
      {required this.title,
      required this.markdown,
      required this.revision,
      required this.canEdit,
      required this.isOwner,
      required this.role,
      this.editExpiresAtMs});
  final String title, markdown, role;
  final int revision;
  final int? editExpiresAtMs;
  final bool canEdit, isOwner;
  factory KnowledgeSharedRevision.parse(Object? value) {
    if (value is! Map ||
        value['title'] is! String ||
        value['markdown'] is! String ||
        value['revision'] is! int ||
        (value['revision'] as int) < 1 ||
        value['canEdit'] is! bool ||
        value['isOwner'] is! bool ||
        !const ['read', 'edit'].contains(value['role']) ||
        (value['editExpiresAtMs'] != null &&
            value['editExpiresAtMs'] is! int)) {
      throw const FormatException('Invalid shared revision');
    }
    return KnowledgeSharedRevision(
        title: value['title'] as String,
        markdown: value['markdown'] as String,
        revision: value['revision'] as int,
        canEdit: value['canEdit'] as bool,
        isOwner: value['isOwner'] as bool,
        role: value['role'] as String,
        editExpiresAtMs: value['editExpiresAtMs'] as int?);
  }
  bool differs(String title, String markdown) =>
      this.title != title || this.markdown != markdown;
  Map<String, dynamic> editPayload(String id, String title, String markdown) =>
      {
        'id': id,
        'expectedRevision': revision,
        'title': title,
        'markdown': markdown,
      };
}
