import 'dart:math';

/// A random identifier for this installation, and the kind of platform it runs on.
/// It is created once, stored locally, and written onto each plan change, so the
/// activity log can say which installation made a change. There are no accounts in
/// this offline-first app, so it does not identify a person.
class HomeDeviceIdentity {
  static const key = 'home_device_identity_v1';
  static const platforms = {'android', 'web', 'desktop', 'other'};
  static final _idPattern = RegExp(r'^[a-f0-9]{16,64}$');

  /// The first valid stored identity, or null when none exists or the stored value is damaged.
  static Map<String, String>? fromRecords(List<Map<String, dynamic>> rows) {
    for (final row in rows) {
      final id = row['deviceId'];
      final platform = row['platform'];
      if (id is String &&
          _idPattern.hasMatch(id) &&
          platform is String &&
          platforms.contains(platform)) {
        return {'deviceId': id, 'platform': platform};
      }
    }
    return null;
  }

  /// A new identity from [random]. Pass a seeded Random in tests.
  static Map<String, String> create(Random random, String platform) {
    if (!platforms.contains(platform)) {
      throw const FormatException('منصة غير معروفة');
    }
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return {'deviceId': buffer.toString(), 'platform': platform};
  }

  static String platformLabel(String? platform) => switch (platform) {
        'android' => 'أندرويد',
        'web' => 'الويب',
        'desktop' => 'سطح المكتب',
        'other' => 'جهاز آخر',
        _ => 'غير معروف',
      };

  /// Short form of the identifier for display, so the full value stays out of the screen.
  static String shortId(String? id) =>
      id == null || id.length < 8 ? '' : id.substring(0, 8);
}
