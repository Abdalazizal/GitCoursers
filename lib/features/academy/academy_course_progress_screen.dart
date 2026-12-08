import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'academy_cross_course_recommendation_screen.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/academy_course_progress_cloud.dart';
import '../../core/security/academy_firebase.dart';
import 'academy_learning_activity_screen.dart';
import 'academy_learning_completion_screen.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Paged, server-verified formative course participation — NOT official completion.
class AcademyCourseProgressScreen extends StatefulWidget {
  const AcademyCourseProgressScreen(
      {super.key,
      required this.courseId,
      required this.courseTitle,
      required this.programId});
  final String courseId, courseTitle, programId;
  @override
  State<AcademyCourseProgressScreen> createState() => _CourseProgressState();
}

class _CourseProgressState extends State<AcademyCourseProgressScreen> {
  final _pages = <Map<String, dynamic>>[];
  final _lessons = <Map<String, dynamic>>[];
  String? _uid, _institution, _role, _cohortId, _cohortTitle, _cursor, _error;
  bool _loading = false, _hasMore = true;
  int _generation = 0;
  String _recommendationFilter = 'all';
  bool _showAllRecommendations = false;
  @override
  void initState() {
    super.initState();
    _identity().then((_) {
      if (mounted && _role != 'student') _loadMore();
    }).catchError((Object e) {
      if (mounted) setState(() => _error = describeError(e));
    });
  }

