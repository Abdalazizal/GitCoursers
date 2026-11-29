/// Links calendar events to already saved offline files in the local library.
/// File bytes remain in library_local_files_v1; calendar never duplicates them.
class CalendarAttachments {
  const CalendarAttachments._();
  static const libraryKey = 'library_local_files_v1';
  static const maxPerEvent = 8;

  static bool valid(Object? raw) {
    if (raw == null) return true; // Legacy events.
    if (raw is! List || raw.length > maxPerEvent) return false;
    final ids = <String>{};
    for (final id in raw) {
      if (id is! String ||
          !RegExp(r'^file_[A-Za-z0-9_-]{1,120}$').hasMatch(id) ||
          !ids.add(id)) {
        return false;
      }
    }
    return true;
  }

  static List<String> linked(Map<String, dynamic> event) {
    final raw = event['attachmentIds'];
    if (raw is! List || !valid(raw)) return const [];
    return raw.cast<String>().toList();
  }

  /// A missing/deleted library file is reported to the user, not recreated.
  static List<String> missingIds(
      Map<String, dynamic> event, List<Map<String, dynamic>> library) {
    final available =
        library.map((row) => row['id']).whereType<String>().toSet();
    return linked(event).where((id) => !available.contains(id)).toList();
  }
}
