import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_backfill_cleanup_preview.dart';

void main() {
  final hash = List.filled(64, 'a').join();
  Map<String, dynamic> data() => {
        'scope': 'institution_backfill_plan_cleanup',
        'institutionId': 'inst',
        'previewAtMs': 100,
        'digest': hash,
        'skipped': 1,
        'nextCursor': {'id': 'invalid-old-record', 'expiresAtMs': 2},
        'items': [
          {
            'id': hash,
            'digest': hash,
            'expiresAtMs': 1,
            'status': 'complete',
            'pages': 5
          }
        ]
      };
  test('confirmation contains only matching record identifiers and digests',
      () {
    final p = AcademyBackfillCleanupPreview.parse(data(), 'inst');
    expect(p.confirmation('Documented reason')['items'], [
      {'id': hash, 'digest': hash}
    ]);
    expect(p.nextCursor?['id'], 'invalid-old-record');
  });
  test('rejects foreign institution and duplicate rows', () {
    expect(() => AcademyBackfillCleanupPreview.parse(data(), 'other'),
        throwsFormatException);
    final d = data();
    (d['items'] as List).add((d['items'] as List).first);
    expect(() => AcademyBackfillCleanupPreview.parse(d, 'inst'),
        throwsFormatException);
  });
}
