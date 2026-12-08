import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/academy_learning_activity_cloud.dart';
import '../../core/security/academy_firebase.dart';
import 'academy_practice_quizzes_screen.dart';
import 'academy_learning_hall_journal_screen.dart';
import 'academy_learning_hall_assets_screen.dart';
import 'learning_hall_student_rights_screen.dart';
import 'learning_hall_community_screen.dart';
import 'learning_hall_assistant_screen.dart';
import 'academy_training_assignments_screen.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Server-verified formative activity for ONE published lesson and ONE
/// independently registered cohort; not official completion or grading.
class AcademyLearningActivityScreen extends StatefulWidget {
  const AcademyLearningActivityScreen(
      {super.key,
      required this.lessonId,
      required this.lessonTitle,
      required this.programId});
  final String lessonId, lessonTitle, programId;
  @override
  State<AcademyLearningActivityScreen> createState() => _ActivityState();
}

class _ActivityState extends State<AcademyLearningActivityScreen> {
  String? _uid, _institution, _cohortId, _cohortTitle, _error;
  Map<String, dynamic>? _activity;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _identity().catchError((Object e) {
      if (mounted) setState(() => _error = describeError(e));
    });
  }

  Future<void> _identity() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        !user.emailVerified ||
        (_uid != null && _uid != user.uid)) {
      throw StateError('يجب تسجيل الدخول ببريد مؤسسي موثق');
    }
    final claims = (await user.getIdTokenResult()).claims;
    final inst = claims?['institutionId'];
    if (inst is! String ||
        inst.isEmpty ||
        claims?['role'] != 'student' ||
        (_institution != null && _institution != inst)) {
      throw StateError('يلزم حساب طالب مُخوّل في المؤسسة نفسها');
    }
    if (!mounted) return;
    setState(() {
      _uid = user.uid;
      _institution = inst;
    });
  }

  Future<void> _chooseCohort() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _identity();
      await ensureAcademyAppCheck();
      String? cursor;
      var pages = 0;
      final options = <Map<String, dynamic>>[];
      do {
        final response =
            await FirebaseFunctions.instanceFor(region: 'us-central1')
                .sessionCallable('academyProgramAdmissions')
                .call(<String, dynamic>{
          'institutionId': _institution!,
          'action': 'registrationCohorts',
          'programId': widget.programId,
          if (cursor != null) 'cursor': cursor,
        });
        final data = Map<String, dynamic>.from(response.data as Map);
        for (final row in data['items'] as List? ?? []) {
          if (row is Map && row['id'] is String && row['title'] is String) {
            options.add(Map<String, dynamic>.from(row));
          }
        }
        cursor = data['nextCursor'] as String?;
        if (options.length >= 100 || ++pages >= 10) break;
      } while (cursor != null);
      if (!mounted) return;
      final selection = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (dialog) => SimpleDialog(
                title: const Text('اختر الشعبة المسجلة والمعتمدة'),
                children: options.isEmpty
                    ? [
                        const Padding(
                            padding: EdgeInsets.all(18),
                            child: Text(
                                'لا يوجد تسجيل شعبة مستقل ومعتمد. قبول البرنامج وحده لا يكفي.'))
                      ]
                    : options
                        .map((option) => SimpleDialogOption(
                            onPressed: () => Navigator.pop(dialog, option),
                            child: ListTile(
                                dense: true,
                                leading:
                                    const Icon(Icons.verified_user_outlined),
                                title: Text(option['title'].toString()))))
                        .toList(),
              ));
      if (!mounted || selection == null) return;
      setState(() {
        _cohortId = selection['id'] as String;
        _cohortTitle = selection['title'] as String;
        _activity = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر اختيار الشعبة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _cohortId != null) await _refresh();
  }

  Future<void> _refresh() async {
    if (_busy || _cohortId == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _activity = null;
    });
    try {
      await _identity();
      await ensureAcademyAppCheck();
      final selected = _cohortId!;
      final response =
          await FirebaseFunctions.instanceFor(region: 'us-central1')
              .sessionCallable('academyLearningActivity')
              .call(<String, dynamic>{
        'institutionId': _institution!,
        'action': 'lesson',
        'lessonId': widget.lessonId,
        'cohortId': selected,
      });
      if (!mounted || selected != _cohortId) return;
      final parsed = AcademyLearningActivityCloud.parse(response.data,
          lessonId: widget.lessonId, cohortId: selected);
      if (parsed == null) throw StateError('بيانات النشاط لا تطابق عقد الأمان');
      setState(() => _activity = parsed);
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'تعذر تحميل النشاط الموثّق: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openActivity(bool quiz) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => quiz
            ? AcademyPracticeQuizzesScreen(
                lessonId: widget.lessonId,
                lessonTitle: widget.lessonTitle,
                programId: widget.programId)
            : AcademyTrainingAssignmentsScreen(
                lessonId: widget.lessonId,
                lessonTitle: widget.lessonTitle,
                programId: widget.programId)));
    if (mounted && _cohortId != null) await _refresh();
  }

  Widget _metric(String label, String value, IconData icon) {
    return SizedBox(
        width: 160,
        child: Card(
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon,
                          color: AcademyProgramVisualIdentity.token(
                              context, AcademyProgramVisualIdentity.royalBlue)),
                      const SizedBox(height: 8),
                      Text(value,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w900)),
                      Text(label, style: Theme.of(context).textTheme.bodySmall),
                    ]))));
  }

  Widget _entry(Map<dynamic, dynamic> raw, {required bool quiz}) {
    final row = Map<String, dynamic>.from(raw);
    final status = row['status'];
    final statusLabel = quiz
        ? (status == 'attempted' ? 'تمت المشاركة' : 'لم تبدأ المحاولة')
        : (status == 'reviewed'
            ? 'راجعها المعلم'
            : status == 'submitted'
                ? 'بانتظار المعلم'
                : status == 'returned'
                    ? 'مطلوب تعديل الإجابة'
                    : 'لم يتم التسليم');
    final best = quiz && row['bestPercentage'] is int
        ? ' • أفضل محاولة: ${row['bestPercentage']}٪'
        : '';
    return Card(
        child: ListTile(
            leading: Icon(
                quiz ? Icons.quiz_outlined : Icons.assignment_outlined,
                color: AcademyProgramVisualIdentity.token(
                    context, AcademyProgramVisualIdentity.royalBlue)),
            title: Text(row['title'].toString()),
            subtitle: Text('$statusLabel$best'),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => _openActivity(quiz)));
  }

  @override
  Widget build(BuildContext context) {
    final data = _activity;
    final metrics =
        data != null ? Map<String, dynamic>.from(data['metrics'] as Map) : null;
    final tasks = data?['assignments'] as List? ?? [];
    final quizzes = data?['quizzes'] as List? ?? [];
    final next = data?['nextSteps'] as List? ?? [];
    final count = metrics?['totalPublishedActivities'] as int? ?? 0;
    final percent = metrics?['participationPercent'] as int?;
    return Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
          appBar:
              AcademyAppBar(title: const Text('مركز نشاطي التدريبي'), actions: [
            IconButton(
                onPressed: _busy || _cohortId == null ? null : _refresh,
                tooltip: 'تحديث السجلات الموثقة',
                icon: const Icon(Icons.refresh)),
          ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            HorizonPanel(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.lessonTitle,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      const Text(
                          'هذه لوحة مشاركة تدريبية تعتمد على الواجبات والمحاولات المسجلة في الخادم. لا تثبت إتمام الدرس أو حضور الشعبة أو الدرجة أو الشهادة الرسمية.'),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                          onPressed: _busy ? null : _chooseCohort,
                          icon: const Icon(Icons.school_outlined),
                          label:
                              Text(_cohortTitle ?? 'اختر شعبة بتسجيل معتمد')),
                    ])),
            if (_cohortId != null)
              Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.auto_stories_outlined),
                    label: const Text(
                        'دفتر التعلم الشخصي السحابي: قراءة وصوت وفيديو وPDF'),
                    onPressed: _busy || _institution == null
                        ? null
                        : () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    AcademyLearningHallJournalScreen(
                                        institutionId: _institution!,
                                        cohortId: _cohortId!,
                                        lessonId: widget.lessonId,
                                        lessonTitle: widget.lessonTitle))),
                  )),
            if (_cohortId != null)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.folder_shared_outlined),
                    label:
                        const Text('الملفات المؤسسية للدرس: معاينة وتنزيل آمن'),
                    onPressed: _busy || _institution == null
                        ? null
                        : () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                                builder: (_) => AcademyLearningHallAssetsScreen(
                                    institutionId: _institution!,
                                    cohortId: _cohortId!,
                                    lessonId: widget.lessonId,
                                    lessonTitle: widget.lessonTitle))),
                  )),
            if (_cohortId != null && _activity?['courseId'] is String)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: HorizonFlow(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.forum_outlined),
                      label: const Text('نقاشات الدرس بإشراف المعلم'),
                      onPressed: _busy || _institution == null
                          ? null
                          : () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => LearningHallCommunityScreen(
                                      institutionId: _institution!,
                                      courseId:
                                          _activity!['courseId'] as String,
                                      lessonId: widget.lessonId,
                                      cohortId: _cohortId!))),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.video_call_outlined),
                      label: const Text('جلساتي المباشرة'),
                      onPressed: _busy || _institution == null
                          ? null
                          : () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => LearningHallCommunityScreen(
                                      institutionId: _institution!,
                                      courseId:
                                          _activity!['courseId'] as String,
                                      lessonId: widget.lessonId,
                                      cohortId: _cohortId!,
                                      initialLive: true))),
                    ),
                  ])),
            if (_cohortId != null && _activity?['courseId'] is String)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text(
                        'المساعد الذكي بالمصادر المعتمدة (موافقة اختيارية)'),
                    onPressed: _busy || _institution == null
                        ? null
                        : () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                                builder: (_) => LearningHallAssistantScreen(
                                    institutionId: _institution!,
                                    courseId: _activity!['courseId'] as String,
                                    lessonId: widget.lessonId,
                                    cohortId: _cohortId!))),
                  )),
            if (_cohortId != null && _activity?['courseId'] is String)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.policy_outlined),
                    label: const Text(
                        'الاطلاع على حقوق التشغيل والتنزيل المعتمدة للدرس'),
                    onPressed: _busy || _institution == null
                        ? null
                        : () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                                builder: (_) => LearningHallStudentRightsScreen(
                                    institutionId: _institution!,
                                    courseId: _activity!['courseId'] as String,
                                    lessonId: widget.lessonId,
                                    cohortId: _cohortId!))),
                  )),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(14), child: Text(_error!))),
            if (metrics != null) ...[
              const SizedBox(height: 14),
              Text('ملخص المشاركة في هذا الدرس',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                _metric('واجبات منشورة', '${metrics['publishedAssignments']}',
                    Icons.assignment_outlined),
                _metric(
                    'قيد مراجعة المعلم',
                    '${metrics['submittedAssignments']}',
                    Icons.rate_review_outlined),
                _metric('تحتاج تعديلًا', '${metrics['returnedAssignments']}',
                    Icons.edit_note_outlined),
                _metric(
                    'واجبات راجعها المعلم',
                    '${metrics['reviewedAssignments']}',
                    Icons.check_circle_outline),
                _metric('اختبارات قصيرة', '${metrics['publishedQuizzes']}',
                    Icons.quiz_outlined),
                _metric('اختبارات بدأت بها', '${metrics['attemptedQuizzes']}',
                    Icons.fact_check_outlined),
                _metric(
                    'متوسط أفضل محاولة تدريبية',
                    metrics['averageBestPracticePercent'] == null
                        ? '—'
                        : '${metrics['averageBestPracticePercent']}٪',
                    Icons.insights_outlined),
              ]),
              const SizedBox(height: 14),
              HorizonPanel(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            'مشاركة في الأنشطة المنشورة: ${count == 0 ? '—' : '$percent٪'}',
                            style: Theme.of(context).textTheme.titleMedium),
                        if (count > 0) ...[
                          const SizedBox(height: 8),
                          LinearProgressIndicator(value: (percent ?? 0) / 100),
                          const SizedBox(height: 6),
                          Text(
                              '${metrics['participatedActivities']} من $count نشاطًا'),
                        ] else
                          const Text(
                              'لا توجد أنشطة منشورة في هذا الدرس حاليًا.'),
                        const SizedBox(height: 8),
                        const Text(
                            'مؤشر المشاركة لا يساوي إكمال الدورة أو النجاح الأكاديمي.'),
                      ])),
              if (next.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('ما الذي أبدأ به الآن؟',
                    style: Theme.of(context).textTheme.titleMedium),
                for (final item in next.whereType<Map>())
                  Card(
                      child: ListTile(
                          leading: const Icon(Icons.arrow_circle_left_outlined),
                          title: Text(item['title'].toString()),
                          subtitle: Text(item['reason'] == 'needs_revision'
                              ? 'أعد تسليم الواجب بعد التعديل'
                              : 'نشاط منشور لم تبدأه'),
                          onTap: () => _openActivity(item['kind'] == 'quiz'))),
              ],
              const SizedBox(height: 18),
              Text('الواجبات', style: Theme.of(context).textTheme.titleMedium),
              for (final item in tasks.whereType<Map>())
                _entry(item, quiz: false),
              const SizedBox(height: 12),
              Text('الاختبارات التدريبية',
                  style: Theme.of(context).textTheme.titleMedium),
              for (final item in quizzes.whereType<Map>())
                _entry(item, quiz: true),
            ],
            if (data == null && !_busy && _error == null)
              const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                      'اختر شعبة معتمدة لعرض نشاطك الموثّق في هذا الدرس.')),
          ]),
        ));
  }
}
