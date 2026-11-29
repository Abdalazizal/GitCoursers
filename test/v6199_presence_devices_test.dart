import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_share_presence.dart';

void main() {
  Map<String, dynamic> signal([int? count]) => {
        'ttlMs': 45000,
        'peer': {
          'role': 'recipient',
          'active': true,
          'mode': 'editing',
          'remainingMs': 2000,
          if (count != null) 'sessionCount': count
        }
      };
  test('legacy and modern aggregate presence', () {
    expect(KnowledgeSharePresence.parse(signal()).sessionCount, 1);
    expect(KnowledgeSharePresence.parse(signal(8)).sessionCount, 8);
  });
  test('rejects invalid session counts', () {
    expect(
        () => KnowledgeSharePresence.parse(signal(0)), throwsFormatException);
    expect(
        () => KnowledgeSharePresence.parse(signal(9)), throwsFormatException);
  });
}
