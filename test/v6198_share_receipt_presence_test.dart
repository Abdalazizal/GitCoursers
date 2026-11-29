import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_receipt_history.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_share_presence.dart';

Map<String, dynamic> receipt(int seq) => {
      'sequence': seq,
      'operationId': seq.toRadixString(16).padLeft(32, '0'),
      'resultRevision': seq
    };
Map<String, dynamic> page() => {
      'currentRevision': 12,
      'retained': 12,
      'items': List.generate(10, (i) => receipt(12 - i)),
      'nextCursor': 3
    };
void main() {
  test('receipt history preserves older proof', () {
    final h = KnowledgeReceiptHistory.parse(page());
    expect(h.items.last.sequence, 3);
    expect(h.items.last.matchesCurrent, isFalse);
    expect(h.nextCursor, 3);
  });
  test('duplicate revision sequence rejected', () {
    final p = page();
    p['items'][1] = receipt(12);
    expect(() => KnowledgeReceiptHistory.parse(p), throwsFormatException);
  });
  test('future cursor overlap rejected', () {
    expect(() => KnowledgeReceiptHistory.parse(page(), before: 12),
        throwsFormatException);
  });
  test('malformed cursor rejected', () {
    expect(() => KnowledgeReceiptHistory.parse(page()..['nextCursor'] = 4),
        throwsFormatException);
  });
  test('presence accepts bounded editing signal', () {
    final p = KnowledgeSharePresence.parse({
      'ttlMs': 45000,
      'peer': {
        'role': 'recipient',
        'active': true,
        'mode': 'editing',
        'remainingMs': 1000
      }
    });
    expect(p.active, isTrue);
    expect(p.remainingMs, 1000);
  });
  test('inactive presence carries no document state', () {
    expect(
        KnowledgeSharePresence.parse({
          'ttlMs': 45000,
          'peer': {'role': 'owner', 'active': false}
        }).remainingMs,
        0);
  });
  test('presence rejects payload expansion', () {
    expect(
        () => KnowledgeSharePresence.parse({
              'ttlMs': 45000,
              'peer': {'role': 'owner', 'active': false, 'text': 'private'}
            }),
        throwsFormatException);
  });
  test('presence rejects expired or oversized ttl', () {
    for (final ms in [0, 45001]) {
      expect(
          () => KnowledgeSharePresence.parse({
                'ttlMs': 45000,
                'peer': {
                  'role': 'owner',
                  'active': true,
                  'mode': 'viewing',
                  'remainingMs': ms
                }
              }),
          throwsFormatException);
    }
  });
}
