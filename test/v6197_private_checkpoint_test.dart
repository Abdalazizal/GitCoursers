import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/private_draft_checkpoint.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_private_share_draft.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_shared_revision.dart';

void main() {
  const current = KnowledgeSharedRevision(
      title: 't',
      markdown: 'base',
      revision: 1,
      canEdit: true,
      isOwner: true,
      role: 'edit');
  test('checkpoint requires exact existing private draft', () {
    const state = KnowledgePrivateDraftState(
        1, KnowledgePrivateShareDraft(1, 't', 'other', 100),
        current: current);
    expect(() => PrivateDraftCheckpoint.start(state, 1, 't', 'local'),
        throwsFormatException);
  });
  test('confirmed result must advance expected version exactly', () {
    final p = PrivateDraftCheckpoint.start(
        const KnowledgePrivateDraftState(0, null, current: current),
        1,
        't',
        'base');
    expect(p.differs(1, 't', 'next'), true);
    final confirmed = p.confirmed(
        const KnowledgePrivateDraftState(
            1, KnowledgePrivateShareDraft(1, 't', 'next', 100)),
        1,
        't',
        'next');
    expect(confirmed.differs(1, 't', 'next'), false);
    expect(
        () => p.confirmed(
            const KnowledgePrivateDraftState(
                2, KnowledgePrivateShareDraft(1, 't', 'next', 100)),
            1,
            't',
            'next'),
        throwsFormatException);
  });
  test('reject read-only or oversized checkpoint', () {
    expect(
        () => PrivateDraftCheckpoint.start(
            const KnowledgePrivateDraftState(0, null), 1, 't', 'x'),
        throwsFormatException);
    expect(
        PrivateDraftCheckpoint.validContent(
            't', List.filled(150001, 'ع').join()),
        false);
  });
}
