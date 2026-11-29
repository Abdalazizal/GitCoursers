/// Canonical curriculum duration in seconds; legacy minutes are read only as fallback.
class AcademyDuration {
  static int seconds(Map<String, dynamic> item) {
    final exact = item['durationSeconds'];
    if (exact != null) return exact is int && exact > 0 ? exact : 0;
    final minutes = item['durationMinutes'];
    return minutes is int && minutes > 0 ? minutes * 60 : 0;
  }

  static int legacyMinutes(int seconds) =>
      seconds <= 0 ? 0 : (seconds + 59) ~/ 60;

  static String format(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remaining = seconds % 60;
    if (hours > 0) return '$hours س $minutes د $remaining ث';
    if (minutes > 0) return '$minutes د $remaining ث';
    return '$remaining ث';
  }
}
