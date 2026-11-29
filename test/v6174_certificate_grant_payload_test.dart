import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_certificate_grant_payload.dart';

void main() {
  final token = List.filled(64, 'a').join();
  test('raw grant and versioned QR roundtrip', () {
    final value = AcademyCertificateGrantPayload.encode('school_01', token);
    expect(AcademyCertificateGrantPayload.parse(value, 'school_01'), token);
    expect(AcademyCertificateGrantPayload.parse(token, 'school_01'), token);
  });
  test('reject foreign institution and invalid format', () {
    expect(
        () => AcademyCertificateGrantPayload.parse(
            'SHCA1:school_02:$token', 'school_01'),
        throwsFormatException);
    expect(
        () => AcademyCertificateGrantPayload.parse(
            'https://example.com/$token', 'school_01'),
        throwsFormatException);
    expect(
        () => AcademyCertificateGrantPayload.parse(
            'SHCA2:school_01:$token', 'school_01'),
        throwsFormatException);
  });
}
