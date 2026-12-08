import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Formative rubric assessments. Human criterion scores are NOT official marks.
/// Every read/write is independently re-authorized in the callable.
class AcademyCompetencyAssessmentScreen extends StatelessWidget {
  const AcademyCompetencyAssessmentScreen(
      {super.key,
      required this.institutionId,
      required this.courseId,
      required this.competency,
      required this.role,
      this.studentCohortId});

  final String institutionId, courseId, role;
  final Map<String, dynamic> competency;
  final String? studentCohortId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مركز تقييم معايير الإتقان',
      builder: (_) => _AcademyCompetencyAssessmentScreenBody(
          institutionId: institutionId,
          courseId: courseId,
          role: role,
          competency: competency,
          studentCohortId: studentCohortId));
}

class _AcademyCompetencyAssessmentScreenBody extends StatefulWidget {
  const _AcademyCompetencyAssessmentScreenBody(
      {required this.institutionId,
      required this.courseId,
      required this.role,
      required this.competency,
      required this.studentCohortId});

  final String institutionId, courseId, role;
  final Map<String, dynamic> competency;
  final String? studentCohortId;

  @override
  State<_AcademyCompetencyAssessmentScreenBody> createState() => _State();
}

class _State extends State<_AcademyCompetencyAssessmentScreenBody> {
  final cohort = TextEditingController(),
      learner = TextEditingController(),
      cycle = TextEditingController(text: '1'),
      overall = TextEditingController();
  final scores = <String, TextEditingController>{};
  final comments = <String, TextEditingController>{};
  final quizzes = <String, String>{};
  final performanceFiles = <String, String>{};
  bool loading = false, more = false;
  String? error, cursor;
  Map<String, dynamic>? detail;
  List<Map<String, dynamic>> items = [];
  Map<String, dynamic>? pageMetrics;
  int? currentRevision;
  late final String identityUid;
  @override
  void initState() {
    super.initState();
    identityUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (widget.studentCohortId != null) cohort.text = widget.studentCohortId!;
    if (widget.role == 'student') learner.text = identityUid;
    final ids = (widget.competency['quizIds'] as List? ?? const [])
        .map((e) => '$e')
        .toList();
    for (final criterion
        in (widget.competency['rubric'] as List? ?? const [])) {
      if (criterion is! Map) continue;
      final id = '${criterion['id']}';
      scores[id] = TextEditingController();
      comments[id] = TextEditingController();
      if (ids.isNotEmpty) quizzes[id] = ids.first;
    }
  }

  @override
  void dispose() {
    cohort.dispose();
    learner.dispose();
    cycle.dispose();
    overall.dispose();
    for (final c in scores.values) {
      c.dispose();
    }
    for (final c in comments.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<Map<String, dynamic>> rows(dynamic value) => (value as List? ?? const [])
      .whereType<Map>()
      .map((x) => Map<String, dynamic>.from(x))
      .toList();
  Future<Map<String, dynamic>> call(
      String action, Map<String, dynamic> extra) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != identityUid || !user.emailVerified) {
      throw StateError('تغير الحساب أو انتهت صلاحية الجلسة');
    }
    await ensureAcademyAppCheck();
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyCompetencies')
        .call({
      'action': action,
      'institutionId': widget.institutionId,
      'courseId': widget.courseId,
      'competencyId': widget.competency['id'],
      ...extra
    });
    return Map<String, dynamic>.from(result.data as Map);
  }

  Map<String, dynamic> target() => {
        'cohortId': cohort.text.trim(),
        'studentUid':
            widget.role == 'student' ? identityUid : learner.text.trim(),
        'cycle': int.tryParse(cycle.text) ?? 0,
      };

