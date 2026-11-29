import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/security/access_policy.dart';

void main() {
  test('local editing requires opt-in and does not bypass remote mode', () {
    expect(
        AccessPolicy.canEditCatalog(
            connectedAdmin: false,
            offlineMode: true,
            localOwnerConfirmed: false),
        isFalse);
    expect(
        AccessPolicy.canEditCatalog(
            connectedAdmin: false,
            offlineMode: true,
            localOwnerConfirmed: true),
        isTrue);
    expect(
        AccessPolicy.canEditCatalog(
            connectedAdmin: false,
            offlineMode: false,
            localOwnerConfirmed: true),
        isFalse);
  });
  test('offline mode cannot change shared catalogue structure', () {
    expect(AccessPolicy.offline.canManageSections, isFalse);
    expect(AccessPolicy.offline.isOffline, isTrue);
  });
  test('unverified email never gets catalogue administration', () {
    expect(
        AccessPolicy.authenticated(role: 'admin', emailVerified: false)
            .canManageSections,
        isFalse);
  });
  test('unknown and untrusted roles do not grant admin access', () {
    for (final role in <Object?>[
      null,
      'student',
      'teacher',
      'Admin',
      1,
      true
    ]) {
      expect(
          AccessPolicy.authenticated(role: role, emailVerified: true)
              .canManageSections,
          isFalse);
    }
  });
  test('verified admin claim grants the UI administration capability', () {
    final access =
        AccessPolicy.authenticated(role: 'admin', emailVerified: true);
    expect(access.canManageSections, isTrue);
    expect(access.isOffline, isFalse);
  });
}
