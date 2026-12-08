import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'lab_challenges.dart';
import 'lab_workflow.dart';

/// Training plans for section_05_item_05 «خطوات التدريب».
///
/// A plan belongs to one curriculum lesson and one target skill. Each step
/// has its inputs, the observation to expect and a success criterion. Every
/// execution of a step is written to the attempt log with the plan's lesson
/// and skill copied onto it, so the log always says what was practised.
abstract final class LabPlans {
  static const key = 'labs_plans_v1';
  static const maxSteps = 20, maxText = 600, maxTitle = 160;

  /// One step per line: «العنوان | المدخلات | المشاهدة المتوقعة | معيار النجاح».
  static List<Map<String, dynamic>> parseSteps(String text) {
    final out = <Map<String, dynamic>>[];
    for (final line in const LineSplitter().convert(text)) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|').map((p) => p.trim()).toList();
      out.add({
        'id': 'step_${out.length + 1}',
        'order': out.length,
        'title': parts[0],
        'input': parts.length > 1 ? parts[1] : '',
        'expected': parts.length > 2 ? parts[2] : '',
        'criterion': parts.length > 3 ? parts.sublist(3).join(' | ') : '',
      });
    }
    return out;
  }

  static String stepLines(Map<String, dynamic> plan) => [
        for (final step in steps(plan))
          [
            step['title'],
            step['input'] ?? '',
            step['expected'] ?? '',
            step['criterion'] ?? '',
          ].join(' | ')
      ].join('\n');

  static List<Map<String, dynamic>> steps(Map<String, dynamic> plan) {
    final rows = [
      for (final s in (plan['steps'] as List? ?? const []))
        if (s is Map) Map<String, dynamic>.from(s)
    ]..sort((a, b) => (a['order'] as int).compareTo(b['order'] as int));
    return rows;
  }

  static List<String> validate(Map<String, dynamic> plan) {
    final issues = <String>[];
    String text(Object? v) => v is String ? v.trim() : '';
    if (text(plan['id']).isEmpty) issues.add('خطة بلا معرّف');
    final title = text(plan['title']);
    if (title.isEmpty || title.length > maxTitle) {
      issues.add('عنوان الخطة مطلوب (حتى $maxTitle حرفًا)');
    }
    if (text(plan['lessonId']).isEmpty) {
      issues.add('اربط الخطة بدرس من المنهج');
    }
    if (text(plan['skillId']).isEmpty) {
      issues.add('اربط الخطة بالمهارة المستهدفة');
    }
    final list = plan['steps'];
    if (list is! List || list.isEmpty || list.length > maxSteps) {
      issues.add('أضف من خطوة إلى $maxSteps خطوة');
      return issues;
    }
    final rows = [
      for (final s in list)
        if (s is Map) Map<String, dynamic>.from(s)
    ];
    issues.addAll(LabWorkflow.validateSteps(rows));
    for (final step in rows) {
      if (text(step['title']).isEmpty) issues.add('خطوة بلا عنوان');
      if (text(step['criterion']).isEmpty) {
        issues.add('حدد معيار نجاح الخطوة: ${text(step['title'])}');
      }
      for (final f in const ['title', 'input', 'expected', 'criterion']) {
        if ((step[f]?.toString().length ?? 0) > maxText) {
          issues.add('نص طويل جدًا في الخطوة: ${text(step['title'])}');
        }
      }
    }
    return issues;
  }

  static Map<String, dynamic> create(
      {required String id,
      required String title,
      required String lessonId,
      required String lessonTitle,
      required String skillId,
      required String skillTitle,
      required String objective,
      required List<Map<String, dynamic>> steps,
      required DateTime now,
      Map<String, dynamic>? previous}) {
    final at = now.toUtc().toIso8601String();
    final plan = <String, dynamic>{
      'id': id,
      'title': title.trim(),
      'lessonId': lessonId,
      'lessonTitle': lessonTitle,
      'skillId': skillId,
      'skillTitle': skillTitle,
      'objective': objective.trim(),
      'steps': steps,
      'archived': previous?['archived'] == true,
      'revision': ((previous?['revision'] as int?) ?? 0) + 1,
      'createdAt': previous?['createdAt'] ?? at,
      'updatedAt': at,
    };
    final issues = validate(plan);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return plan;
  }

  /// Attempts recorded for [plan], oldest first.
  static List<Map<String, dynamic>> attemptsOf(
          Map<String, dynamic> plan, List<Map<String, dynamic>> attempts) =>
      [
        for (final a in attempts)
          if (a['planId'] == plan['id']) a
      ];

  /// Step ids with at least one passed execution.
  static Set<String> passedSteps(
          Map<String, dynamic> plan, List<Map<String, dynamic>> attempts) =>
      {
        for (final a in attemptsOf(plan, attempts))
          if (a['outcome'] == 'passed') a['stepId'].toString()
      };

  /// The first step without a passed execution, or null when all passed.
  static Map<String, dynamic>? nextStep(
      Map<String, dynamic> plan, List<Map<String, dynamic>> attempts) {
    final done = passedSteps(plan, attempts);
    for (final step in steps(plan)) {
      if (!done.contains(step['id'])) return step;
    }
    return null;
  }

  /// An attempt-log row for one execution of [step]. The plan's lesson and
  /// skill are copied onto the row; an execution cannot exist without them.
  static Map<String, dynamic> execution(
      {required Map<String, dynamic> plan,
      required Map<String, dynamic> step,
      required String id,
      required String outcome,
      required DateTime at,
      String observation = '',
      String evidence = '',
      String environment = '',
      String error = '',
      String? retryOf}) {
    if (validate(plan).isNotEmpty) {
      throw const FormatException('الخطة غير مكتملة؛ لا تُسجل تنفيذات عليها');
    }
    if (!steps(plan).any((s) => s['id'] == step['id'])) {
      throw const FormatException('الخطوة ليست من هذه الخطة');
    }
    if (outcome == 'passed' && observation.trim().isEmpty) {
      throw const FormatException('اكتب ما شاهدته عند نجاح الخطوة');
    }
    if (outcome == 'failed' &&
        error.trim().isEmpty &&
        observation.trim().isEmpty) {
      throw const FormatException('اكتب الخطأ أو ما شاهدته عند الفشل');
    }
    return {
      'id': id,
      'labId': plan['id'],
      'planId': plan['id'],
      'stepId': step['id'],
      'lessonId': plan['lessonId'],
      'skillId': plan['skillId'],
      'outcome': outcome,
      'at': at.toUtc().toIso8601String(),
      'input': step['input']?.toString() ?? '',
      'observation': observation,
      'evidence': evidence,
      'environment': environment,
      'error': error,
      if (retryOf != null) 'retryOf': retryOf,
    };
  }
}

