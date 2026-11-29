import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_certificate_print.dart';

void main() {
  final verified = {
    'scope': 'internal_completion_certificate_not_accreditation',
    'status': 'verified',
    'certificate': {
      'status': 'active',
      'courseTitle': 'البرمجة',
      'lessonCount': 24,
      'completedOn': '2026-11-20',
      'issuedAtMs': 1800000000000,
      'code': 'private-code',
      'studentUid': 'private-uid'
    }
  };
  test('print snapshot excludes secret and account ID', () {
    final s = AcademyCertificatePrint.text(
        verified, 'school_01', DateTime.utc(2026, 11, 26));
    expect(s, contains('البرمجة'));
    expect(s, contains('24'));
    expect(s, isNot(contains('private-code')));
    expect(s, isNot(contains('private-uid')));
  });
  test('stale verification never exports', () {
    expect(
        () => AcademyCertificatePrint.text({...verified, 'status': 'stale'},
            'school_01', DateTime.utc(2026, 11, 26)),
        throwsFormatException);
  });
}
