/// Pure lab workflow rules for section 05 (training steps, challenges,
/// solution submissions and attempt log). No automated grading happens here:
/// every submission is stored as pending human review.
class LabWorkflow {
  static const attemptsKey = 'labs_attempts_v1';
  static const submissionsKey = 'labs_submissions_v1';
  static const attemptLimit = 500;
  static const maxSubmissionChars = 20000;
  static const attemptOutcomes = <String>{'passed', 'failed', 'skipped'};
  static const pendingReview = 'pending_review';

  static String? _nonEmpty(Object? raw) {
    final value = raw is String ? raw.trim() : '';
    return value.isEmpty ? null : value;
  }

  /// Steps are ordered by `order` (unique, non-negative int) with unique ids.
  static List<String> validateSteps(List<Map<String, dynamic>> steps) {
    final issues = <String>[];
    final ids = <String>{};
    final orders = <int>{};
    for (final step in steps) {
      final id = _nonEmpty(step['id']);
      final order = step['order'];
      if (id == null || !ids.add(id)) issues.add('خطوة بلا معرف فريد');
      if (order is! int || order < 0 || !orders.add(order)) {
        issues.add('ترتيب خطوة غير صالح أو مكرر');
      }
    }
    return issues;
  }

  /// First step in order that is not yet completed, or null when finished.
  static Map<String, dynamic>? nextStep(
      List<Map<String, dynamic>> steps, Set<String> doneIds) {
    final problems = validateSteps(steps);
    if (problems.isNotEmpty) throw FormatException(problems.first);
    final ordered = [...steps]
      ..sort((a, b) => (a['order'] as int).compareTo(b['order'] as int));
    for (final step in ordered) {
      if (!doneIds.contains(step['id'])) return Map<String, dynamic>.from(step);
    }
    return null;
  }

  /// Appends one attempt. Invalid rows and duplicate ids are refused; the log
  /// keeps only the newest [attemptLimit] entries. Input is never mutated.
  static List<Map<String, dynamic>> recordAttempt(
      List<Map<String, dynamic>> existing, Map<String, dynamic> attempt) {
    final id = _nonEmpty(attempt['id']);
    final labId = _nonEmpty(attempt['labId']);
    final stepId = _nonEmpty(attempt['stepId']);
    final outcome = attempt['outcome'];
    final at = DateTime.tryParse(attempt['at']?.toString() ?? '');
    if (id == null ||
        labId == null ||
        stepId == null ||
        !attemptOutcomes.contains(outcome) ||
        at == null) {
      throw const FormatException('محاولة مختبر غير صالحة');
    }
    if (existing.any((row) => row['id'] == id)) {
      throw const FormatException('محاولة مكررة');
    }
    final List<Map<String, dynamic>> next = [
      ...existing.map((row) => Map<String, dynamic>.from(row)),
      {
        'id': id,
        'labId': labId,
        'stepId': stepId,
        'outcome': outcome,
        'at': at.toUtc().toIso8601String()
      },
    ];
    return next.length > attemptLimit
        ? next.sublist(next.length - attemptLimit)
        : next;
  }

  /// Creates a submission awaiting human review. Empty or oversized text is
  /// refused; the state can never be set to a graded value by this method.
  static Map<String, dynamic> createSubmission({
    required String id,
    required String challengeId,
    required String text,
    required DateTime at,
  }) {
    final cleanId = _nonEmpty(id);
    final cleanChallenge = _nonEmpty(challengeId);
    final body = text.trim();
    if (cleanId == null || cleanChallenge == null || body.isEmpty) {
      throw const FormatException('بيانات الحل غير مكتملة');
    }
    if (body.length > maxSubmissionChars) {
      throw const FormatException('الحل يتجاوز الحد المسموح');
    }
    return {
      'id': cleanId,
      'challengeId': cleanChallenge,
      'text': body,
      'state': pendingReview,
      'submittedAt': at.toUtc().toIso8601String(),
    };
  }

  static List<Map<String, dynamic>> addSubmission(
      List<Map<String, dynamic>> existing, Map<String, dynamic> submission) {
    if (existing.any((row) => row['id'] == submission['id'])) {
      throw const FormatException('حل مكرر');
    }
    return [
      ...existing.map((row) => Map<String, dynamic>.from(row)),
      submission
    ];
  }
}
