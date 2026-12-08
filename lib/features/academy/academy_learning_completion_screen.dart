import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'academy_completion_certificate_screen.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/academy_learning_completion_cloud.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_completion_review_queue_screen.dart';
import 'academy_learning_inbox_screen.dart';
import 'academy_cohort_completion_report_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// An independently reviewed internal learning completion record.
/// It never writes official marks, attendance, academic SIS credits or certificates.
class AcademyLearningCompletionScreen extends StatefulWidget {
  const AcademyLearningCompletionScreen(
      {super.key,
      required this.courseId,
      required this.courseTitle,
      required this.programId,
      this.lessonId,
      this.lessonTitle,
      this.initialStudentUid,
      this.initialCohortId});
  final String courseId, courseTitle, programId;
  final String? lessonId, lessonTitle, initialStudentUid, initialCohortId;
  @override
  State<AcademyLearningCompletionScreen> createState() =>
      _LearningCompletionState();
}

class _LearningCompletionState extends State<AcademyLearningCompletionScreen> {
  final _staffCohort = TextEditingController();
  final _staffStudent = TextEditingController();
  final _note = TextEditingController();
  String? _uid, _role, _inst, _cohortId, _cohortTitle, _error;
  Map<String, dynamic>? _report;
  Map<String, dynamic>? _batch;
  String? _loadedStudent, _loadedCohort;
  bool _busy = false;
  int _generation = 0;
  bool get _student => _role == 'student';
  bool get _course => widget.lessonId == null;
  @override
  void initState() {
    super.initState();
    _staffStudent.text = widget.initialStudentUid ?? '';
    _staffCohort.text = widget.initialCohortId ?? '';
    _identity().catchError((Object e) {
      if (mounted) setState(() => _error = describeError(e));
    });
  }

