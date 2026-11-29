/// True chronological ordering for the locally recorded Home activity stream.
/// Timestamps can be UTC (journal) or device-local (older learning records).
/// Comparing strings sorts different offsets incorrectly.
class HomeActivityChronology {
  static List<Map<String, dynamic>> newestFirst(
      Iterable<Map<String, dynamic>> rows) {
    final stamped =
        <({int position, DateTime instant, Map<String, dynamic> row})>[];
    var position = 0;
    for (final row in rows) {
      final value = row['timestamp'];
      final parsed = value is String ? DateTime.tryParse(value) : null;
      if (parsed != null) {
        stamped.add((position: position, instant: parsed, row: row));
      }
      position++;
    }
    stamped.sort((a, b) {
      final time = b.instant.compareTo(a.instant);
      return time != 0 ? time : a.position.compareTo(b.position);
    });
    return [for (final item in stamped) item.row];
  }
}