/// Challenges written by a teacher or learner (section_05_item_04), stored
/// next to the built-in samples.
abstract final class LabChallengeStore {
  static const key = 'labs_challenges_v1';

  static LabChallenge fromRow(Map<String, dynamic> row) => LabChallenge(
      id: row['id'].toString(),
      title: row['title']?.toString() ?? '',
      scenario: row['scenario']?.toString() ?? '',
      level: row['level']?.toString() ?? 'beginner',
      hints: [
        for (final h in (row['hints'] as List? ?? const [])) h.toString()
      ],
      timeLimitMinutes:
          row['timeLimitMinutes'] is int ? row['timeLimitMinutes'] as int : 30,
      acceptanceTests: [
        for (final t in (row['acceptanceTests'] as List? ?? const []))
          t.toString()
      ],
      lessonId: row['lessonId']?.toString() ?? '',
      skillId: row['skillId']?.toString() ?? '',
      rubric: [
        for (final r in (row['rubric'] as List? ?? const []))
          if (r is Map) Map<String, dynamic>.from(r)
      ],
      sample: false);

  static Map<String, dynamic> toRow(LabChallenge c,
          {required DateTime now, Map<String, dynamic>? previous}) =>
      {
        'id': c.id,
        'title': c.title.trim(),
        'scenario': c.scenario.trim(),
        'level': c.level,
        'hints': c.hints,
        'timeLimitMinutes': c.timeLimitMinutes,
        'acceptanceTests': c.acceptanceTests,
        'lessonId': c.lessonId,
        'skillId': c.skillId,
        'rubric': c.rubric,
        'archived': previous?['archived'] == true,
        'revision': ((previous?['revision'] as int?) ?? 0) + 1,
        'createdAt': previous?['createdAt'] ?? now.toUtc().toIso8601String(),
        'updatedAt': now.toUtc().toIso8601String(),
      };

  /// Validation of an authored challenge, including its rubric.
  static List<String> validate(LabChallenge c) => [
        ...LabChallenges.validate(c),
        ...LabRubric.validateCriteria(c.rubric),
      ];

