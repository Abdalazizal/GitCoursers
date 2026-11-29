import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

import '../storage/local_store.dart';

/// Local app lock settings (this device only; never synchronised).
@immutable
class AppLockSettings {
  const AppLockSettings({this.enabled = false, this.lockAfterSeconds = 0});
  final bool enabled;

  /// Seconds in the background before the lock applies again; 0 = always.
  final int lockAfterSeconds;

  static const key = 'app_lock_settings_v1';
  static const delays = <int, String>{
    0: 'فورًا عند كل عودة',
    60: 'بعد دقيقة في الخلفية',
    300: 'بعد خمس دقائق في الخلفية',
  };

  /// Unknown or damaged values fall back to "off" with a valid delay, never
  /// to a state that would lock the user out without a way to authenticate.
  static AppLockSettings read(LocalStore store) {
    try {
      final raw = store.read(key);
      if (raw == null) return const AppLockSettings();
      final map = jsonDecode(raw);
      if (map is! Map) return const AppLockSettings();
      final delay = map['lockAfterSeconds'];
      return AppLockSettings(
          enabled: map['enabled'] == true,
          lockAfterSeconds:
              delay is int && delays.containsKey(delay) ? delay : 0);
    } catch (_) {
      return const AppLockSettings();
    }
  }

  Future<void> save(LocalStore store) => store.write(key,
      jsonEncode({'enabled': enabled, 'lockAfterSeconds': lockAfterSeconds}));

  AppLockSettings copyWith({bool? enabled, int? lockAfterSeconds}) =>
      AppLockSettings(
          enabled: enabled ?? this.enabled,
          lockAfterSeconds: lockAfterSeconds ?? this.lockAfterSeconds);

  /// Whether the app must show the lock now.
  static bool shouldLock(
      {required AppLockSettings settings,
      required bool coldStart,
      DateTime? backgroundedAt,
      required DateTime now}) {
    if (!settings.enabled) return false;
    if (coldStart) return true;
    if (backgroundedAt == null) return false;
    return now.difference(backgroundedAt).inSeconds >=
        settings.lockAfterSeconds;
  }
}

/// What the device can do.
@immutable
class DeviceAuthSupport {
  const DeviceAuthSupport(
      {required this.supported,
      this.fingerprint = false,
      this.face = false,
      this.other = false});
  static const none = DeviceAuthSupport(supported: false);

  /// A device credential or biometric exists (the lock can be enabled).
  final bool supported;
  final bool fingerprint, face;

  /// Iris or a biometric the platform reports only as strong/weak.
  final bool other;
}

/// Device authentication, replaceable in tests.
abstract class DeviceAuthenticator {
  Future<DeviceAuthSupport> support();

  /// True only when the user passed the device check.
  Future<bool> authenticate(String reason);
}

/// `local_auth`: biometrics with the device PIN/pattern as fallback, so a
/// failed fingerprint or face never locks the user out of their own data.
class LocalAuthAuthenticator implements DeviceAuthenticator {
  LocalAuthAuthenticator([LocalAuthentication? auth])
      : _auth = auth ?? LocalAuthentication();
  final LocalAuthentication _auth;

  @override
  Future<DeviceAuthSupport> support() async {
    if (kIsWeb) return DeviceAuthSupport.none;
    try {
      if (!await _auth.isDeviceSupported()) return DeviceAuthSupport.none;
      final kinds = await _auth.getAvailableBiometrics();
      return DeviceAuthSupport(
          supported: true,
          fingerprint: kinds.contains(BiometricType.fingerprint),
          face: kinds.contains(BiometricType.face),
          other: kinds.any((k) =>
              k == BiometricType.iris ||
              k == BiometricType.strong ||
              k == BiometricType.weak));
    } catch (_) {
      return DeviceAuthSupport.none;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    if (kIsWeb) return false;
    try {
      return await _auth.authenticate(
          localizedReason: reason, persistAcrossBackgrounding: true);
    } catch (_) {
      return false;
    }
  }
}
