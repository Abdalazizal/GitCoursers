import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_signed_certificate_payload.dart';

void main() {
  final token = List.filled(64, 'a').join(),
      signature = List.filled(86, 'b').join();
  test('signed bearer packet roundtrip and institutional binding', () {
    final text = AcademySignedCertificatePayload.encode('school_01', token, {
      'payload': {'institutionId': 'school_01', 'version': 1},
      'signature': signature
    });
    expect(AcademySignedCertificatePayload.parse(text, 'school_01')['token'],
        token);
    expect(() => AcademySignedCertificatePayload.parse(text, 'school_02'),
        throwsFormatException);
  });
  test('reject malformed and oversized packet', () {
    expect(
        () => AcademySignedCertificatePayload.parse(
            'SHCAS1:invalid', 'school_01'),
        throwsFormatException);
    expect(
        () => AcademySignedCertificatePayload.parse(
            'SHCAS1:${List.filled(5000, 'x').join()}', 'school_01'),
        throwsFormatException);
  });
}
