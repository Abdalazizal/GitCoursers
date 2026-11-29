import '../export/safe_csv.dart';

/// Privacy-aware export and audit summaries for the student's activity timeline.
/// Callers must pass the already privacy-masked and filtered events.
class HomeActivityExport {
  static String _cell(Object? value) => SafeCsv.cell(value, singleLine: true);

  static String csv(List<Map<String, dynamic>> visible) {
    final lines = <String>['timestamp,type,title,detail,source,practice_at'];
    for (final event in visible) {
      lines.add([
        event['timestamp'],
        event['type'],
        event['title'],
        event['detail'],
        event['entityId'],
        event['practiceAt'],
      ].map(_cell).join(','));
    }
    // BOM enables Arabic to display correctly in common spreadsheet viewers.
    return '\uFEFF${lines.join('\r\n')}\r\n';
  }

  static Map<String, int> counts(List<Map<String, dynamic>> visible) {
    final result = <String, int>{};
    for (final event in visible) {
      final type = event['type']?.toString() ?? 'other';
      result[type] = (result[type] ?? 0) + 1;
    }
    return result;
  }

  /// Counts only events with parseable timestamps, grouped by local calendar day.
  static Map<String, int> perDay(List<Map<String, dynamic>> visible) {
    final result = <String, int>{};
    for (final event in visible) {
      final parsed = DateTime.tryParse(event['timestamp']?.toString() ?? '');
      if (parsed == null) continue;
      final local = parsed.toLocal();
      final key = '${local.year.toString().padLeft(4, '0')}-'
          '${local.month.toString().padLeft(2, '0')}-'
          '${local.day.toString().padLeft(2, '0')}';
      result[key] = (result[key] ?? 0) + 1;
    }
    return result;
  }
}
