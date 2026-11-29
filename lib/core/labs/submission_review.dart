/// Teacher review of lab submissions for section 05 (default decision: review
/// is human only). The system never assigns a grade on its own.
class SubmissionReview {
  static const decisions = <String>{'approved', 'needs_revision'};

  /// Moves a submission from pending_review to a reviewed state. A reviewer id
  /// is required, and a "needs_revision" decision requires a note.
  static Map<String, dynamic> decide(
    Map<String, dynamic> submission, {
    required String decision,
    required String reviewerId,
    String note = '',
    required DateTime at,
  }) {
    if (submission['state'] != 'pending_review') {
      throw StateError('هذا الحل ليس بانتظار المراجعة');
    }
    final reviewer = reviewerId.trim();
    if (reviewer.isEmpty) throw const FormatException('معرّف المراجع مطلوب');
    if (!decisions.contains(decision)) {
      throw const FormatException('قرار مراجعة غير معروف');
    }
    final cleanNote = note.trim();
    if (decision == 'needs_revision' && cleanNote.isEmpty) {
      throw const FormatException('اكتب ملاحظة توضح ما يحتاج تعديلاً');
    }
    if (cleanNote.length > 2000) {
      throw const FormatException('الملاحظة طويلة جداً');
    }
    return {
      ...submission,
      'state': decision,
      'reviewerId': reviewer,
      'reviewNote': cleanNote,
      'reviewedAt': at.toUtc().toIso8601String(),
    };
  }
}
