import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/local_share_draft/snapshot.dart';
import 'package:smart_horizons_academy/core/knowledge/local_share_draft/cipher.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_shared_revision.dart';

void main() {
  const current = KnowledgeSharedRevision(
      title: 'base',
      markdown: 'body',
      revision: 3,
      canEdit: true,
      isOwner: false,
      role: 'edit');
  final snapshot =
      LocalShareDraftSnapshot.capture(current, 'draft', 'private content');
  test('valid snapshot round trip and base check', () {
    expect(
        LocalShareDraftSnapshot.parse(snapshot.toJson())
            .sameContent(current, 'draft', 'private content'),
        isTrue);
    expect(snapshot.restoreBase(current).revision, 3);
  });
  test('same revision with different base is rejected', () {
    const other = KnowledgeSharedRevision(
        title: 'other',
        markdown: 'body',
        revision: 3,
        canEdit: true,
        isOwner: false,
        role: 'edit');
    expect(() => snapshot.restoreBase(other), throwsFormatException);
  });
  test('downgrade blocks restore', () {
    const other = KnowledgeSharedRevision(
        title: 'base',
        markdown: 'body',
        revision: 4,
        canEdit: false,
        isOwner: false,
        role: 'read');
    expect(() => snapshot.restoreBase(other), throwsFormatException);
  });
  test('cipher never stores plaintext and uses fresh nonce', () async {
    final cipher = await LocalShareDraftCipher.derive(
        'long-test-password', 'uid', 'share');
    final a = await cipher.seal(snapshot), b = await cipher.seal(snapshot);
    expect(a, isNot(contains('private content')));
    expect(a, isNot(b));
    expect((await cipher.open(a)).markdown, snapshot.markdown);
  });
  test('different account or share cannot open ciphertext', () async {
    final c = await LocalShareDraftCipher.derive(
        'long-test-password', 'uid', 'share');
    final raw = await c.seal(snapshot);
    final other = await LocalShareDraftCipher.derive(
        'long-test-password', 'other', 'share',
        existing: raw);
    await expectLater(other.open(raw), throwsA(anything));
  });
}