  Future<void> _identity() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        !user.emailVerified ||
        (_uid != null && _uid != user.uid)) {
      throw StateError('يلزم تسجيل الدخول ببريد مؤسسي موثق');
    }
    final token = await user.getIdTokenResult();
    final institution = token.claims?['institutionId'],
        role = token.claims?['role'];
    if (institution is! String ||
        institution.isEmpty ||
        !const {'student', 'teacher', 'admin'}.contains(role) ||
        (_institution != null && _institution != institution) ||
        (_role != null && _role != role)) {
      throw StateError('ليست لديك صلاحية مؤسسية لعرض متابعة الدورة');
    }
    if (mounted) {
      setState(() {
        _uid = user.uid;
        _institution = institution;
        _role = role as String;
      });
    }
  }

  Future<void> _chooseCohort() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _identity();
      await ensureAcademyAppCheck();
      final items = <Map<String, dynamic>>[];
      String? next;
      var pages = 0;
      do {
        final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
            .sessionCallable('academyProgramAdmissions')
            .call(<String, dynamic>{
          'institutionId': _institution!,
          'action': 'registrationCohorts',
          'programId': widget.programId,
          if (next != null) 'cursor': next
        });
        final data = Map<String, dynamic>.from(reply.data as Map);
        for (final row in (data['items'] as List? ?? [])) {
          if (row is Map && row['id'] is String && row['title'] is String) {
            items.add(Map<String, dynamic>.from(row));
          }
        }
        next = data['nextCursor'] as String?;
        pages++;
      } while (next != null && items.length < 100 && pages < 10);
      if (!mounted) return;
      final selected = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (dialog) => SimpleDialog(
                title: const Text('اختر شعبة ذات تسجيل معتمد'),
                children: items.isEmpty
                    ? [
                        const Padding(
                            padding: EdgeInsets.all(18),
                            child: Text(
                                'لا توجد شعبة معروضة. قبول البرنامج وحده ليس تسجيلًا أكاديميًا.'))
                      ]
                    : items
                        .map((row) => SimpleDialogOption(
                            onPressed: () => Navigator.pop(dialog, row),
                            child: ListTile(
                                dense: true,
                                leading: const Icon(Icons.school_outlined),
                                title: Text(row['title'].toString()))))
                        .toList(),
              ));
      if (!mounted || selected == null) return;
      setState(() {
        _generation++;
        _cohortId = selected['id'] as String;
        _cohortTitle = selected['title'] as String;
        _pages.clear();
        _lessons.clear();
        _cursor = null;
        _hasMore = true;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل الشعب: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (mounted && _cohortId != null) _loadMore();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _generation++;
      _pages.clear();
      _lessons.clear();
      _cursor = null;
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading ||
        !_hasMore ||
        _institution == null ||
        (_role == 'student' && _cohortId == null)) {
      return;
    }
    final generation = _generation, cursor = _cursor;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _identity();
      await ensureAcademyAppCheck();
      final selected = _cohortId;
      final mode = _role == 'student' ? 'student' : 'staff';
      final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyCourseProgress')
          .call(<String, dynamic>{
        'institutionId': _institution!,
        'action': 'page',
        'mode': mode,
        'courseId': widget.courseId,
        if (mode == 'student') 'cohortId': selected,
        if (mode == 'student') 'recognitionPolicyVersion': 1,
        if (cursor != null) 'cursor': cursor,
      });
      if (!mounted || generation != _generation || selected != _cohortId) {
        return;
      }
      final parsed = AcademyCourseProgressCloud.parse(reply.data,
          courseId: widget.courseId,
          mode: mode,
          cohortId: selected,
          requestedCursor: cursor);
      if (parsed == null) {
        throw StateError('بيانات التقدم غير متوافقة مع عقد الأمان');
      }
      if (mode == 'student' &&
          _pages.isNotEmpty &&
          !AcademyCourseProgressCloud.samePolicy(_pages.first, parsed)) {
        throw StateError(
            'تغيرت سياسة الإنجازات أثناء التحميل؛ حدّث التقرير من البداية');
      }
      final rows = (parsed['lessons'] as List)
          .map((raw) => Map<String, dynamic>.from(raw as Map))
          .toList();
      final known = _lessons.map((row) => row['lessonId']).toSet();
      if (rows.any((row) => !known.add(row['lessonId']))) {
        throw StateError('تم تكرار درس في صفحات التقدم');
      }
      setState(() {
        _pages.add(parsed);
        _lessons.addAll(rows);
        _cursor = parsed['nextCursor'] as String?;
        _hasMore = parsed['hasMore'] as bool;
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() => _error = 'تعذر تحميل التقدم: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unlockAlert() async {
    if (_role != 'student' || _institution == null || _cohortId == null) return;
    final id = TextEditingController(text: widget.courseId);
    var type = 'course', working = false, message = '';
    try {
      await showDialog<void>(
          context: context,
          builder: (dialog) => DiscardChangesGuard(
              controllers: [id],
              child: StatefulBuilder(
                  builder: (dialog, update) => AlertDialog(
                        title: const Text('إشعار فتح محتوى مقفل'),
                        content: SizedBox(
                            width: 480,
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                      'تحقق من المتطلبات ثم اشترك في إشعار داخل التطبيق. '
                                      'يُعيد الخادم التحقق من تسجيلك ومن الإنجاز قبل الإشعار. '
                                      'هذه ليست رسالة SMS أو إشعارًا فوريًا خارج التطبيق.'),
                                  AcademyDropdownFormField<String>(
                                    isExpanded: true,
                                    initialValue: type,
                                    items: const [
                                      DropdownMenuItem(
                                          value: 'course', child: Text('دورة')),
                                      DropdownMenuItem(
                                          value: 'unit', child: Text('وحدة')),
                                      DropdownMenuItem(
                                          value: 'lesson', child: Text('درس'))
                                    ],
                                    onChanged: working
                                        ? null
                                        : (value) => update(() {
                                              type = value ?? 'course';
                                              if (type == 'course') {
                                                id.text = widget.courseId;
                                              } else {
                                                id.clear();
                                              }
                                            }),
                                  ),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: id,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'المعرّف المؤسسي للعنصر المقفل')),
                                  if (message.isNotEmpty) Text(message),
                                ])),
                        actions: [
                          TextButton(
                              onPressed:
                                  working ? null : () => Navigator.pop(dialog),
                              child: const Text('إغلاق')),
                          FilledButton(
                              onPressed: working
                                  ? null
                                  : () async {
                                      update(() => working = true);
                                      try {
                                        await ensureAcademyAppCheck();
                                        final core = {
                                          'institutionId': _institution!,
                                          'courseId': widget.courseId,
                                          'cohortId': _cohortId!,
                                          'targetType': type,
                                          'targetId': id.text.trim()
                                        };
                                        final callable =
                                            FirebaseFunctions.instanceFor(
                                                    region: 'us-central1')
                                                .sessionCallable(
                                                    'academyPrerequisites');
                                        final evaluation =
                                            Map<String, dynamic>.from(
                                                (await callable.call({
                                          ...core,
                                          'action': 'evaluate'
                                        }))
                                                    .data as Map);
                                        final state = Map<String, dynamic>.from(
                                            evaluation['result'] as Map);
                                        if (state['allowed'] == true) {
                                          message =
                                              'المحتوى متاح بالفعل؛ لا يحتاج إلى اشتراك.';
                                        } else {
                                          final prior =
                                              Map<String, dynamic>.from(
                                                  (await callable.call({
                                            ...core,
                                            'action': 'unlockStatus'
                                          }))
                                                      .data as Map);
                                          final item = prior['item'];
                                          if (item is Map &&
                                              item['status'] == 'armed') {
                                            message = 'الاشتراك موجود بالفعل.';
                                          } else {
                                            final reply =
                                                Map<String, dynamic>.from(
                                                    (await callable.call({
                                              ...core,
                                              'action': 'unlockSubscribe',
                                              'expectedRevision': item is Map
                                                  ? (item['revision'] as num)
                                                      .toInt()
                                                  : 0,
                                            }))
                                                        .data as Map);
                                            message = reply['status'] == 'armed'
                                                ? 'تم إنشاء الاشتراك بأمان. '
                                                    'سيظهر تنبيه في صندوق الإشعارات عند تحقق المتطلبات.'
                                                : 'لم يبدأ الاشتراك';
                                          }
                                        }
                                      } catch (e) {
                                        message =
                                            'تعذر الاشتراك: ${describeError(e)}';
                                      }
                                      if (dialog.mounted) {
                                        update(() => working = false);
                                      }
                                    },
                              child: const Text('تحقق واشترك'))
                        ],
                      ))));
    } finally {
      id.dispose();
    }
  }

  Future<void> _openLesson(Map<String, dynamic> lesson) async {
    if (_role != 'student') return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AcademyLearningActivityScreen(
            lessonId: lesson['lessonId'] as String,
            lessonTitle: lesson['title'] as String,
            programId: widget.programId)));
    if (mounted) await _refresh();
  }

  Widget _tile(String caption, String value, IconData icon) {
    return SizedBox(
        width: 164,
        child: Card(
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon,
                          color: AcademyProgramVisualIdentity.token(
                              context, AcademyProgramVisualIdentity.royalBlue)),
                      const SizedBox(height: 7),
                      Text(value,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      Text(caption,
                          style: Theme.of(context).textTheme.bodySmall),
                    ]))));
  }

  Widget _header() {
    final metrics = AcademyCourseProgressCloud.summarize(_pages);
    final total = metrics['publishedActivities']!,
        parts = metrics['participatedActivities']!;
    final percent = total == 0 ? null : (100 * parts / total).round();
    final count = metrics['practiceBestPercentageCount']!;
    final best = count == 0
        ? null
        : (metrics['practiceBestPercentageSum']! / count).round();
    final student = _role == 'student';
    final recommendations = student
        ? AcademyCourseProgressCloud.recommendedLessons(_lessons,
            filter: _recommendationFilter)
        : <Map<String, dynamic>>[];
    final policy = _pages.isEmpty
        ? AcademyCourseProgressCloud.defaultPolicy
        : AcademyCourseProgressCloud.policyFor(_pages.first);
    final award = AcademyCourseProgressCloud.configuredAward(
        total, parts, metrics['lessonsAllActivitiesParticipated']!, policy);
    final badges = award['badges'] as List;
    return HorizonPanel(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.courseTitle,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(student
              ? 'مركز المشاركة التدريبية عبر دروس الدورة المنشورة'
              : 'تقرير عبء الأنشطة المنشورة للدورة — بدون بيانات فردية للطلاب'),
          const SizedBox(height: 6),
          const Text(
              'هذا التقرير تدريبي، ولا يثبت إتمام الدورة أو الحضور أو النجاح أو استحقاق الشهادة الرسمية.'),
          const SizedBox(height: 12),
          if (_role != 'teacher')
            OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => AcademyLearningCompletionScreen(
                            courseId: widget.courseId,
                            courseTitle: widget.courseTitle,
                            programId: widget.programId))),
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('التحقق المستقل من إتمام الدورة')),
          const SizedBox(height: 12),
          if (student && _cohortId != null)
            OutlinedButton.icon(
                onPressed: _loading ? null : _unlockAlert,
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('اشترك بتنبيه فتح محتوى مقفل')),
          if (student)
            OutlinedButton.icon(
                onPressed: _loading ? null : _chooseCohort,
                icon: const Icon(Icons.school_outlined),
                label: Text(_cohortTitle ?? 'اختر شعبة مسجّلًا فيها رسميًا')),
          if (_pages.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _tile('الدروس المحمّلة', '${_lessons.length}',
                  Icons.menu_book_outlined),
              _tile('الأنشطة المنشورة', '$total', Icons.assignment_outlined),
              if (student) ...[
                _tile('شاركت فيها', '$parts', Icons.fact_check_outlined),
                _tile('نسبة المشاركة', percent == null ? '—' : '$percent٪',
                    Icons.pie_chart_outline),
                _tile('أفضل المحاولات (متوسط)', best == null ? '—' : '$best٪',
                    Icons.insights_outlined),
                _tile(
                    'دروس شاركت فيها',
                    '${metrics['lessonsWithParticipation']}',
                    Icons.auto_stories_outlined),
                _tile(
                    'دروس شاركت بكل أنشطتها',
                    '${metrics['lessonsAllActivitiesParticipated']}',
                    Icons.done_all_outlined),
              ] else ...[
                _tile('الواجبات المنشورة', '${metrics['publishedAssignments']}',
                    Icons.assignment_turned_in_outlined),
                _tile('الاختبارات المنشورة', '${metrics['publishedQuizzes']}',
                    Icons.quiz_outlined),
              ],
            ]),
            if (student) ...[
              const SizedBox(height: 12),
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('إنجازاتي التدريبية',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 6),
                            Text(
                                '${award['points']} نقطة مشاركة — ${policy['pointsPerActivity']} لكل نشاط مرة واحدة'),
                            if (_pages.first
                                .containsKey('recognitionPolicy')) ...[
                              Text(
                                  'المستوى التدريبي ${award['level']} — المتبقي للمستوى التالي ${award['pointsToNext']} نقطة'),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                  value: 1 -
                                      (award['pointsToNext'] as int) /
                                          (policy['pointsPerLevel'] as int)),
                              const Text(
                                  'المستوى محسوب على الأنشطة المحمّلة فقط، وليس رصيدًا دائمًا.'),
                            ],
                            HorizonFlow(spacing: 8, runSpacing: 4, children: [
                              if (badges.contains('first_participation'))
                                const HorizonInfoChip(
                                    avatar: Icon(Icons.star_outline),
                                    label: Text('أول مشاركة')),
                              if (badges.contains('all_activities_in_a_lesson'))
                                const HorizonInfoChip(
                                    avatar: Icon(Icons.emoji_events_outlined),
                                    label: Text('شاركت في كل أنشطة درس')),
                              if (badges.contains('all_loaded_activities'))
                                const HorizonInfoChip(
                                    avatar: Icon(Icons.done_all),
                                    label: Text('كل الأنشطة المحمّلة')),
                            ]),
                            const Text(
                                'مؤشرات خاصة بك من الدروس المحمّلة، قابلة للتغير عند تحديث الأدلة؛ ليست درجات أو شهادات أو رصيدًا ماليًا.'),
                          ]))),
            ],
            if (total > 0 && student) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: parts / total),
            ],
            const SizedBox(height: 8),
            Text(_hasMore
                ? 'هذه مؤشرات الدروس المحمّلة فقط؛ لم يُحمّل كامل فهرس الدورة.'
                : 'اكتمل جلب صفحات الدروس المنشورة حاليًا؛ هذه مؤشرات مشاركة تدريبية وليست نسبة إتمام أكاديمية.'),
            if (student && _lessons.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('الأولوية التالية في الدروس المحمّلة',
                  style: Theme.of(context).textTheme.titleMedium),
              const Text(
                  'ترتيب إرشادي من الأدلة المحمّلة: الواجبات المعادة أولًا، ثم الأنشطة غير المبدوءة.'),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final e in const {
                  'all': 'الجميع',
                  'needs_revision': 'واجبات معادة',
                  'not_started': 'لم تبدأ'
                }.entries)
                  ChoiceChip(
                      label: Text(e.value),
                      selected: _recommendationFilter == e.key,
                      onSelected: (_) =>
                          setState(() => _recommendationFilter = e.key)),
              ]),
              Text('الدروس المطابقة: ${recommendations.length}'),
              if (recommendations.isEmpty)
                const HorizonInlineEmpty(
                    'لا توجد توصيات مطابقة ضمن الدروس المحمّلة.'),
              for (final recommendation in recommendations
                  .take(_showAllRecommendations ? recommendations.length : 5))
                ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.arrow_circle_left_outlined),
                    title: Text(
                        (recommendation['lesson'] as Map)['title'] as String),
                    subtitle: Text((recommendation['revisionCount'] as int) > 0
                        ? 'واجبات معادة: ${recommendation['revisionCount']} • أنشطة لم تبدأ: ${recommendation['newCount']}'
                        : 'أنشطة لم تبدأها: ${recommendation['activityCount']}'),
                    trailing: const Icon(Icons.open_in_new, size: 17),
                    onTap: () => _openLesson(
                        recommendation['lesson'] as Map<String, dynamic>)),
              if (recommendations.length > 5)
                TextButton(
                    onPressed: () => setState(() =>
                        _showAllRecommendations = !_showAllRecommendations),
                    child: Text(_showAllRecommendations
                        ? 'عرض أول خمسة'
                        : 'عرض كل الدروس المطابقة')),
            ],
            const SizedBox(height: 4),
            Text('البيانات: ${_pages.length} صفحة محققة من الخادم',
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ]));
  }

  Future<void> _backfillLesson(Map<String, dynamic> lesson) async {
    if (_loading ||
        _role != 'student' ||
        _cohortId == null ||
        _institution == null) {
      return;
    }
    final uid = _uid, generation = _generation, cohort = _cohortId;
    bool same() =>
        mounted &&
        FirebaseAuth.instance.currentUser?.uid == uid &&
        generation == _generation &&
        cohort == _cohortId;
    setState(() => _loading = true);
    try {
      await _identity();
      await ensureAcademyAppCheck();
      if (!same()) return;
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyParticipationBackfill');
      final base = {
        'institutionId': _institution,
        'courseId': widget.courseId,
        'cohortId': cohort,
        'lessonId': lesson['lessonId']
      };
      final preview = Map<String, dynamic>.from((await callable
              .call({...base, 'action': 'preview', 'previewDigest': null}))
          .data as Map);
      if (!same()) return;
      if (preview['scope'] != 'verified_lesson_participation_backfill' ||
          preview['eligible'] is! int ||
          preview['points'] is! int ||
          preview['previewDigest'] is! String) {
        throw StateError('preview');
      }
      if (!mounted) return;
      final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('ترحيل المشاركات الموثقة'),
                  content: Text(
                      'مشاركات قابلة للترحيل: ${preview['eligible']}\nمسجلة سابقًا: ${preview['already']}\nغير مطابقة للتسجيل الحالي: ${preview['excluded']}\nالنقاط وفق السياسة الحالية: ${preview['points']}\nالسعة المتبقية: ${preview['remainingCapacity'] ?? 'غير معروفة'} إيصال. المحافظ الكبيرة تتطلب تدقيقًا ممتدًا صالحًا؛ السقف 100 ألف إيصال. بعد تغير الرصيد يلزم تحديث التدقيق. لا تُعدل الدرجات الرسمية.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إغلاق')),
                    FilledButton(
                        onPressed: preview['eligible'] == 0 ||
                                preview['canClaim'] == false
                            ? null
                            : () => Navigator.pop(ctx, true),
                        child: const Text('تأكيد الترحيل'))
                  ]));
      if (yes != true || !same()) return;
      final result = Map<String, dynamic>.from((await callable.call({
        ...base,
        'action': 'claim',
        'previewDigest': preview['previewDigest']
      }))
          .data as Map);
      if (same() && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'تم ترحيل ${result['claimed']} مشاركة؛ ${result['points']} نقطة.')));
      }
    } catch (_) {
      if (same() && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'تعذر الترحيل؛ أعد المعاينة وتحقق من التسجيل والأدلة. إذا تجاوزت المحفظة 2000 إيصال فراجع جاهزية التدقيق الممتد.')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _lessonCard(Map<String, dynamic> lesson) {
    final metrics = Map<String, dynamic>.from(lesson['metrics'] as Map);
    final total = metrics['totalPublishedActivities'] as int;
    final student = _role == 'student';
    final part = student ? metrics['participatedActivities'] as int : 0;
    final next = lesson['nextSteps'] as List;
    return Card(
        child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      leading: Icon(Icons.auto_stories_outlined,
          color: AcademyProgramVisualIdentity.token(
              context, AcademyProgramVisualIdentity.royalBlue)),
      title: Text(lesson['title'] as String,
          style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 6),
        Text('وحدة: ${lesson['unitId']} • ترتيب: ${lesson['sequence']}'),
        Text(student
            ? 'شاركت في $part من $total نشاطًا منشورًا'
            : 'الأنشطة المنشورة: $total (واجبات: ${metrics['publishedAssignments']}، اختبارات: ${metrics['publishedQuizzes']})'),
        const SizedBox(height: 6),
        TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AcademyLearningCompletionScreen(
                    courseId: widget.courseId,
                    courseTitle: widget.courseTitle,
                    programId: widget.programId,
                    lessonId: lesson['lessonId'] as String,
                    lessonTitle: lesson['title'] as String))),
            icon: const Icon(Icons.verified_outlined),
            label: const Text('توثيق إنجاز الدرس')),
        if (student && part > 0)
          TextButton.icon(
              onPressed: _loading ? null : () => _backfillLesson(lesson),
              icon: const Icon(Icons.history),
              label: const Text('معاينة وترحيل نقاط المشاركات')),
        if (student && total > 0) ...[
          const SizedBox(height: 6),
          LinearProgressIndicator(value: part / total),
          if (next.isNotEmpty)
            Text(
                next.first['reason'] == 'needs_revision'
                    ? 'مطلوب تعديل واجب مرجع'
                    : 'لديك نشاط لم تبدأه',
                style: Theme.of(context).textTheme.bodySmall),
        ],
      ]),
      trailing:
          student ? const Icon(Icons.open_in_new_rounded, size: 19) : null,
      onTap: student ? () => _openLesson(lesson) : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
          appBar: AcademyAppBar(
              title: Text(_role == 'student'
                  ? 'تقدمي في الدورة'
                  : 'تقرير أنشطة الدورة'),
              actions: [
                if (_role == 'student' &&
                    _institution != null &&
                    _cohortId != null)
                  IconButton(
                      tooltip: 'توصيات عبر الدورات',
                      icon: const Icon(Icons.route_outlined),
                      onPressed: _loading
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      AcademyCrossCourseRecommendationScreen(
                                          institutionId: _institution!,
                                          courseId: widget.courseId,
                                          cohortId: _cohortId!)))),
                IconButton(
                    tooltip: 'إعادة تحميل الأدلة',
                    onPressed:
                        _loading || _institution == null ? null : _refresh,
                    icon: const Icon(Icons.refresh))
              ]),
          body: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                itemCount: _lessons.length + 2,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(children: [
                      _header(),
                      if (_loading) const LinearProgressIndicator(),
                      if (_error != null)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Text(_error!))),
                      if (!_loading && _pages.isEmpty && _error == null)
                        const Padding(
                            padding: EdgeInsets.all(14),
                            child: Text(
                                'اختر الشعبة لعرض النشاط، أو انتظر تحميل تقرير المؤسسة.')),
                      const SizedBox(height: 10),
                    ]);
                  }
                  if (index <= _lessons.length) {
                    return _lessonCard(_lessons[index - 1]);
                  }
                  return Padding(
                      padding: const EdgeInsets.all(12),
                      child: _hasMore &&
                              (_role != 'student' || _cohortId != null)
                          ? OutlinedButton.icon(
                              onPressed: _loading ? null : _loadMore,
                              icon: const Icon(Icons.expand_more),
                              label: const Text(
                                  'تحميل المزيد من الدروس والتقدم الموثق'))
                          : _lessons.isEmpty && _pages.isNotEmpty
                              ? const HorizonInlineEmpty(
                                  'لا توجد دروس منشورة متاحة لك ضمن هذا التقرير حاليًا.')
                              : const SizedBox(height: 24));
                },
              )),
        ));
  }
}