  /// Live, server-authorized picker replaces manual identifiers for staff.
  /// The backend returns only institution-scoped approved enrollment identities.
  Future<void> chooseAuthorized({required bool students}) async {
    if (widget.role == 'student' || loading) return;
    if (students && cohort.text.trim().isEmpty) {
      setState(() => error = 'اختر الشعبة أولًا');
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      String? next;
      while (mounted) {
        final r = await call(students ? 'cohortStudents' : 'cohortDirectory', {
          'cohortId': cohort.text.trim(),
          if (next != null) 'cursor': next,
        });
        if (!mounted) return;
        final page = rows(r['items']);
        final choice = await showDialog<Map<String, dynamic>>(
            context: context,
            builder: (ctx) => SimpleDialog(
                    title: Text(
                        students ? 'اختر طالبًا مسجلًا' : 'اختر شعبة معتمدة'),
                    children: [
                      for (final item in page)
                        SimpleDialogOption(
                            onPressed: () => Navigator.pop(ctx, item),
                            child: ListTile(
                                leading: Icon(students
                                    ? Icons.person_outline
                                    : Icons.groups_outlined),
                                title: Text(students
                                    ? '${item['studentUid']}'
                                    : '${item['title']}'),
                                subtitle: students
                                    ? const Text('هوية تسجيل معتمدة')
                                    : Text('${item['id']}'))),
                      if (r['hasMore'] == true)
                        SimpleDialogOption(
                            onPressed: () =>
                                Navigator.pop(ctx, {'_next': true}),
                            child: const ListTile(
                                leading: Icon(Icons.navigate_next),
                                title: Text('المزيد'))),
                      if (page.isEmpty && r['hasMore'] != true)
                        const Padding(
                            padding: EdgeInsets.all(14),
                            child: Text('لا توجد سجلات معتمدة متاحة')),
                    ]));
        if (choice == null) return;
        if (choice['_next'] == true) {
          next = r['nextCursor'] as String?;
          continue;
        }
        setState(() {
          if (students) {
            learner.text = '${choice['studentUid']}';
          } else {
            cohort.text = '${choice['id']}';
            learner.clear();
          }
          performanceFiles.clear();
          currentRevision = null;
          detail = null;
          items = [];
          cursor = null;
          more = false;
          pageMetrics = null;
        });
        return;
      }
    } catch (e) {
      if (mounted) {
        setState(
            () => error = 'تعذر جلب السجلات المعتمدة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> loadDetail() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final response = await call('rubricDetail', target());
      if (!mounted) return;
      final row = Map<String, dynamic>.from(response['item'] as Map);
      setState(() {
        detail = row;
        currentRevision = (row['revision'] as num?)?.toInt();
      });
      if (widget.role == 'teacher') {
        overall.text = '${row['feedback'] ?? ''}';
        for (final c in rows(row['criteria'])) {
          final id = '${c['criterionId']}';
          scores[id]?.text = '${c['score']}';
          comments[id]?.text = '${c['feedback']}';
          quizzes[id] = '${c['evidenceQuizId']}';
          final selected = c['evidenceId'];
          if (selected is String && selected.isNotEmpty) {
            performanceFiles[id] = selected;
          } else {
            performanceFiles.remove(id);
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => error =
            'لا يوجد تقييم معتمد أو قابل للعرض لهذه الدورة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> loadList({bool reset = false}) async {
    if (widget.role == 'student') return;
    if (reset) {
      items = [];
      cursor = null;
      more = false;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await call('rubricList', {
        'cohortId': cohort.text.trim(),
        if (cursor != null) 'cursor': cursor
      });
      if (!mounted) return;
      setState(() {
        items.addAll(rows(r['items']));
        cursor = r['nextCursor'] as String?;
        pageMetrics = Map<String, dynamic>.from(r['metrics'] as Map);
        more = r['hasMore'] == true;
      });
    } catch (e) {
      if (mounted) {
        setState(
            () => error = 'تعذر تحميل تقييمات المعايير: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  /// Export every *currently visible assessment page* with an explicit cap.
  /// This is not the complete active-enrollment denominator, and no partial
  /// file is saved if the cursor chain changes or exceeds the safe bound.
  Future<void> exportCurrentPage() async {
    if (widget.role != 'admin' || loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final buffer = StringBuffer();
      String? next;
      final seen = <String>{};
      int pages = 0;
      while (true) {
        final data = await call('rubricList', {
          'cohortId': cohort.text.trim(),
          'format': 'csv',
          if (next != null) 'cursor': next
        });
        pages++;
        final csv = '${data['csv'] ?? ''}'.replaceFirst('\ufeff', '');
        final lines = csv.split('\r\n');
        if (lines.isEmpty || !lines.first.startsWith('"')) {
          throw StateError('تنسيق تقرير غير متوقع');
        }
        if (pages == 1) buffer.writeln('\ufeff${lines.first}');
        for (final row in lines.skip(1)) {
          if (row.isNotEmpty) buffer.writeln(row);
        }
        if (data['hasMore'] != true) break;
        final cursorValue = data['nextCursor'] as String?;
        if (cursorValue == null || !seen.add(cursorValue) || pages >= 100) {
          throw StateError(
              'تجاوز التقرير حد 1000 تقييم أو أصبح مؤشر الصفحات غير صالح');
        }
        next = cursorValue;
      }
      await FilePicker.platform.saveFile(
          dialogTitle: 'تصدير صفحات تقييمات المعايير',
          fileName:
              'rubric_${widget.competency['id']}_${cohort.text.trim()}.csv',
          type: FileType.custom,
          allowedExtensions: const ['csv'],
          bytes: Uint8List.fromList(utf8.encode(buffer.toString())));
    } catch (e) {
      if (mounted) {
        setState(() =>
            error = 'تعذر تصدير جميع الصفحات المصرّح بها: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  /// Choose only approved, server-verified files for the currently selected
  /// admitted student and matching criterion. Filenames are never trusted ids.
  Future<void> choosePerformanceEvidence(String criterionId) async {
    if (widget.role != 'teacher' || loading) return;
    if (cohort.text.trim().isEmpty || learner.text.trim().isEmpty) {
      setState(
          () => error = 'اختر الشعبة والطالب المسجل قبل اختيار ملف الدليل');
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      String? cursor;
      while (mounted) {
        final r = await call('evidenceList', {
          'cohortId': cohort.text.trim(),
          'studentUid': learner.text.trim(),
          if (cursor != null) 'cursor': cursor,
        });
        if (!mounted) return;
        final matching = rows(r['items'])
            .where((item) =>
                item['status'] == 'approved' &&
                item['criterionId'] == criterionId)
            .toList();
        final chosen = await showDialog<Map<String, dynamic>>(
            context: context,
            builder: (ctx) => SimpleDialog(
                    title: const Text('اختر دليل أداء معتمدًا لهذا المعيار'),
                    children: [
                      SimpleDialogOption(
                          onPressed: () => Navigator.pop(ctx, {'_clear': true}),
                          child: const ListTile(
                              leading: Icon(Icons.remove_circle_outline),
                              title: Text(
                                  'بدون ملف إضافي؛ الاعتماد على الاختبار الموثق'))),
                      for (final item in matching)
                        SimpleDialogOption(
                            onPressed: () => Navigator.pop(ctx, item),
                            child: ListTile(
                                leading: const Icon(Icons.verified_outlined),
                                title: Text('${item['filename']}'),
                                subtitle: Text('${item['description']}'))),
                      if (r['hasMore'] == true)
                        SimpleDialogOption(
                            onPressed: () =>
                                Navigator.pop(ctx, {'_next': true}),
                            child: const Text('المزيد من الأدلة')),
                    ]));
        if (chosen == null) return;
        if (chosen['_next'] == true) {
          cursor = r['nextCursor'] as String?;
          continue;
        }
        setState(() {
          if (chosen['_clear'] == true) {
            performanceFiles.remove(criterionId);
          } else {
            performanceFiles[criterionId] = '${chosen['evidenceId']}';
          }
        });
        return;
      }
    } catch (e) {
      if (mounted) {
        setState(
            () => error = 'تعذر اختيار الدليل المعتمد: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save() async {
    if (widget.role != 'teacher') return;
    final criterionRows = <Map<String, dynamic>>[];
    for (final entry in scores.entries) {
      criterionRows.add({
        'criterionId': entry.key,
        'score': int.tryParse(entry.value.text.trim()) ?? -1,
        'evidenceQuizId': quizzes[entry.key] ?? '',
        if (performanceFiles.containsKey(entry.key))
          'evidenceId': performanceFiles[entry.key],
        'feedback': comments[entry.key]?.text.trim() ?? ''
      });
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await call('rubricSave', {
        ...target(),
        'expectedRevision': currentRevision ?? 0,
        'criteria': criterionRows,
        'feedback': overall.text.trim()
      });
      if (!mounted) return;
      setState(() {
        currentRevision = (r['revision'] as num).toInt();
        detail = {'status': 'draft'};
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'حُفظ تقييم المعايير كمسودة، ولم تُعتمد درجات الطالب بعد.')));
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر حفظ تقييم المعايير: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> submit() async {
    if (currentRevision == null) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await call(
          'rubricSubmit', {...target(), 'expectedRevision': currentRevision});
      if (!mounted) return;
      setState(() {
        currentRevision = (r['revision'] as num).toInt();
        detail = {'status': 'submitted'};
      });
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أُرسل التقييم لمراجع مستقل.')));
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر إرسال التقييم: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> decide(Map<String, dynamic> row, bool approve) async {
    final id = '${row['studentUid']}';
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(
                    approve ? 'اعتماد تقييم المعايير' : 'رفض تقييم المعايير'),
                content: Text(approve
                    ? 'هل راجعت أدلة الاختبارات وتبرير كل معيار؟'
                    : 'سيعاد التقييم للمعلم للمراجعة مع توثيق السبب.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (confirm != true || !mounted) return;
    final reason = TextEditingController();
    if (!approve) {
      final value = await showDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [reason],
              child: AlertDialog(
                  title: const Text('سبب الرفض'),
                  content: TextField(inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.long)
                  ], controller: reason, maxLines: 3),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, reason.text),
                        child: const Text('رفض'))
                  ])));
      reason.dispose();
      if (value == null || value.trim().length < 12) return;
      await _decision(row, id, approve, value.trim());
    } else {
      reason.dispose();
      await _decision(row, id, approve, '');
    }
  }

  Future<void> _decision(
      Map<String, dynamic> row, String uid, bool accept, String reason) async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await call(accept ? 'rubricApprove' : 'rubricReject', {
        'cohortId': cohort.text.trim(),
        'studentUid': uid,
        'cycle': row['cycle'],
        'expectedRevision': row['revision'],
        if (!accept) 'reason': reason
      });
      if (!mounted) return;
      setState(() {
        loading = false;
      });
      await loadList(reset: true);
    } catch (e) {
      if (mounted) {
        setState(
            () => error = 'تعذر اعتماد قرار المراجعة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget criterionEditor() {
    final quizIds = (widget.competency['quizIds'] as List? ?? const [])
        .map((x) => '$x')
        .toList();
    final criteria = (widget.competency['rubric'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    return Column(children: [
      for (final c in criteria)
        Card(
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${c['title']} • الوزن ${c['weight']}٪',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: scores['${c['id']}'],
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'درجة المعيار 0–100')),
                      const SizedBox(height: 8),
                      AcademyDropdownFormField<String>(
                          isExpanded: true,
                          initialValue: quizIds.contains(quizzes['${c['id']}'])
                              ? quizzes['${c['id']}']
                              : null,
                          decoration: const InputDecoration(
                              labelText: 'الاختبار الذي يثبت محاولة الطالب'),
                          items: quizIds
                              .map((id) =>
                                  DropdownMenuItem(value: id, child: Text(id)))
                              .toList(),
                          onChanged: (v) => setState(() {
                                if (v != null) quizzes['${c['id']}'] = v;
                              })),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                            child: Text(
                                performanceFiles['${c['id']}'] == null
                                    ? 'دليل ملف أداء إضافي: اختياري'
                                    : 'ملف الأداء المعتمد: ${performanceFiles['${c['id']}']}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis)),
                        IconButton(
                            tooltip: 'اختيار دليل أداء معتمد من محفظة الطالب',
                            icon: const Icon(Icons.folder_open_outlined),
                            onPressed: loading
                                ? null
                                : () => choosePerformanceEvidence('${c['id']}'))
                      ]),
                      const SizedBox(height: 8),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.long)
                          ],
                          controller: comments['${c['id']}'],
                          maxLines: 2,
                          decoration: const InputDecoration(
                              labelText: 'تعليل الدرجة (12 حرفًا على الأقل)')),
                    ])))
    ]);
  }

  Widget itemCard(Map<String, dynamic> row) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                'الطالب: ${row['studentUid'] ?? 'بياناتي'} • المحاولة التقييمية ${row['cycle']}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('الحالة: ${row['status']} • المراجعة ${row['revision']}'),
            if (row['score'] != null)
              Text('الدرجة التكوينية المعتمدة: ${row['score']}٪',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            for (final c in rows(row['criteria']))
              Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                      '${c['criterionId']}: ${c['score']}٪ — ${c['feedback']}')),
            if (widget.role == 'admin' && row['status'] == 'submitted')
              HorizonFlow(spacing: 10, children: [
                FilledButton(
                    onPressed: loading ? null : () => decide(row, true),
                    child: const Text('اعتماد مستقل')),
                OutlinedButton(
                    onPressed: loading ? null : () => decide(row, false),
                    child: const Text('رفض مع سبب')),
              ]),
          ])));
  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('مركز تقييم معايير الإتقان')),
          body: Container(
              decoration: BoxDecoration(
                  gradient: AcademyProgramVisualIdentity.backgroundFor(
                      Theme.of(context))),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                        gradient: AcademyProgramVisualIdentity.navigationFor(
                            Theme.of(context)),
                        borderRadius: AcademyDesignMetrics.scaled(context, 20)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${widget.competency['title']}',
                              style: const TextStyle(
                                  fontSize: 20,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900)),
                          const SizedBox(height: 7),
                          const Text(
                              'دليل تدريبي موثق • تقدير بشري لكل معيار • مراجعة مستقلة',
                              style: TextStyle(color: Color(0xFFD6EDFF))),
                          const SizedBox(height: 5),
                          const Text('ليس درجة رسمية أو شهادة كفاءة',
                              style: TextStyle(color: Color(0xFFBCEFFE))),
                        ])),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                      child: TextField(
                          inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                          controller: cohort,
                          readOnly: widget.role == 'student',
                          decoration: const InputDecoration(
                              labelText: 'معرّف الشعبة المعتمدة'))),
                  if (widget.role != 'student')
                    IconButton(
                        tooltip: 'اختيار شعبة معتمدة',
                        icon: const Icon(Icons.groups_outlined),
                        onPressed: loading
                            ? null
                            : () => chooseAuthorized(students: false))
                ]),
                if (widget.role != 'student') ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                        child: TextField(
                            inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                            controller: learner,
                            decoration: const InputDecoration(
                                labelText: 'معرّف الطالب المسجل'))),
                    IconButton(
                        tooltip: 'اختيار طالب مسجل رسميًا',
                        icon: const Icon(Icons.person_search_outlined),
                        onPressed: loading
                            ? null
                            : () => chooseAuthorized(students: true))
                  ]),
                ],
                const SizedBox(height: 10),
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: cycle,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'دورة التقييم من 1 إلى 10')),
                const SizedBox(height: 12),
                if (widget.role == 'teacher') ...[
                  criterionEditor(),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.long)
                      ],
                      controller: overall,
                      maxLines: 3,
                      decoration: const InputDecoration(
                          labelText: 'التغذية الراجعة العامة')),
                  const SizedBox(height: 10),
                  HorizonFlow(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(
                        onPressed: loading ? null : loadDetail,
                        icon: const Icon(Icons.history),
                        label: const Text('فتح مسودة سابقة')),
                    FilledButton.icon(
                        onPressed: loading ? null : save,
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('حفظ المسودة')),
                    FilledButton.tonalIcon(
                        onPressed:
                            loading || currentRevision == null ? null : submit,
                        icon: const Icon(Icons.send_outlined),
                        label: const Text('إرسال للاعتماد')),
                  ]),
                ],
                if (widget.role == 'admin') ...[
                  FilledButton.icon(
                      onPressed: loading ? null : () => loadList(reset: true),
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('استعراض تقييمات الشعبة للمراجعة')),
                  if (pageMetrics != null)
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                                'مؤشرات الصفحة الأخيرة: ${pageMetrics!['pageCount']} تقييمًا، '
                                '${pageMetrics!['approved']} معتمدًا، '
                                '${pageMetrics!['pending']} قيد المراجعة. '
                                'هذه ليست نسبة إتقان جميع طلاب الشعبة.'))),
                  OutlinedButton.icon(
                      onPressed: loading ? null : exportCurrentPage,
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('تصدير صفحات التقييمات (حتى 1000)')),
                  for (final item in items) itemCard(item),
                  if (more)
                    OutlinedButton(
                        onPressed: loading ? null : () => loadList(),
                        child: const Text('الصفحة التالية')),
                ],
                if (widget.role == 'student') ...[
                  FilledButton.icon(
                      onPressed: loading ? null : loadDetail,
                      icon: const Icon(Icons.insights_outlined),
                      label: const Text('عرض تقييم المعايير المعتمد')),
                  if (detail != null) itemCard(detail!),
                ],
                if (loading)
                  const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator())),
                if (error != null)
                  Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))),
              ]))));
}
