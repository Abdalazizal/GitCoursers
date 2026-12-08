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

  /// Optional text fields an attempt may carry (section_05_item_08 «سجل
  /// المحاولات»: environment, inputs, observation, evidence and errors), and
  /// the links that tie it to a training plan, lesson, skill or challenge.
  static const attemptTextFields = <String>[
    'environment',
    'input',
    'observation',
    'evidence',
    'error',
  ];
  static const attemptLinkFields = <String>[
    'planId',
    'lessonId',
    'skillId',
    'challengeId',
    'retryOf',
  ];
  static const maxAttemptText = 2000;

  /// Appends one attempt. Invalid rows and duplicates are refused: the same
  /// id, or the same lab, step, outcome, time and observation recorded twice.
  /// A retry must point at an earlier failed attempt. When the log is full
  /// the oldest passed or skipped attempt is dropped; failed attempts are
  /// never dropped, so a log full of failures refuses new rows until it is
  /// exported ([exportCsv]) and archived. Input is never mutated.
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
    final row = <String, dynamic>{
      'id': id,
      'labId': labId,
      'stepId': stepId,
      'outcome': outcome,
      'at': at.toUtc().toIso8601String(),
    };
    for (final field in [...attemptTextFields, ...attemptLinkFields]) {
      final value = attempt[field];
      if (value == null) continue;
      if (value is! String || value.length > maxAttemptText) {
        throw FormatException('حقل غير صالح في المحاولة: $field');
      }
      final clean = value.trim();
      if (clean.isNotEmpty) row[field] = clean;
    }
    if (existing.any((r) => r['id'] == id)) {
      throw const FormatException('محاولة مكررة');
    }
    if (existing.any((r) => _fingerprint(r) == _fingerprint(row))) {
      throw const FormatException(
          'محاولة مكررة: سُجلت النتيجة نفسها في الوقت نفسه');
    }
    final retryOf = row['retryOf'];
    if (retryOf != null &&
        !existing.any((r) => r['id'] == retryOf && r['outcome'] == 'failed')) {
      throw const FormatException(
          'إعادة التجربة يجب أن تشير إلى محاولة فاشلة مسجلة');
    }
    final next = <Map<String, dynamic>>[
      ...existing.map((r) => Map<String, dynamic>.from(r)),
      row,
    ];
    while (next.length > attemptLimit) {
      final drop = next.indexWhere((r) => r['outcome'] != 'failed');
      // Never drop a failure, and never "accept" the new row by dropping it.
      if (drop < 0 || drop == next.length - 1) {
        throw const FormatException(
            'السجل ممتلئ بمحاولات فاشلة لا تُحذف تلقائيًا؛ صدّر السجل ثم أرشفه قبل إضافة المزيد.');
      }
      next.removeAt(drop);
    }
    return next;
  }

  static String _fingerprint(Map<String, dynamic> r) => [
        r['labId'],
        r['stepId'],
        r['outcome'],
        r['at'],
        r['observation'] ?? '',
      ].join('\u0001');

  /// Failed attempts that have no later retry recorded against them.
  static List<Map<String, dynamic>> openFailures(
      List<Map<String, dynamic>> attempts) {
    final retried = {for (final r in attempts) r['retryOf']};
    return [
      for (final r in attempts)
        if (r['outcome'] == 'failed' && !retried.contains(r['id'])) r
    ];
  }

  static const csvColumns = <String>[
    'id',
    'at',
    'labId',
    'stepId',
    'outcome',
    'planId',
    'lessonId',
    'skillId',
    'challengeId',
    'retryOf',
    'environment',
    'input',
    'observation',
    'evidence',
    'error',
  ];

  /// The whole log as CSV (UTF-8 with BOM so spreadsheet apps read Arabic).
  static String exportCsv(List<Map<String, dynamic>> attempts) {
    String cell(Object? value) {
      final text = value?.toString() ?? '';
      final safe = RegExp(r'^[=+\-@]').hasMatch(text) ? "'$text" : text;
      return '"${safe.replaceAll('"', '""')}"';
    }

    return '\uFEFF${[
      csvColumns.join(','),
      for (final r in attempts) csvColumns.map((c) => cell(r[c])).join(','),
    ].join('\r\n')}\r\n';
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
