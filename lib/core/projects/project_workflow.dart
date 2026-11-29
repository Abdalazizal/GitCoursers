/// Workflow, team, milestones, submissions, evaluation and showcase rules for
/// the project tracker (section 13). Pure functions over project maps. The
/// existing project status (planned/active/paused/completed) is unchanged; the
/// spec's workflow lives in the separate `workflow` field.
class ProjectWorkflow {
  static const states = [
    'idea',
    'planning',
    'in_progress',
    'submitted',
    'reviewed',
    'completed',
    'returned',
  ];
  static const labels = {
    'idea': 'فكرة',
    'planning': 'مخطط',
    'in_progress': 'جارٍ التنفيذ',
    'submitted': 'مقدم للتقييم',
    'reviewed': 'راجعه المشرف',
    'completed': 'مكتمل',
    'returned': 'أُعيد',
  };

  /// Forward moves, plus withdrawing a submission and resuming after a return.
  static const transitions = <String, Set<String>>{
    'idea': {'planning'},
    'planning': {'in_progress'},
    'in_progress': {'submitted'},
    'submitted': {'in_progress', 'reviewed'},
    'reviewed': {'completed', 'returned'},
    'returned': {'in_progress'},
    'completed': {},
  };
  static const roles = {'owner', 'member'};
  static const passScore = 50;
  static const maxMembers = 30;
  static const maxMilestones = 20;
  static const maxSubmissions = 50;
  static const maxCriteria = 10;
  static const maxPeerReviews = 30;
  static const maxRef = 300;
  static const maxText = 2000;

  static String _now(DateTime? t) =>
      (t ?? DateTime.now()).toUtc().toIso8601String();
  static String stateOf(Map<String, dynamic> p) =>
      (p['workflow'] as String?) ?? 'idea';
  static List<Map<String, dynamic>> _list(Map<String, dynamic> p, String key) =>
      [
        for (final e in (p[key] as List?) ?? const [])
          if (e is Map) Map<String, dynamic>.from(e)
      ];
  static List<Map<String, dynamic>> criteriaOf(Map<String, dynamic> p) =>
      _list(p, 'criteria');
  static String? _ownerId(Map<String, dynamic> p) => _list(p, 'members')
      .where((m) => m['role'] == 'owner')
      .map((m) => m['id'] as String)
      .firstOrNull;
  static bool _isMember(Map<String, dynamic> p, String id) =>
      _list(p, 'members').any((m) => m['id'] == id);
  static Set<String> _reviewerIds(Map<String, dynamic> p) => {
        if (p['review'] is Map) (p['review'] as Map)['reviewerId'].toString(),
        for (final r in _list(p, 'peerReviews')) r['reviewerId'].toString(),
      };