  @override
  void dispose() {
    _staffCohort.dispose();
    _staffStudent.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _identity() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        !user.emailVerified ||
        (_uid != null && _uid != user.uid)) {
      throw StateError('يلزم حساب مؤسسي موثّق');
    }
    final claims = (await user.getIdTokenResult()).claims;
    final inst = claims?['institutionId'], role = claims?['role'];
    if (inst is! String ||
        inst.isEmpty ||
        !const {'student', 'teacher', 'admin'}.contains(role) ||
        (_inst != null && _inst != inst) ||
        (_role != null && _role != role)) {
      throw StateError('صلاحية المؤسسة لا تطابق طلب التوثيق');
    }
    if (mounted) {
      setState(() {
        _uid = user.uid;
        _inst = inst;
        _role = role as String;
      });
    }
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
      final options = <Map<String, dynamic>>[];
      String? cursor;
      var pages = 0;
      do {
        final result =
            await FirebaseFunctions.instanceFor(region: 'us-central1')
                .sessionCallable('academyProgramAdmissions')
                .call(<String, dynamic>{
          'institutionId': _inst!,
          'action': 'registrationCohorts',
          'programId': widget.programId,
          if (cursor != null) 'cursor': cursor
        });
        final data = Map<String, dynamic>.from(result.data as Map);
        for (final raw in data['items'] as List? ?? []) {
          if (raw is Map && raw['id'] is String && raw['title'] is String) {
            options.add(Map<String, dynamic>.from(raw));
          }
        }
        cursor = data['nextCursor'] as String?;
        pages++;
      } while (cursor != null && pages < 10 && options.length < 100);
      if (!mounted) return;
      final selected = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (dialog) => SimpleDialog(
              title: const Text('اختر شعبة ذات تسجيل معتمد'),
              children: options.isEmpty
                  ? [
                      const Padding(
                          padding: EdgeInsets.all(18),
                          child: Text(
                              'لا توجد شعب متاحة؛ قبول البرنامج وحده لا يثبت التسجيل.'))
                    ]
                  : options
                      .map((row) => SimpleDialogOption(
                          onPressed: () => Navigator.pop(dialog, row),
                          child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.school_outlined),
                              title: Text(row['title'] as String))))
                      .toList()));
      if (!mounted || selected == null) return;
      setState(() {
        _generation++;
        _cohortId = selected['id'] as String;
        _cohortTitle = selected['title'] as String;
        _report = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذّر اختيار الشعبة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _cohortId != null) await _load();
  }

  String get _selectedCohort =>
      _student ? (_cohortId ?? '') : _staffCohort.text.trim();
  String get _selectedStudent =>
      _student ? (_uid ?? '') : _staffStudent.text.trim();
  Future<void> _load() async {
    if (_busy) return;
    final cohort = _selectedCohort, student = _selectedStudent;
    if (cohort.isEmpty || student.isEmpty) {
      setState(() =>
          _error = 'حدد الشعبة والطالب أولًا، ولا تستخدم رقمًا تخمينيًا.');
      return;
    }
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
      _report = null;
      _batch = null;
    });
    try {
      await _identity();
      await ensureAcademyAppCheck();
      if (_course && _role == 'teacher') {
        throw StateError('تقرير إتمام الدورة مخصص للطالب أو الإدارة المفوضة.');
      }
      final action = _course ? 'courseStatus' : 'lessonStatus';
      final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyLearningCompletion')
          .call(<String, dynamic>{
        'institutionId': _inst!,
        'action': action,
        'courseId': widget.courseId,
        'cohortId': cohort,
        'studentUid': student,
        if (!_course) 'lessonId': widget.lessonId,
      });
      if (!mounted || generation != _generation) return;
      final parsed = AcademyLearningCompletionCloud.parse(reply.data,
          courseId: widget.courseId,
          cohortId: cohort,
          studentUid: student,
          lessonId: widget.lessonId);
      if (parsed == null) {
        throw StateError('استجابة غير متوافقة مع عقد سلامة الإنجاز');
      }
      Map<String, dynamic>? snapshot;
      if (_course && _role == 'admin' && parsed['largeCourse'] == true) {
        try {
          final batchResult =
              await FirebaseFunctions.instanceFor(region: 'us-central1')
                  .sessionCallable('academyLearningCompletion')
                  .call(<String, dynamic>{
            'institutionId': _inst!,
            'action': 'batchStatus',
            'courseId': widget.courseId,
            'cohortId': cohort,
            'studentUid': student,
          });
          final batchPayload =
              Map<String, dynamic>.from(batchResult.data as Map);
          if (batchPayload['scope'] == AcademyLearningCompletionCloud.scope &&
              batchPayload['batch'] is Map) {
            snapshot = Map<String, dynamic>.from(batchPayload['batch'] as Map);
          }
        } catch (_) {
          // The snapshot may be owned by a different delegated administrator.
          // The student's canonical completion status can still be inspected.
        }
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _report = parsed;
        _batch = snapshot;
        _loadedStudent = student;
        _loadedCohort = cohort;
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() => _error = 'تعذّر عرض توثيق الإنجاز: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _action(String action) async {
    if (_busy || _report == null) return;
    final cohort = _selectedCohort, student = _selectedStudent;
    if (cohort != _loadedCohort || student != _loadedStudent) {
      setState(() =>
          _error = 'تغيّر الطالب أو الشعبة؛ أعد تحميل السجل قبل اتخاذ القرار.');
      return;
    }
    final record = _report!['record'];
    final revision = record is Map ? record['revision'] as int : 0;
    final note = _note.text.trim();
    if (const {'verifyLesson', 'rejectLesson', 'revokeLesson', 'revokeCourse'}
            .contains(action) &&
        note.length < 12) {
      setState(() =>
          _error = 'يجب توثيق السبب أو ملاحظة التحقق بما لا يقل عن 12 حرفًا.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _identity();
      await ensureAcademyAppCheck();
      await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyLearningCompletion')
          .call(<String, dynamic>{
        'institutionId': _inst!,
        'action': action,
        'courseId': widget.courseId,
        'cohortId': cohort,
        'studentUid': student,
        if (!_course) 'lessonId': widget.lessonId,
        'expectedRevision': revision,
        if (action == 'requestLesson' || action == 'verifyLesson') 'note': note,
        if (const {'rejectLesson', 'revokeLesson', 'revokeCourse'}
            .contains(action))
          'reason': note,
      });
      if (mounted) {
        _note.clear();
        setState(() => _report = null);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'لم يُعتمد الإجراء: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _error == null) await _load();
  }

  Future<void> _batchAction(String action) async {
    if (_busy ||
        _report == null ||
        _role != 'admin' ||
        _report!['largeCourse'] != true) {
      return;
    }
    final cohort = _selectedCohort, student = _selectedStudent;
    if (cohort != _loadedCohort || student != _loadedStudent) {
      setState(() => _error = 'تغيّر الطالب أو الشعبة، أعد تحميل السجل.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _identity();
      await ensureAcademyAppCheck();
      final revision = _batch?['revision'] as int? ?? 0;
      final prior = _report!['record'];
      final courseRevision = prior is Map ? prior['revision'] as int : 0;
      final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyLearningCompletion')
          .call(<String, dynamic>{
        'institutionId': _inst!,
        'action': action,
        'courseId': widget.courseId,
        'cohortId': cohort,
        'studentUid': student,
        'expectedRevision': revision,
        if (action == 'finishCourseBatch')
          'expectedCourseRevision': courseRevision,
      });
      final payload = Map<String, dynamic>.from(reply.data as Map);
      if (payload['scope'] != AcademyLearningCompletionCloud.scope ||
          payload['batch'] is! Map) {
        throw StateError('استجابة دفعات غير متوافقة');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذّر الفحص الدفعي: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _error == null) await _load();
  }

  String _status(String status) => switch (status) {
        'requested' => 'بانتظار تحقق المعلم',
        'verified' => 'تحقق المعلم؛ ينتظر الإدارة',
        'approved' => 'إنجاز داخلي معتمد',
        'rejected' => 'مرفوض؛ يمكنك إعادة الطلب',
        'revoked' => 'سُحب الاعتماد',
        'stale' => 'المحتوى تغيّر؛ يلزم إعادة تحقق',
        _ => 'لم يُقدّم طلب إنجاز بعد',
      };
  Widget _results() {
    final data = _report;
    if (data == null) return const SizedBox.shrink();
    final status = data[_course ? 'status' : 'current'] as String;
    final record = data['record'];
    final current = record is Map ? Map<String, dynamic>.from(record) : null;
    final lessonRows = _course ? (data['lessons'] as List) : const [];
    final largeCourse = _course && data['largeCourse'] == true;
    final admin = _role == 'admin', teacher = _role == 'teacher';
    final actions = <String, String>{};
    if (!_course &&
        _student &&
        const {'not_requested', 'rejected', 'revoked', 'stale'}
            .contains(status)) {
      actions['requestLesson'] = 'إرسال طلب تحقق من إنجاز الدرس';
    }
    if (!_course && teacher && status == 'requested') {
      actions['verifyLesson'] = 'توثيق تحقق المعلم';
    }
    if (!_course && admin && status == 'verified') {
      actions['approveLesson'] = 'اعتماد إنجاز الدرس';
    }
    if (!_course && admin && const {'requested', 'verified'}.contains(status)) {
      actions['rejectLesson'] = 'رفض الطلب مع السبب';
    }
    if (!_course && admin && const {'approved', 'stale'}.contains(status)) {
      actions['revokeLesson'] = 'سحب اعتماد الدرس';
    }
    if (_course &&
        admin &&
        !largeCourse &&
        data['allApproved'] == true &&
        status != 'approved') {
      actions['approveCourse'] = 'اعتماد إتمام الدورة داخليًا';
    }
    if (_course && admin && status == 'approved') {
      actions['revokeCourse'] = 'سحب اعتماد الدورة';
    }
    return HorizonPanel(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('الحالة: ${_status(status)}',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          if (_course && !_student && _inst != null)
            OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => AcademyCompletionCertificateScreen(
                            institutionId: _inst!, verificationOnly: true))),
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('التحقق من إفادة إكمال')),
          if (_course &&
              _student &&
              status == 'approved' &&
              _inst != null &&
              _cohortId != null)
            FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => AcademyCompletionCertificateScreen(
                            institutionId: _inst!,
                            courseId: widget.courseId,
                            cohortId: _cohortId!))),
                icon: const Icon(Icons.workspace_premium_outlined),
                label: const Text('إفادة إكمال الدورة')),
          if (_course) ...[
            const SizedBox(height: 8),
            Text(largeCourse
                ? (data['lessonCount'] is int
                    ? 'دروس ذات تحقق دفعي معتمد: ${data['lessonCount']}'
                    : 'دورة كبيرة (أكثر من 100 درس): التحقق المجزأ مطلوب.')
                : 'دروس منشورة ضمن الفحص: ${data['lessonCount']}'),
            Text(data['allApproved'] == true
                ? 'جميع الدروس ذات اعتماد ساري.'
                : largeCourse
                    ? 'يجب توثيق جميع الدروس ثم إجراء الفحص الدفعي عبر الإدارة.'
                    : 'بعض الدروس لم تُعتمد أو تغيّر محتواها.'),
            if (largeCourse && admin) ...[
              const SizedBox(height: 12),
              const Text(
                  'فحص آمن على صفحات من 20 درسًا؛ يلغي تغيّر المحتوى أو قرار إنجاز أي درس صلاحية الفحص.'),
              if (_batch != null) ...[
                Text('حالة الفحص: ${_batch!['status']}'),
                if (_batch!['manageable'] != true && _batch!['expired'] != true)
                  const Text(
                      'الفحص قيد التنفيذ لدى مسؤول آخر؛ يمكن استئنافه بعد انتهاء نافذته.'),
                Text(
                    'الدروس المتحقق منها: ${_batch!['processed']}، الصفحات: ${_batch!['pages']}'),
              ],
              const SizedBox(height: 8),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                if (_batch == null ||
                    _batch!['expired'] == true ||
                    (_batch!['manageable'] == true &&
                        (_batch!['status'] == 'completed' ||
                            status == 'stale')))
                  OutlinedButton.icon(
                      onPressed:
                          _busy ? null : () => _batchAction('startCourseBatch'),
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('بدء فحص جديد')),
                if (_batch?['status'] == 'scanning' &&
                    _batch?['manageable'] == true)
                  FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _batchAction('advanceCourseBatch'),
                      child: const Text('فحص 20 درسًا تالية')),
                if (_batch?['status'] == 'ready' &&
                    _batch?['manageable'] == true &&
                    status != 'approved')
                  FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _batchAction('finishCourseBatch'),
                      child: const Text('اعتماد إتمام الدورة داخليًا')),
              ]),
            ],
            ...lessonRows.map((raw) {
              final row = Map<String, dynamic>.from(raw as Map);
              return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                      row['status'] == 'approved'
                          ? Icons.verified_outlined
                          : Icons.pending_actions_outlined,
                      color: row['status'] == 'approved'
                          ? AcademyProgramVisualIdentity.green
                          : AcademyProgramVisualIdentity.amber),
                  title: Text(row['title'].toString()),
                  subtitle: Text(_status(row['status'] as String)));
            }),
          ] else ...[
            if (current?['verifierNote'] is String)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('ملاحظة المعلم: ${current!['verifierNote']}')),
            if (current?['reviewReason'] is String &&
                (current!['reviewReason'] as String).isNotEmpty)
              Text('سبب القرار: ${current['reviewReason']}'),
          ],
          const SizedBox(height: 10),
          const Text(
              'هذا توثيق إنجاز داخلي مستقل؛ لا يصدر شهادة، ولا يسجّل درجة أو حضورًا رسميًا.'),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            TextField(
                controller: _note,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: 'ملاحظات الإثبات أو السبب (عند الحاجة)'),
                maxLength: 1000),
            HorizonFlow(spacing: 8, runSpacing: 8, children: [
              for (final entry in actions.entries)
                FilledButton(
                    onPressed: _busy ? null : () => _action(entry.key),
                    child: Text(entry.value)),
            ]),
          ],
        ]));
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: Text(_course ? 'إتمام الدورة' : 'توثيق إنجاز الدرس'),
              actions: [
                IconButton(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                const AcademyLearningInboxScreen())),
                    tooltip: 'مركز الإشعارات المحفوظة',
                    icon: const Icon(Icons.notifications_outlined)),
                IconButton(
                    onPressed: _busy ? null : _load,
                    tooltip: 'تحديث حالة التوثيق',
                    icon: const Icon(Icons.refresh))
              ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            HorizonPanel(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.lessonTitle ?? widget.courseTitle,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 9),
                      const Text(
                          'سجل توثيق مستقل يتطلب تسجيلًا معتمدًا، تحقق المعلم، وموافقة الإدارة المفوّضة.'),
                      const SizedBox(height: 12),
                      if (_student)
                        OutlinedButton.icon(
                            onPressed: _busy ? null : _chooseCohort,
                            icon: const Icon(Icons.school_outlined),
                            label: Text(_cohortTitle ?? 'اختر شعبتك المعتمدة')),
                      if (_role != null && !_student) ...[
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: _staffStudent,
                            decoration: const InputDecoration(
                                labelText: 'معرّف الطالب المُخوّل للمراجعة')),
                        const SizedBox(height: 8),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: _staffCohort,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                                labelText: 'معرّف الشعبة المعتمدة')),
                        const SizedBox(height: 8),
                        if (_role == 'admin' && _course) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                              onPressed: _busy ||
                                      _staffCohort.text.trim().isEmpty
                                  ? null
                                  : () {
                                      Navigator.of(context).push(MaterialPageRoute<
                                              void>(
                                          builder: (_) =>
                                              AcademyCompletionReviewQueueScreen(
                                                  courseId: widget.courseId,
                                                  courseTitle:
                                                      widget.courseTitle,
                                                  programId: widget.programId,
                                                  cohortId: _staffCohort.text
                                                      .trim())));
                                    },
                              icon: const Icon(Icons.fact_check_outlined),
                              label: const Text(
                                  'قائمة مراجعة توثيق الإنجاز للشعبة')),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                              onPressed:
                                  _busy || _staffCohort.text.trim().isEmpty
                                      ? null
                                      : () {
                                          Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      AcademyCohortCompletionReportScreen(
                                                          courseId:
                                                              widget.courseId,
                                                          courseTitle: widget
                                                              .courseTitle,
                                                          cohortId: _staffCohort
                                                              .text
                                                              .trim())));
                                        },
                              icon: const Icon(Icons.analytics_outlined),
                              label: const Text(
                                  'تقرير سجلات إنجاز الشعبة المدققة')),
                        ],
                        OutlinedButton.icon(
                            onPressed: _busy ? null : _load,
                            icon: const Icon(Icons.policy_outlined),
                            label:
                                const Text('فحص سجل الطالب وفق تفويض القسم')),
                      ],
                    ])),
            const SizedBox(height: 12),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(14), child: Text(_error!))),
            if (_report != null) _results(),
            if (_report == null && !_busy && _error == null)
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('اختر الشعبة لتحميل السجل الداخلي المدقق.')),
          ])));
}
