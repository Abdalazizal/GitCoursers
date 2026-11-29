/// Exact duration arithmetic for new records, with backward compatibility for
/// legacy records that only contain integer minutes.
class StudyDuration {
  static int seconds(Map<String, dynamic> row,
      {String minutesKey = 'minutes'}) {
    final exact = row['durationSeconds'];
    if (exact != null) return exact is int && exact > 0 ? exact : 0;
    final legacy = row[minutesKey];
    return legacy is int && legacy > 0 ? legacy * 60 : 0;
  }

  /// Human-readable exact duration, never rounding partial minutes away.
  static String label(int seconds) {
    if (seconds <= 0) return '0 ثانية';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remaining = seconds % 60;
    return [
      if (hours > 0) '$hours ساعة',
      if (minutes > 0) '$minutes دقيقة',
      if (remaining > 0) '$remaining ثانية',
    ].join(' و');
  }

  static int roundedMinutes(int seconds) =>
      seconds <= 0 ? 0 : (seconds + 59) ~/ 60;

  /// Keep the exact value canonical and derive legacy minutes only at boundaries.
  static Map<String, dynamic> normalized(Map<String, dynamic> record,
      {String minutesKey = 'minutes'}) {
    final exact = seconds(record, minutesKey: minutesKey);
    if (exact < 1) throw const FormatException('Invalid study duration');
    return {
      ...record,
      'durationSeconds': exact,
      minutesKey: roundedMinutes(exact)
    };
  }

  static double preciseMinutes(int seconds) => seconds / 60.0;
  static String clock(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}
