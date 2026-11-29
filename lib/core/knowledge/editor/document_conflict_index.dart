import '../knowledge_document_resolution.dart';

class DocumentConflictItem {
  const DocumentConflictItem(this.originalId, this.cloud, this.local);
  final String originalId;
  final Map<String, dynamic> cloud, local;
  bool get contentChanged => cloud['markdown'] != local['markdown'];
}

/// Index once, then filter and page the preview. Does not modify any record.
class DocumentConflictIndex {
  DocumentConflictIndex(KnowledgeDocumentResolution plan)
      : items = _build(plan);
  final List<DocumentConflictItem> items;
  static List<DocumentConflictItem> _build(KnowledgeDocumentResolution plan) {
    final byId = {for (final doc in plan.documents) doc['id']: doc};
    return List.unmodifiable(plan.copies.entries.map((e) {
      final cloud = byId[e.key], local = byId[e.value];
      if (cloud == null || local == null) {
        throw const FormatException('missing conflict documents');
      }
      return DocumentConflictItem(e.key, cloud, local);
    }));
  }

  List<DocumentConflictItem> filter(String query, {bool contentOnly = false}) {
    final q = query.trim().toLowerCase();
    return items
        .where((e) =>
            (!contentOnly || e.contentChanged) &&
            (q.isEmpty ||
                [
                  e.originalId,
                  e.cloud['title'],
                  e.local['title'],
                  e.cloud['folder'],
                  e.local['folder']
                ].any((v) => '$v'.toLowerCase().contains(q))))
        .toList(growable: false);
  }
}
