import 'dart:convert';
import '../knowledge_shared_revision.dart';

/// An encrypted local checkpoint is a proposal, not a server revision.
class LocalShareDraftSnapshot {
  const LocalShareDraftSnapshot(
      {required this.baseRevision,
      required this.baseTitle,
      required this.baseMarkdown,
      required this.title,
      required this.markdown,
      required this.updatedAtMs});
  final int baseRevision, updatedAtMs;
  final String baseTitle, baseMarkdown, title, markdown;
  static const maxRevision = 9007199254740990;
  static bool _body(String v) => utf8.encode(v).length <= 300000;
  Map<String, dynamic> toJson() => {
        'baseRevision': baseRevision,
        'baseTitle': baseTitle,
        'baseMarkdown': baseMarkdown,
        'title': title,
        'markdown': markdown,
        'updatedAtMs': updatedAtMs
      };
  factory LocalShareDraftSnapshot.parse(Object? raw) {
    const keys = {
      'baseRevision',
      'baseTitle',
      'baseMarkdown',
      'title',
      'markdown',
      'updatedAtMs'
    };
    if (raw is! Map ||
        raw.length != keys.length ||
        !raw.keys.every(keys.contains) ||
        raw['baseRevision'] is! int ||
        raw['updatedAtMs'] is! int ||
        ['baseTitle', 'baseMarkdown', 'title', 'markdown']
            .any((k) => raw[k] is! String)) {
      throw const FormatException('مسودة محلية غير صالحة.');
    }
    final r = LocalShareDraftSnapshot(
        baseRevision: raw['baseRevision'] as int,
        baseTitle: raw['baseTitle'] as String,
        baseMarkdown: raw['baseMarkdown'] as String,
        title: raw['title'] as String,
        markdown: raw['markdown'] as String,
        updatedAtMs: raw['updatedAtMs'] as int);
    if (r.baseRevision < 1 ||
        r.baseRevision > maxRevision ||
        r.updatedAtMs < 0 ||
        r.updatedAtMs > 8640000000000000 ||
        r.title.length > 180 ||
        r.baseTitle.length > 180 ||
        !_body(r.markdown) ||
        !_body(r.baseMarkdown)) {
      throw const FormatException('تجاوزت المسودة حدود المحتوى.');
    }
    return r;
  }
  factory LocalShareDraftSnapshot.capture(
          KnowledgeSharedRevision base, String title, String markdown) =>
      LocalShareDraftSnapshot.parse({
        'baseRevision': base.revision,
        'baseTitle': base.title,
        'baseMarkdown': base.markdown,
        'title': title,
        'markdown': markdown,
        'updatedAtMs': DateTime.now().millisecondsSinceEpoch
      });
  bool sameContent(KnowledgeSharedRevision base, String title, String body) =>
      baseRevision == base.revision &&
      baseTitle == base.title &&
      baseMarkdown == base.markdown &&
      this.title == title &&
      markdown == body;
  KnowledgeSharedRevision restoreBase(KnowledgeSharedRevision current) {
    if (!current.canEdit ||
        current.revision < baseRevision ||
        (current.revision == baseRevision &&
            (current.title != baseTitle || current.markdown != baseMarkdown))) {
      throw const FormatException(
          'لا يمكن التحقق من أساس المسودة مقابل المراجعة الحالية.');
    }
    return KnowledgeSharedRevision(
        title: baseTitle,
        markdown: baseMarkdown,
        revision: baseRevision,
        canEdit: current.canEdit,
        isOwner: current.isOwner,
        role: current.role,
        editExpiresAtMs: current.editExpiresAtMs);
  }
}
