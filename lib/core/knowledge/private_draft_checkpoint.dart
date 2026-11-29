import 'dart:convert';
import 'knowledge_private_share_draft.dart';

/// One opt-in foreground checkpoint. Never advances the expected version
/// after an unrelated read or a failed write; a conflict requires review.
class PrivateDraftCheckpoint {
  const PrivateDraftCheckpoint(
      this.version, this.base, this.title, this.markdown);
  final int version, base;
  final String title, markdown;
  static bool validContent(String title, String markdown) =>
      title.length <= 180 && utf8.encode(markdown).length <= 300000;
  static PrivateDraftCheckpoint start(KnowledgePrivateDraftState state,
      int base, String title, String markdown) {
    if (!validContent(title, markdown) || state.current?.canEdit != true) {
      throw const FormatException('Invalid draft checkpoint');
    }
    final draft = state.draft;
    if (draft != null &&
        (draft.baseRevision != base ||
            draft.title != title ||
            draft.markdown != markdown)) {
      throw const FormatException('Review existing private draft first');
    }
    return PrivateDraftCheckpoint(state.version, base, title, markdown);
  }

  bool differs(int revision, String nextTitle, String nextBody) =>
      base != revision || title != nextTitle || markdown != nextBody;
  PrivateDraftCheckpoint confirmed(KnowledgePrivateDraftState state,
      int revision, String nextTitle, String nextBody) {
    final draft = state.draft;
    if (state.version != version + 1 ||
        draft == null ||
        draft.baseRevision != revision ||
        draft.title != nextTitle ||
        draft.markdown != nextBody) {
      throw const FormatException('Unconfirmed private checkpoint');
    }
    return PrivateDraftCheckpoint(state.version, revision, nextTitle, nextBody);
  }
}
