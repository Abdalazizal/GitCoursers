import 'home_hub.dart';

/// Rules for shortcuts opened from the phone's launcher. Only these actions can
/// be started from outside the app; anything else is ignored.
class HomeLaunchShortcut {
  static const scheme = 'smarthorizons';
  static const host = 'shortcut';
  static const allowed = <String>{
    'add_task',
    'search',
    'open_lesson',
    'dashboard'
  };

  /// Returns the shortcut ID when [raw] is a launchable known action, otherwise null.
  static String? validId(Object? raw) {
    if (raw is! String || !allowed.contains(raw)) return null;
    return HomeHub.shortcutIds.contains(raw) ? raw : null;
  }
}
