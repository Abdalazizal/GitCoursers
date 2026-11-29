class RecoveryInventoryCoverage {
  const RecoveryInventoryCoverage(
      this.verifiedDays, this.newest, this.oldest, this.age);
  final int verifiedDays;
  final String? newest, oldest;
  final int? age;
  factory RecoveryInventoryCoverage.parse(Map m) {
    final days = m['verifiedDays'],
        newest = m['newestNamedDay'],
        oldest = m['oldestNamedDay'],
        age = m['daysSinceNewestNamedDay'];
    bool validDay(dynamic v) =>
        v is String &&
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v) &&
        DateTime.tryParse(v)?.toIso8601String().substring(0, 10) == v;
    if (m['dateBasis'] != 'unauthenticated_filename_utc_day' ||
        days is! int ||
        days < 0 ||
        days > 500) {
      throw const FormatException('invalid coverage');
    }
    if (days == 0) {
      if (newest != null || oldest != null || age != null) {
        throw const FormatException('invalid empty coverage');
      }
      return const RecoveryInventoryCoverage(0, null, null, null);
    }
    if (!validDay(newest) ||
        !validDay(oldest) ||
        age is! int ||
        age < 0 ||
        (newest as String).compareTo(oldest as String) < 0) {
      throw const FormatException('invalid coverage dates');
    }
    return RecoveryInventoryCoverage(days, newest, oldest, age);
  }
}