  /// YYYY-MM-DD, checked for real calendar dates.
  static DateTime? parseDate(String text) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
    if (m == null) return null;
    final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
    final date = DateTime.utc(y, mo, d);
    return date.month == mo && date.day == d ? date : null;
  }

  static Map<String, dynamic> changeWorkflow(
      Map<String, dynamic> project, String to,
      {List<Map<String, dynamic>> tasks = const [], DateTime? now}) {
    final from = stateOf(project);
    if (!states.contains(to)) {
      throw const FormatException('حالة سير العمل غير صالحة');
    }
    if (!(transitions[from] ?? const <String>{}).contains(to)) {
      throw StateError('انتقال غير مسموح: ${labels[from]} ← ${labels[to]}');
    }
    final related =
        tasks.where((t) => t['projectId'] == project['id']).toList();
    if (to == 'submitted') {
      if (project['submittedVersion'] == null) {
        throw StateError('اختر نسخة التسليم قبل التقديم للتقييم');
      }
      if (criteriaOf(project).isEmpty) {
        throw StateError('حدد معايير التقييم قبل التقديم للتقييم');
      }
    }
    if (to == 'reviewed' && project['review'] is! Map) {
      throw StateError(
          'تُسجَّل المراجعة بنموذج التقييم لا بتغيير الحالة مباشرة');
    }
    if (to == 'completed') {
      final review = project['review'];
      if (review is! Map) {
        throw StateError('لا يكتمل المشروع قبل مراجعة المشرف');
      }
      final score = review['finalScore'];
      if (score is! int || score < passScore) {
        throw StateError('الدرجة النهائية أقل من حد الاجتياز $passScore');
      }
      if (related.any((t) => t['status'] != 'done')) {
        throw StateError('أنهِ المهام المعتمدة قبل إكمال المشروع');
      }
    }
    return {...project, 'workflow': to, 'updatedAt': _now(now)};
  }

  static Map<String, dynamic> addMember(Map<String, dynamic> project,
      {required String id,
      required String name,
      required String role,
      DateTime? now}) {
    if (!roles.contains(role)) {
      throw const FormatException('دور العضو غير صالح');
    }
    final members = _list(project, 'members');
    if (members.length >= maxMembers) {
      throw FormatException('الحد الأقصى $maxMembers عضواً');
    }
    final memberId = id.trim();
    final memberName = name.trim();
    if (memberId.isEmpty) throw const FormatException('معرّف العضو مطلوب');
    if (memberName.isEmpty || memberName.length > 80) {
      throw const FormatException('اسم العضو مطلوب حتى 80 حرفاً');
    }
    if (members.any((m) => m['id'] == memberId)) {
      throw const FormatException('العضو موجود بالفعل في الفريق');
    }
    if (role == 'owner' && members.any((m) => m['role'] == 'owner')) {
      throw const FormatException('للمشروع مالك واحد فقط');
    }
    if (_reviewerIds(project).contains(memberId)) {
      throw StateError('تضارب مصالح: من راجع المشروع لا يصبح عضواً فيه');
    }
    return {
      ...project,
      'members': [
        ...members,
        {'id': memberId, 'name': memberName, 'role': role}
      ],
      'updatedAt': _now(now)
    };
  }

  static Map<String, dynamic> removeMember(
      Map<String, dynamic> project, String id,
      {DateTime? now}) {
    final members = _list(project, 'members');
    final target = members.where((m) => m['id'] == id).firstOrNull;
    if (target == null) {
      throw const FormatException('العضو غير موجود في الفريق');
    }
    if (target['role'] == 'owner') {
      throw StateError('لا يُحذف مالك المشروع من فريقه');
    }
    return {
      ...project,
      'members': members.where((m) => m['id'] != id).toList(),
      'updatedAt': _now(now)
    };
  }

  static Map<String, dynamic> addMilestone(Map<String, dynamic> project,
      {required String id,
      required String title,
      required String due,
      DateTime? now}) {
    final list = _list(project, 'milestones');
    if (list.length >= maxMilestones) {
      throw FormatException('الحد الأقصى $maxMilestones مرحلة');
    }
    if (id.trim().isEmpty || list.any((m) => m['id'] == id.trim())) {
      throw const FormatException('معرّف مرحلة مفقود أو مكرر');
    }
    if (title.trim().isEmpty || title.trim().length > 120) {
      throw const FormatException('عنوان المرحلة مطلوب حتى 120 حرفاً');
    }
    final date = parseDate(due);
    if (date == null) {
      throw const FormatException(
          'تاريخ المرحلة يجب أن يكون YYYY-MM-DD صالحاً');
    }
    final projectDue = project['dueUtc'] as String?;
    if (projectDue != null) {
      final d = DateTime.parse(projectDue).toUtc();
      if (date.isAfter(DateTime.utc(d.year, d.month, d.day))) {
        throw const FormatException('موعد المرحلة بعد موعد المشروع');
      }
    }
    return {
      ...project,
      'milestones': [
        ...list,
        {'id': id.trim(), 'title': title.trim(), 'due': due, 'done': false}
      ],
      'updatedAt': _now(now)
    };
  }

  static Map<String, dynamic> completeMilestone(
      Map<String, dynamic> project, String id,
      {DateTime? now}) {
    final list = _list(project, 'milestones');
    if (!list.any((m) => m['id'] == id)) {
      throw const FormatException('المرحلة غير موجودة');
    }
    return {
      ...project,
      'milestones': [
        for (final m in list) m['id'] == id ? {...m, 'done': true} : m
      ],
      'updatedAt': _now(now)
    };
  }

  /// Criteria are validated as a set: unique ids, names, weights 1–100, and total 100.
  static List<Map<String, dynamic>> cleanCriteria(
      List<Map<String, dynamic>> raw) {
    if (raw.length > maxCriteria) {
      throw FormatException('الحد الأقصى $maxCriteria معايير');
    }
    final ids = <String>{};
    final out = <Map<String, dynamic>>[];
    var total = 0;
    for (final c in raw) {
      final id = c['id'];
      final name = c['name'];
      final weight = c['weight'];
      if (id is! String || id.trim().isEmpty || !ids.add(id)) {
        throw const FormatException('معرّف معيار مفقود أو مكرر');
      }
      if (name is! String || name.trim().isEmpty || name.trim().length > 80) {
        throw const FormatException('اسم المعيار مطلوب حتى 80 حرفاً');
      }
      if (weight is! int || weight < 1 || weight > 100) {
        throw const FormatException('وزن المعيار يجب أن يكون من 1 إلى 100');
      }
      total += weight;
      out.add({'id': id, 'name': name.trim(), 'weight': weight});
    }
    if (out.isNotEmpty && total != 100) {
      throw FormatException(
          'مجموع أوزان المعايير يجب أن يساوي 100، والحالي $total');
    }
    return out;
  }

  static Map<String, dynamic> setCriteria(
      Map<String, dynamic> project, List<Map<String, dynamic>> criteria,
      {DateTime? now}) {
    if (!{'idea', 'planning', 'in_progress', 'returned'}
        .contains(stateOf(project))) {
      throw StateError('لا تُعدَّل المعايير بعد التقديم للتقييم');
    }
    return {
      ...project,
      'criteria': cleanCriteria(criteria),
      'updatedAt': _now(now)
    };
  }

  static Map<String, dynamic> addSubmission(Map<String, dynamic> project,
      {required String reference, String note = '', DateTime? now}) {
    if (!{'in_progress', 'returned'}.contains(stateOf(project))) {
      throw StateError('لا تُضاف نسخة تسليم في هذه المرحلة');
    }
    final ref = reference.trim();
    if (ref.isEmpty || ref.length > maxRef) {
      throw FormatException('مرجع التسليم مطلوب حتى $maxRef حرفاً');
    }
    if (note.length > maxText) {
      throw FormatException('الملاحظة أطول من $maxText حرف');
    }
    final list = _list(project, 'submissions');
    if (list.length >= maxSubmissions) {
      throw FormatException('الحد الأقصى $maxSubmissions نسخة');
    }
    final time = _now(now);
    final version = list.isEmpty ? 1 : (list.last['version'] as int) + 1;
    final due = project['dueUtc'] as String?;
    final late =
        due != null && DateTime.parse(time).isAfter(DateTime.parse(due));
    final entry = {
      'version': version,
      'at': time,
      'reference': ref,
      'note': note.trim(),
      'late': late
    };
    return {
      ...project,
      'submissions': [...list, entry],
      'submittedVersion': version,
      'updatedAt': time
    };
  }

  /// Chooses which saved version goes to review. Only on-time versions can be chosen.
  static Map<String, dynamic> selectSubmission(
      Map<String, dynamic> project, int version,
      {DateTime? now}) {
    if (!{'in_progress', 'returned', 'submitted'}.contains(stateOf(project))) {
      throw StateError('لا تُغيَّر نسخة التسليم بعد المراجعة');
    }
    final entry = _list(project, 'submissions')
        .where((s) => s['version'] == version)
        .firstOrNull;
    if (entry == null) {
      throw const FormatException('النسخة المطلوبة غير موجودة');
    }
    if (entry['late'] == true) {
      throw StateError('لا يمكن اختيار نسخة سُلّمت بعد الموعد');
    }
    return {...project, 'submittedVersion': version, 'updatedAt': _now(now)};
  }

  /// Weighted score from 0 to 100. Every criterion needs a score from 0 to 100.
  static int weightedScore(
      Map<String, dynamic> project, Map<String, int> scores) {
    final criteria = criteriaOf(project);
    if (criteria.isEmpty) throw StateError('لا توجد معايير تقييم بعد');
    var sum = 0;
    for (final c in criteria) {
      final score = scores[c['id']];
      if (score == null || score < 0 || score > 100) {
        throw FormatException(
            'درجة المعيار "${c['name']}" مطلوبة من 0 إلى 100');
      }
      sum += score * (c['weight'] as int);
    }
    return (sum / 100).round();
  }

  static Map<String, dynamic> review(Map<String, dynamic> project,
      {required String reviewerId,
      required Map<String, int> scores,
      String comment = '',
      DateTime? now}) {
    if (stateOf(project) != 'submitted') {
      throw StateError('المراجعة تكون بعد التقديم فقط');
    }
    final id = reviewerId.trim();
    if (id.isEmpty) throw const FormatException('معرّف المشرف مطلوب');
    if (_isMember(project, id) || id == _ownerId(project)) {
      throw StateError('تضارب مصالح: لا يراجع عضو الفريق مشروع فريقه');
    }
    if (comment.length > maxText) {
      throw FormatException('التعليق أطول من $maxText حرف');
    }
    final finalScore = weightedScore(project, scores);
    final time = _now(now);
    final review = {
      'reviewerId': id,
      'scores': scores,
      'comment': comment.trim(),
      'finalScore': finalScore,
      'at': time,
      'adjustments': <Map<String, dynamic>>[],
      'appeal': null,
    };
    return {
      ...project,
      'review': review,
      'workflow': 'reviewed',
      'updatedAt': time
    };
  }

  /// Records a score change with its reason. Each change keeps the old value.
  static Map<String, dynamic> adjustReview(Map<String, dynamic> project,
      {required String criterionId,
      required int to,
      required String reason,
      required String by,
      DateTime? now}) {
    if (stateOf(project) != 'reviewed') {
      throw StateError('التعديل المرصود يكون بعد المراجعة وقبل القرار');
    }
    final review = Map<String, dynamic>.from(project['review'] as Map);
    final scores = Map<String, int>.from(review['scores'] as Map);
    if (!scores.containsKey(criterionId)) {
      throw const FormatException('المعيار غير موجود في التقييم');
    }
    if (to < 0 || to > 100) throw const FormatException('الدرجة من 0 إلى 100');
    if (reason.trim().isEmpty || reason.length > maxText) {
      throw const FormatException('سبب التعديل مطلوب');
    }
    final time = _now(now);
    final from = scores[criterionId]!;
    final adjustments = [
      ...(review['adjustments'] as List).cast<Map<String, dynamic>>(),
      {
        'criterionId': criterionId,
        'from': from,
        'to': to,
        'reason': reason.trim(),
        'by': by,
        'at': time
      },
    ];
    scores[criterionId] = to;
    review['scores'] = scores;
    review['adjustments'] = adjustments;
    review['finalScore'] = weightedScore(project, scores);
    return {...project, 'review': review, 'updatedAt': time};
  }

  /// The student can appeal after the decision (returned or completed).
  static Map<String, dynamic> appealReview(Map<String, dynamic> project,
      {required String text, DateTime? now}) {
    if (!{'returned', 'completed'}.contains(stateOf(project))) {
      throw StateError('يُقدَّم الاستئناف بعد صدور قرار المراجعة');
    }
    if (project['review'] is! Map) {
      throw StateError('لا توجد مراجعة للاستئناف عليها');
    }
    if (text.trim().isEmpty || text.length > maxText) {
      throw const FormatException('نص الاستئناف مطلوب');
    }
    final time = _now(now);
    final review = Map<String, dynamic>.from(project['review'] as Map)
      ..['appeal'] = {'text': text.trim(), 'at': time, 'status': 'open'};
    return {...project, 'review': review, 'updatedAt': time};
  }

  /// Peer reviews happen while the work is submitted. Peers are not members,
  /// so membership is the conflict-of-interest check.
  static Map<String, dynamic> addPeerReview(Map<String, dynamic> project,
      {required String reviewerId,
      required Map<String, int> scores,
      required bool anonymous,
      DateTime? now}) {
    if (stateOf(project) != 'submitted') {
      throw StateError('مراجعة الأقران تكون أثناء التقييم فقط');
    }
    final id = reviewerId.trim();
    if (id.isEmpty) throw const FormatException('معرّف المراجع مطلوب');
    if (_isMember(project, id) || id == _ownerId(project)) {
      throw StateError('تضارب مصالح: لا يراجع أعضاء الفريق مشروعهم');
    }
    final peers = _list(project, 'peerReviews');
    if (peers.length >= maxPeerReviews) {
      throw FormatException('الحد الأقصى $maxPeerReviews مراجعة');
    }
    if (peers.any((p) => p['reviewerId'] == id)) {
      throw StateError('راجع هذا المشروع من قبل');
    }
    final entry = {
      'reviewerId': id,
      'scores': scores,
      'finalScore': weightedScore(project, scores),
      'anonymous': anonymous,
      'at': _now(now),
    };
    return {
      ...project,
      'peerReviews': [...peers, entry],
      'updatedAt': _now(now)
    };
  }

  /// Average peer score; anonymous reviewers are shown without their id.
  static ({int count, int? average, List<Map<String, dynamic>> visible})
      peerSummary(Map<String, dynamic> project) {
    final peers = _list(project, 'peerReviews');
    final average = peers.isEmpty
        ? null
        : (peers.fold<int>(0, (sum, p) => sum + (p['finalScore'] as int)) /
                peers.length)
            .round();
    return (
      count: peers.length,
      average: average,
      visible: [
        for (final p in peers)
          {
            'reviewer': p['anonymous'] == true ? 'مجهول' : p['reviewerId'],
            'finalScore': p['finalScore']
          },
      ],
    );
  }

  static Map<String, dynamic> setShowcaseConsent(Map<String, dynamic> project,
          {required bool consent, DateTime? now}) =>
      {
        ...project,
        'showcaseConsent': consent,
        'showcase': consent && project['showcase'] == true,
        'updatedAt': _now(now)
      };

  static Map<String, dynamic> publishShowcase(Map<String, dynamic> project,
      {required bool publish, DateTime? now}) {
    if (publish) {
      if (project['showcaseConsent'] != true) {
        throw StateError('لا يُنشر المشروع في المعرض دون موافقة صاحبه');
      }
      if (stateOf(project) != 'completed') {
        throw StateError('لا يُنشر إلا مشروع مكتمل');
      }
    }
    return {...project, 'showcase': publish, 'updatedAt': _now(now)};
  }

  /// Skill and track links must point at live curriculum records.
  static List<String> linkIssues(
      Map<String, dynamic> project, List<Map<String, dynamic>> nodes) {
    final issues = <String>[];
    final skills = project['skillIds'];
    if (skills != null) {
      if (skills is! List) {
        issues.add('المهارات المرتبطة غير صالحة');
      } else {
        for (final s in skills) {
          final node = nodes.where((n) => n['id'] == s).firstOrNull;
          if (node == null ||
              node['type'] != 'skill' ||
              node['archived'] == true) {
            issues.add('مهارة مرتبطة غير موجودة أو مؤرشفة: $s');
          }
        }
      }
    }
    final track = project['trackId'];
    if (track != null) {
      final node = nodes.where((n) => n['id'] == track).firstOrNull;
      if (node == null || node['type'] != 'track' || node['archived'] == true) {
        issues.add('المسار المرتبط غير موجود أو مؤرشف: $track');
      }
    }
    return issues;
  }

  /// Shape and consistency checks, run with the rest of the project validation.
  static List<String> validateWorkflow(Map<String, dynamic> project) {
    final id = project['id'];
    final issues = <String>[];
    final state = project['workflow'];
    if (state != null && !states.contains(state)) {
      issues.add('حالة سير العمل غير صالحة: $id');
    }
    final members = _list(project, 'members');
    if (members.length > maxMembers) issues.add('عدد الأعضاء يتجاوز الحد: $id');
    if (members.where((m) => m['role'] == 'owner').length > 1) {
      issues.add('للمشروع مالك واحد فقط: $id');
    }
    if (members.map((m) => m['id']).toSet().length != members.length) {
      issues.add('عضو مكرر في الفريق: $id');
    }
    for (final m in members) {
      if (!roles.contains(m['role'])) issues.add('دور عضو غير صالح: $id');
    }
    for (final reviewer in _reviewerIds(project)) {
      if (members.any((m) => m['id'] == reviewer)) {
        issues.add('تضارب مصالح في المراجعة: $id');
      }
    }
    for (final m in _list(project, 'milestones')) {
      if (parseDate(m['due']?.toString() ?? '') == null) {
        issues.add('تاريخ مرحلة غير صالح: $id');
      }
    }
    try {
      cleanCriteria(criteriaOf(project));
    } on FormatException catch (e) {
      issues.add('${e.message}: $id');
    }
    final subs = _list(project, 'submissions');
    for (var i = 0; i < subs.length; i++) {
      if (subs[i]['version'] != i + 1) {
        issues.add('أرقام نسخ التسليم غير متتابعة: $id');
      }
    }
    final chosen = project['submittedVersion'];
    if (chosen != null && !subs.any((s) => s['version'] == chosen)) {
      issues.add('النسخة المختارة غير موجودة: $id');
    }
    final review = project['review'];
    if (review is Map) {
      final score = review['finalScore'];
      if (score is! int || score < 0 || score > 100) {
        issues.add('الدرجة النهائية غير صالحة: $id');
      }
    }
    if (_list(project, 'peerReviews').length > maxPeerReviews) {
      issues.add('مراجعات الأقران تتجاوز الحد: $id');
    }
    if (project['showcase'] == true &&
        (project['showcaseConsent'] != true || state != 'completed')) {
      issues.add('المعرض يتطلب موافقة صاحب المشروع وإكمالاً: $id');
    }
    return issues;
  }
}
