import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_private_share_draft.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_share_edit_receipt.dart';

void main() {
  Map<String, dynamic> rev(int n) => {
        'revision': n,
        'title': 'عنوان',
        'markdown': 'نص',
        'role': 'edit',
        'canEdit': true,
        'isOwner': false
      };
  Map<String, dynamic> state() => {
        'version': 1,
        'draft': {
          'baseRevision': 1,
          'title': '',
          'markdown': 'مسودة',
          'updatedAtMs': 1234
        },
        'base': rev(1),
        'current': rev(2)
      };
  test('draft preserves empty title and original base', () {
    final r = KnowledgePrivateDraftState.parse(state(), reading: true);
    expect(r.draft!.title, '');
    expect(r.base!.revision, 1);
    expect(r.current!.revision, 2);
  });
  test('missing history is explicit', () {
    expect(
        KnowledgePrivateDraftState.parse({...state(), 'base': null},
                reading: true)
            .base,
        isNull);
  });
  test('mismatched base and no editing access are rejected', () {
    expect(
        () => KnowledgePrivateDraftState.parse({...state(), 'base': rev(2)},
            reading: true),
        throwsFormatException);
    expect(
        () => KnowledgePrivateDraftState.parse({
              ...state(),
              'current': {...rev(2), 'canEdit': false}
            }, reading: true),
        throwsFormatException);
  });
  test('receipt validates operation id and revision', () {
    final id = KnowledgeShareEditReceipt.newOperationId();
    expect(id, hasLength(32));
    final r = KnowledgeShareEditReceipt.parse({
      'sequence': 1,
      'operationId': id,
      'resultRevision': 2,
      'currentRevision': 3
    });
    expect(r.matchesCurrent, false);
    expect(
        () => KnowledgeShareEditReceipt.parse({
              'sequence': 1,
              'operationId': id,
              'resultRevision': 4,
              'currentRevision': 3
            }),
        throwsFormatException);
  });
  test('empty receipt is valid only with null operation and result', () {
    expect(
        KnowledgeShareEditReceipt.parse({
          'sequence': 0,
          'operationId': null,
          'resultRevision': null,
          'currentRevision': 1
        }).sequence,
        0);
    expect(
        () => KnowledgeShareEditReceipt.parse({
              'sequence': 0,
              'operationId': 'x',
              'resultRevision': 1,
              'currentRevision': 1
            }),
        throwsFormatException);
  });
}
