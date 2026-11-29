class LearningDeliveryPreferences {
  LearningDeliveryPreferences.fromMap(Map<String, dynamic> data)
      : revision = data['revision'] as int,
        push = data['push'] as bool,
        email = data['email'] as bool,
        pushAllowed = data['pushAllowed'] as bool,
        emailAllowed = data['emailAllowed'] as bool,
        emailNeedsConsent = data['emailNeedsConsent'] as bool,
        verifiedEmailAvailable = data['verifiedEmailAvailable'] as bool {
    if (revision < 0 || emailNeedsConsent && !email) {
      throw const FormatException('invalid preferences');
    }
  }
  final int revision;
  final bool push,
      email,
      pushAllowed,
      emailAllowed,
      emailNeedsConsent,
      verifiedEmailAvailable;
}

class LearningDeliveryDevice {
  LearningDeliveryDevice.fromMap(Map<String, dynamic> data)
      : id = data['recordId'] as String,
        platform = data['platform'] as String,
        active = data['active'] as bool {
    if (!RegExp(r'^[a-f0-9]{56}$').hasMatch(id) ||
        !const {'android', 'web', 'ios'}.contains(platform)) {
      throw const FormatException('invalid device');
    }
  }
  final String id, platform;
  final bool active;
}
