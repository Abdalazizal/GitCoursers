import 'dart:convert';
import 'knowledge_shared_revision.dart';

class KnowledgePrivateShareDraft {
  const KnowledgePrivateShareDraft(
      this.baseRevision, this.title, this.markdown, this.updatedAtMs);
  final int baseRevision, updatedAtMs;
  final String title, markdown;
  factory KnowledgePrivateShareDraft.parse(Object? raw) {
    if (raw is! Map ||
        raw['baseRevision'] is! int ||
        raw['baseRevision'] < 1 ||
        raw['title'] is! String ||
        raw['markdown'] is! String ||
        raw['updatedAtMs'] is! int ||
        raw['updatedAtMs'] < 0 ||
        raw['updatedAtMs'] > 8640000000000000) {
      throw const FormatException('Invalid private draft');
    }
    final title = raw['title'] as String, markdown = raw['markdown'] as String;
    if (title.length > 180 || utf8.encode(markdown).length > 300000) {
      throw const FormatException('Invalid draft size');
    }
    return KnowledgePrivateShareDraft(
        raw['baseRevision'] as int, title, markdown, raw['updatedAtMs'] as int);
  }
}

class KnowledgePrivateDraftState {
  const KnowledgePrivateDraftState(this.version, this.draft,
      {this.base, this.current});
  final int version;
  final KnowledgePrivateShareDraft? draft;
  final KnowledgeSharedRevision? base, current;
  factory KnowledgePrivateDraftState.parse(Object? raw,
      {bool reading = false}) {
    if (raw is! Map ||
        raw['version'] is! int ||
        raw['version'] < 0 ||
        raw['version'] > 9007199254740990 ||
        !raw.containsKey('draft')) {
      throw const FormatException('Invalid draft state');
    }
    final draft = raw['draft'] == null
        ? null
        : KnowledgePrivateShareDraft.parse(raw['draft']);
    final version = raw['version'] as int;
    if (version == 0 && draft != null) {
      throw const FormatException('Invalid draft revision');
    }
    final base =
        raw['base'] == null ? null : KnowledgeSharedRevision.parse(raw['base']);
    final current = raw['current'] == null
        ? null
        : KnowledgeSharedRevision.parse(raw['current']);
    if (reading &&
        (current == null ||
            !current.canEdit ||
            base != null &&
                (!base.canEdit ||
                    draft == null ||
                    base.revision != draft.baseRevision ||
                    base.revision > current.revision))) {
      throw const FormatException('Invalid draft base');
    }
    return KnowledgePrivateDraftState(version, draft,
        base: base, current: current);
  }
}
