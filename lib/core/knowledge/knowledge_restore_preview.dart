import 'knowledge_shared_revision.dart';

/// A snapshot of both sides of a restoration, bound to a server approval.
class KnowledgeRestorePreview {
  const KnowledgeRestorePreview(this.current, this.proposed,
      this.sourceRevision, this.approval, this.unchanged);
  final KnowledgeSharedRevision current, proposed;
  final int sourceRevision;
  final String approval;
  final bool unchanged;
  factory KnowledgeRestorePreview.parse(Object? raw,
      {required int expected, required int source}) {
    if (raw is! Map ||
        raw['sourceRevision'] != source ||
        raw['approval'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(raw['approval'] as String) ||
        raw['unchanged'] is! bool) {
      throw const FormatException('Invalid restore preview');
    }
    final current = KnowledgeSharedRevision.parse(raw['current']),
        proposed = KnowledgeSharedRevision.parse(raw['proposed']),
        same = raw['unchanged'] as bool;
    if (source < 1 ||
        source >= expected ||
        current.revision != expected ||
        proposed.revision != expected + (same ? 0 : 1) ||
        !current.isOwner ||
        !current.canEdit ||
        !proposed.isOwner ||
        !proposed.canEdit ||
        current.role != proposed.role ||
        current.editExpiresAtMs != proposed.editExpiresAtMs ||
        same == current.differs(proposed.title, proposed.markdown)) {
      throw const FormatException('Invalid restore result');
    }
    return KnowledgeRestorePreview(
        current, proposed, source, raw['approval'] as String, same);
  }
  Map<String, dynamic> payload(String id) => {
        'id': id,
        'expectedRevision': current.revision,
        'revision': sourceRevision,
        'approval': approval
      };
}
