/// Presentation rules for programme applications. Authorization and seat
/// allocation are enforced by the institutional server, not these helpers.
class AcademyProgramAdmissions {
  static const statusLabels = <String, String>{
    'pending': 'بانتظار قرار الإدارة',
    'waitlisted': 'في قائمة الانتظار',
    'admitted': 'مقبول في البرنامج',
    'rejected': 'مرفوض',
    'revoked': 'تم سحب القبول',
    'cancelled': 'أُلغي بناءً على طلب الطالب',
  };

  static String statusLabel(String? status) =>
      statusLabels[status] ?? 'لم يُقدم طلب بعد';

  static bool active(String? status) =>
      const {'pending', 'waitlisted', 'admitted'}.contains(status);

  static bool canAdmit(String? status) =>
      status == 'pending' || status == 'waitlisted';

  static bool canReject(String? status) => canAdmit(status);

  static bool canRevoke(String? status) => status == 'admitted';

  static bool canApply(String? status) => !active(status);

  /// A course record may be verified only for an admitted programme applicant.
  /// The server independently checks the cohort, access grant and audit.
  static bool canCheckAcademicRegistration(String? status) =>
      status == 'admitted';

  static const cohortRequestLabels = <String, String>{
    'pending': 'بانتظار مراجعة القسم',
    'cancelled': 'ألغى الطالب طلب الشعبة',
    'declined': 'اعتذر القسم عن طلب الشعبة',
    'staged': 'أُحيل إلى سير اعتماد القسم',
  };

  static const departmentWorkflowLabels = <String, String>{
    'draft': 'مسودة القسم — تحتاج تقديمًا للمراجعة',
    'submitted': 'مرفوعة للمراجع المستقل',
    'approved': 'اعتمدها القسم — تحقق من التسجيل',
    'retired': 'أُلغي التسجيل بالقسم',
  };

  static bool canRequestCohort(
          String? admissionStatus, String? requestStatus) =>
      admissionStatus == 'admitted' &&
      (requestStatus == null ||
          const {'cancelled', 'declined'}.contains(requestStatus));

  static List<Map<String, dynamic>> requestableCohorts(dynamic raw) {
    if (raw is! List) {
      throw const FormatException('Invalid cohort request options');
    }
    final seen = <String>{};
    return raw.map<Map<String, dynamic>>((value) {
      if (value is! Map) {
        throw const FormatException('Invalid cohort request option');
      }
      final row = Map<String, dynamic>.from(value);
      if (row['id'] is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(row['id'] as String) ||
          row['title'] is! String ||
          (row['title'] as String).trim().isEmpty ||
          row['cohortRevision'] is! int ||
          (row['cohortRevision'] as int) < 1 ||
          row['remainingSeats'] is! int ||
          (row['remainingSeats'] as int) < 0 ||
          row['provenance'] != 'approved_internal_department_cohort' ||
          !seen.add(row['id'] as String)) {
        throw const FormatException('Unverified cohort request option');
      }
      return row;
    }).toList();
  }

  /// Reject malformed server options instead of offering guessed cohort IDs.
  /// Server eligibility is still revalidated by registrationStatus on select.
  static List<Map<String, dynamic>> verifiedCohorts(dynamic raw) {
    if (raw is! List) {
      throw const FormatException('Invalid verified cohort response');
    }
    final entries = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final value in raw) {
      if (value is! Map) {
        throw const FormatException('Invalid cohort entry');
      }
      final row = Map<String, dynamic>.from(value);
      final id = row['id'];
      final title = row['title'];
      final revision = row['cohortRevision'];
      if (id is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(id) ||
          title is! String ||
          title.trim().isEmpty ||
          revision is! int ||
          revision < 1 ||
          row['provenance'] != 'approved_internal_department_enrollment' ||
          !seen.add(id)) {
        throw const FormatException('Unverified cohort option');
      }
      entries.add(row);
    }
    return entries;
  }

  /// UI convenience only; the server re-checks identity and capacity.
  static bool canPromote(Map<String, dynamic>? candidate, int seats) =>
      candidate != null &&
      seats > 0 &&
      candidate['studentUid'] is String &&
      candidate['expectedRevision'] is int;
}