  /// «معيار | نقاط» per line; a line without points counts 2.
  static List<Map<String, dynamic>> parseRubric(String text) {
    final out = <Map<String, dynamic>>[];
    for (final line in const LineSplitter().convert(text)) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|').map((p) => p.trim()).toList();
      out.add({
        'id': 'c${out.length + 1}',
        'title': parts[0],
        'points': parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 2,
      });
    }
    return out;
  }
}

/// Integrity, versions and receipts of solution submissions
/// (section_05_item_06 «رفع الحلول»).
abstract final class LabSubmissions {
  static const maxAttachmentBytes = 512 * 1024;
  static const attachmentExtensions = <String>{
    'txt',
    'md',
    'py',
    'dart',
    'js',
    'java',
    'c',
    'cpp',
    'cs',
    'json',
    'csv',
    'pdf',
    'png',
    'jpg',
    'jpeg',
    'zip'
  };

  /// Null when a new submission for [challengeId] is allowed, else why not.
  /// A challenge has one live line of versions: a new version is allowed
  /// only when there is none yet or the latest asks for revision.
  static String? submitBlocked(
      List<Map<String, dynamic>> existing, String challengeId) {
    final latest = latestFor(existing, challengeId);
    if (latest == null) return null;
    return switch (latest['state']) {
      LabWorkflow.pendingReview =>
        'لهذا التحدي حل بانتظار المراجعة؛ لا يُرسل حل آخر قبل قرار المعلم.',
      'approved' => 'اعتُمد حل هذا التحدي؛ لا حاجة إلى إعادة التسليم.',
      _ => null,
    };
  }

  static Map<String, dynamic>? latestFor(
      List<Map<String, dynamic>> existing, String challengeId) {
    Map<String, dynamic>? latest;
    for (final row in existing) {
      if (row['challengeId'] != challengeId) continue;
      if (latest == null ||
          ((row['version'] as int?) ?? 1) >=
              ((latest['version'] as int?) ?? 1)) {
        latest = row;
      }
    }
    return latest;
  }

  /// A submission with its integrity fingerprint, version and status log.
  static Map<String, dynamic> create(
      {required String id,
      required String challengeId,
      required String text,
      required DateTime at,
      required List<Map<String, dynamic>> existing,
      String? attachmentName,
      Uint8List? attachmentBytes}) {
    final blocked = submitBlocked(existing, challengeId);
    if (blocked != null) throw FormatException(blocked);
    final base = LabWorkflow.createSubmission(
        id: id,
        challengeId: challengeId,
        text: text.trim().isEmpty && attachmentBytes != null
            ? '(مرفق فقط)'
            : text,
        at: at);
    final previous = latestFor(existing, challengeId);
    final row = <String, dynamic>{
      ...base,
      'version': ((previous?['version'] as int?) ?? 0) + 1,
      if (previous != null) 'previousId': previous['id'],
      'history': [
        {'state': LabWorkflow.pendingReview, 'at': base['submittedAt']}
      ],
    };
    if (attachmentBytes != null) {
      final name =
          (attachmentName ?? '').replaceAll('\\', '/').split('/').last.trim();
      final dot = name.lastIndexOf('.');
      final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
      if (name.isEmpty ||
          name.length > 120 ||
          !attachmentExtensions.contains(ext)) {
        throw const FormatException('نوع الملف المرفق غير مدعوم');
      }
      if (attachmentBytes.isEmpty ||
          attachmentBytes.length > maxAttachmentBytes) {
        throw const FormatException(
            'الملف المرفق فارغ أو أكبر من 512 كيلوبايت');
      }
      row['attachment'] = {
        'fileName': name,
        'bytes': attachmentBytes.length,
        'sha256': sha256.convert(attachmentBytes).toString(),
        'encoded': base64Encode(attachmentBytes),
      };
    }
    row['sha256'] = fingerprint(row);
    return row;
  }

