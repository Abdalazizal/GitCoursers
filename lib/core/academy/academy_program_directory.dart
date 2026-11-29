import 'academy_program.dart';
import 'academy_program_admissions.dart';
import '../../app/widgets/academy_search_text.dart';

/// Pure display helpers for the published, server-authorized programme page.
/// Filters and counts apply ONLY to programmes already loaded on this device;
/// the server remains authoritative for admissions, deadlines and capacity.
class AcademyProgramDirectory {
  static const states = <String, String>{
    'open': 'التسجيل متاح',
    'waitlist': 'التسجيل على الانتظار',
    'closed': 'انتهى موعد التسجيل',
    'unconfigured': 'السعة غير معتمدة',
    'unavailable': 'يحتاج مراجعة المواعيد',
  };

  static String stateLabel(Object? value) =>
      states[value] ?? 'تُراجع الحالة عند التقديم';

  static bool mayRequest(Object? state) =>
      state == null || state == 'open' || state == 'waitlist';

  // One shared Arabic search normalizer (accents, tatweel, alef forms,
  // taa marbuta, digit forms) instead of a divergent local copy.
  static String _normalized(Object? value) =>
      AcademySearchText.normalize(value?.toString() ?? '');

  static List<Map<String, dynamic>> visible(
    Iterable<Map<String, dynamic>> programs, {
    String query = '',
    String deliveryMode = 'all',
    String enrollmentState = 'all',
    String sort = 'default',
  }) {
    final terms =
        _normalized(query).split(' ').where((term) => term.isNotEmpty);
    final rows = programs.where((row) {
      if (deliveryMode != 'all' && row['deliveryMode'] != deliveryMode) {
        return false;
      }
      if (enrollmentState != 'all' &&
          row['enrollmentState'] != enrollmentState) {
        return false;
      }
      final haystack = _normalized([
        row['title'],
        row['description'],
        AcademyProgram.deliveryModes[row['deliveryMode']],
      ].join(' '));
      return terms.every(haystack.contains);
    }).toList();
    if (sort == 'start') {
      rows.sort((a, b) => (a['startDate']?.toString() ?? '')
          .compareTo(b['startDate']?.toString() ?? ''));
    } else if (sort == 'title') {
      rows.sort(
          (a, b) => _normalized(a['title']).compareTo(_normalized(b['title'])));
    } else if (sort == 'seats') {
      int seats(Map<String, dynamic> row) =>
          row['remainingSeats'] is int ? row['remainingSeats'] as int : -1;
      rows.sort((a, b) => seats(b).compareTo(seats(a)));
    }
    return rows;
  }

  /// Restricted to already loaded, server-authorized administrative rows.
  /// Never makes privileged rows available to a student or teacher.
  static List<Map<String, dynamic>> visibleApplications(
    Iterable<Map<String, dynamic>> rows, {
    String query = '',
    String status = 'all',
  }) {
    final terms =
        _normalized(query).split(' ').where((term) => term.isNotEmpty);
    return rows.where((row) {
      if (status != 'all' && row['status'] != status) return false;
      final text = _normalized([
        row['studentUid'],
        row['requestedOn'],
        row['lastReason'],
        AcademyProgramAdmissions.statusLabel(row['status']?.toString()),
      ].join(' '));
      return terms.every(text.contains);
    }).toList();
  }

  /// Counts are deliberately scoped to the fetched pages, never a global KPI.
  static Map<String, int> loadedMetrics(List<Map<String, dynamic>> items) => {
        'total': items.length,
        'open': items.where((e) => e['enrollmentState'] == 'open').length,
        'waitlist':
            items.where((e) => e['enrollmentState'] == 'waitlist').length,
        'closed': items.where((e) => e['enrollmentState'] == 'closed').length,
      };
}
