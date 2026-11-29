class AcademyReportSchedulerMonitor {
  final int? lastTickMs;
  final Map<String, int> stats;
  const AcademyReportSchedulerMonitor._(this.lastTickMs, this.stats);
  static const keys = [
    'scanned',
    'saved',
    'partial',
    'failed',
    'stale',
    'skipped',
    'invalid'
  ];
  static const labels = {
    'scanned': 'السجلات المفحوصة',
    'saved': 'حفظ مكتمل',
    'partial': 'حفظ جزئي',
    'failed': 'إخفاق',
    'stale': 'حجز مبطل',
    'skipped': 'تجاوز',
    'invalid': 'سجل غير صالح'
  };
  static AcademyReportSchedulerMonitor parse(
      Map data, String institution, int days) {
    final m = data['monitor'];
    if (data['scope'] != 'institution_report_schedule' ||
        data['institutionId'] != institution ||
        data['days'] != days ||
        m is! Map ||
        m['lastTickMs'] != null &&
            (m['lastTickMs'] is! int || m['lastTickMs'] < 0) ||
        m['stats'] is! Map) {
      throw const FormatException('scheduler monitor');
    }
    final raw = m['stats'] as Map;
    final counts = <String, int>{};
    for (final k in keys) {
      final n = raw[k];
      if (n is! int || n < 0 || n > 3) {
        throw const FormatException('scheduler count');
      }
      counts[k] = n;
    }
    if (keys.skip(1).fold(0, (n, k) => n + counts[k]!) != counts['scanned']) {
      throw const FormatException('scheduler totals');
    }
    return AcademyReportSchedulerMonitor._(
        m['lastTickMs'] as int?, Map.unmodifiable(counts));
  }
}