  /// SHA-256 over what was submitted and when. Review fields are excluded,
  /// so the fingerprint stays valid through review.
  static String fingerprint(Map<String, dynamic> row) {
    final attachment = row['attachment'];
    final canonical = jsonEncode({
      'id': row['id'],
      'challengeId': row['challengeId'],
      'version': row['version'],
      'previousId': row['previousId'],
      'submittedAt': row['submittedAt'],
      'text': row['text'],
      'attachment': attachment is Map ? attachment['sha256'] : null,
    });
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  /// True when the stored content still matches its fingerprint, including
  /// the attached file's own hash.
  static bool verify(Map<String, dynamic> row) {
    final stored = row['sha256'];
    if (stored is! String) return false;
    final attachment = row['attachment'];
    if (attachment is Map) {
      try {
        final bytes = base64Decode(attachment['encoded'] as String);
        if (sha256.convert(bytes).toString() != attachment['sha256'] ||
            bytes.length != attachment['bytes']) {
          return false;
        }
      } catch (_) {
        return false;
      }
    }
    return fingerprint(row) == stored;
  }

  /// A receipt that proves what was submitted and when without containing
  /// the solution itself, so it can be shown to others safely.
  static String receipt(Map<String, dynamic> row) => [
        'إيصال تسليم حل',
        'رقم التسليم: ${row['id']}',
        'التحدي: ${row['challengeId']}',
        'النسخة: ${row['version'] ?? 1}',
        'وقت التسليم (UTC): ${row['submittedAt']}',
        'بصمة SHA-256: ${row['sha256'] ?? '—'}',
        if (row['attachment'] is Map)
          'بصمة الملف المرفق: ${(row['attachment'] as Map)['sha256']}',
        'لا يحتوي الإيصال نص الحل ولا الملف؛ يُتحقق منه بمطابقة البصمة.',
      ].join('\n');

  /// Appends a state change to the submission's status log.
  static Map<String, dynamic> withState(Map<String, dynamic> row, String state,
          {required DateTime at, String by = ''}) =>
      {
        ...row,
        'state': state,
        'history': [
          for (final h in (row['history'] as List? ?? const []))
            if (h is Map) Map<String, dynamic>.from(h),
          {
            'state': state,
            'at': at.toUtc().toIso8601String(),
            if (by.trim().isNotEmpty) 'by': by.trim(),
          }
        ],
      };
}

/// Rubric grading for section_05_item_07 «تقييم المشاريع». A person enters
/// every score; the system only adds them up, checks that each lost point
/// has a reason, and keeps every earlier evaluation when one is corrected.
abstract final class LabRubric {
  static const maxCriteria = 12, maxPoints = 100;

  static List<String> validateCriteria(List<Map<String, dynamic>> criteria) {
    if (criteria.isEmpty) return const [];
    final issues = <String>[];
    if (criteria.length > maxCriteria) issues.add('عدد معايير التقييم كبير');
    final ids = <String>{};
    for (final c in criteria) {
      final title = c['title']?.toString().trim() ?? '';
      final points = c['points'];
      if (!ids.add(c['id']?.toString() ?? '')) issues.add('معيار مكرر');
      if (title.isEmpty) issues.add('معيار بلا عنوان');
      if (points is! int || points < 1 || points > maxPoints) {
        issues.add('درجة المعيار يجب أن تكون بين 1 و$maxPoints: $title');
      }
    }
    return issues;
  }

  /// The challenge's own rubric, or one derived from its acceptance tests
  /// (2 points each) plus clarity of the solution.
  static List<Map<String, dynamic>> criteriaFor(LabChallenge? challenge) {
    if (challenge != null && challenge.rubric.isNotEmpty) {
      return challenge.rubric;
    }
    return [
      if (challenge != null)
        for (var i = 0; i < challenge.acceptanceTests.length; i++)
          {
            'id': 't${i + 1}',
            'title': challenge.acceptanceTests[i],
            'points': 2
          },
      {'id': 'clarity', 'title': 'وضوح الحل وتنظيمه', 'points': 2},
    ];
  }

  /// Builds one evaluation. [scores] maps a criterion id to its points and
  /// the reason; a reason is required wherever points were lost, and at
  /// least one improvement step is required unless the score is full.
  static Map<String, dynamic> evaluate(
      {required List<Map<String, dynamic>> criteria,
      required Map<String, ({int points, String reason})> scores,
      required List<String> improvementSteps,
      required String reviewerId,
      required String decision,
      required DateTime at,
      String correctionReason = ''}) {
    final reviewer = reviewerId.trim();
    if (reviewer.isEmpty) throw const FormatException('اسم المقيّم مطلوب');
    if (!const {'approved', 'needs_revision'}.contains(decision)) {
      throw const FormatException('قرار تقييم غير معروف');
    }
    final problems = validateCriteria(criteria);
    if (problems.isNotEmpty) throw FormatException(problems.first);
    var total = 0, max = 0;
    final rows = <Map<String, dynamic>>[];
    for (final c in criteria) {
      final id = c['id'].toString();
      final points = c['points'] as int;
      final score = scores[id];
      if (score == null) {
        throw FormatException('أدخل درجة المعيار: ${c['title']}');
      }
      if (score.points < 0 || score.points > points) {
        throw FormatException('درجة خارج المدى في: ${c['title']}');
      }
      final reason = score.reason.trim();
      if (score.points < points && reason.isEmpty) {
        throw FormatException('اذكر سبب نقص الدرجة في: ${c['title']}');
      }
      total += score.points;
      max += points;
      rows.add({
        'id': id,
        'title': c['title'],
        'points': points,
        'score': score.points,
        'reason': reason,
      });
    }
    final steps = [
      for (final s in improvementSteps)
        if (s.trim().isNotEmpty) s.trim()
    ];
    if (total < max && steps.isEmpty) {
      throw const FormatException('اكتب خطوة تحسين واحدة على الأقل');
    }
    if (decision == 'needs_revision' && steps.isEmpty) {
      throw const FormatException('طلب التعديل يحتاج خطوات تحسين واضحة');
    }
    return {
      'reviewerId': reviewer,
      'decision': decision,
      'at': at.toUtc().toIso8601String(),
      'criteria': rows,
      'total': total,
      'max': max,
      'percent': max == 0 ? 0 : (total * 100 / max).round(),
      'improvementSteps': steps,
      if (correctionReason.trim().isNotEmpty)
        'correctionReason': correctionReason.trim(),
    };
  }

  /// Applies an evaluation to a submission. A pending submission is
  /// evaluated; a reviewed one can only be corrected with a reason, and the
  /// earlier evaluation stays in `evaluations`.
  static Map<String, dynamic> apply(
      Map<String, dynamic> submission, Map<String, dynamic> evaluation) {
    final previous = [
      for (final e in (submission['evaluations'] as List? ?? const []))
        if (e is Map) Map<String, dynamic>.from(e)
    ];
    final pending = submission['state'] == LabWorkflow.pendingReview;
    if (!pending && (evaluation['correctionReason'] ?? '').toString().isEmpty) {
      throw StateError('تصحيح تقييم سابق يحتاج سببًا مكتوبًا');
    }
    if (!pending && previous.isEmpty) {
      throw StateError('هذا الحل ليس بانتظار المراجعة');
    }
    final versioned = {...evaluation, 'version': previous.length + 1};
    final at = DateTime.parse(evaluation['at'] as String);
    final summary = '${evaluation['total']} من ${evaluation['max']}';
    return {
      ...LabSubmissions.withState(submission, evaluation['decision'] as String,
          at: at, by: evaluation['reviewerId'] as String),
      'reviewerId': evaluation['reviewerId'],
      'reviewNote': summary,
      'reviewedAt': evaluation['at'],
      'evaluations': [...previous, versioned],
    };
  }

  static Map<String, dynamic>? latest(Map<String, dynamic> submission) {
    final list = submission['evaluations'];
    return list is List && list.isNotEmpty
        ? Map<String, dynamic>.from(list.last as Map)
        : null;
  }

  /// What the learner sees: the score, why each point was lost, and what to
  /// do next.
  static List<String> explainForStudent(Map<String, dynamic> submission) {
    final e = latest(submission);
    if (e == null) {
      return [
        submission['state'] == LabWorkflow.pendingReview
            ? 'الحل بانتظار تقييم المعلم.'
            : (submission['reviewNote']?.toString().isNotEmpty == true
                ? 'ملاحظة المعلم: ${submission['reviewNote']}'
                : 'لا يوجد تقييم مفصل لهذا الحل.')
      ];
    }
    return [
      'الدرجة ${e['total']} من ${e['max']} (${e['percent']}٪) — '
          '${e['decision'] == 'approved' ? 'معتمد' : 'يحتاج تعديلًا'} · المقيّم: ${e['reviewerId']}'
          '${(e['version'] as int? ?? 1) > 1 ? ' · تقييم مصحح (النسخة ${e['version']})' : ''}',
      for (final c in (e['criteria'] as List))
        '${(c as Map)['title']}: ${c['score']}/${c['points']}'
            '${(c['reason'] as String).isEmpty ? '' : ' — ${c['reason']}'}',
      if ((e['improvementSteps'] as List).isNotEmpty) 'خطوات التحسين:',
      for (final s in (e['improvementSteps'] as List)) '• $s',
      if (e['correctionReason'] != null)
        'سبب التصحيح: ${e['correctionReason']}',
    ];
  }
}
