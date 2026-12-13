import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/institution_visual_theme.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// V6.52: published question version bindings and cohort-wide rubric gap scan.
/// No teacher can approve their own mappings. No training score becomes official.
class AcademyCriterionInsightsScreen extends StatefulWidget {
  const AcademyCriterionInsightsScreen(
      {super.key,
      required this.institutionId,
      required this.courseId,
      required this.competency,
      required this.role});
  final String institutionId, courseId, role;
  final Map<String, dynamic> competency;
  @override
  State<AcademyCriterionInsightsScreen> createState() =>
      _CriterionInsightsState();
}

class _CriterionInsightsState extends State<AcademyCriterionInsightsScreen> {
  bool busy = false, more = false;
  String? error, cursor, status;
  int revision = 0, visible = 0, approved = 0;
  Map<String, dynamic>? cohortGapReport;
  String? scannedCohort;
  final threshold = TextEditingController();
  final cohort = TextEditingController(),
      exam = TextEditingController(),
      student = TextEditingController();
  final rows = <Map<String, dynamic>>[];
  final links = <Map<String, dynamic>>[];
  @override
  void initState() {
    super.initState();
    _loadLinks();
  }

  @override
  void dispose() {
    cohort.dispose();
    exam.dispose();
    student.dispose();
    threshold.dispose();
    super.dispose();
  }

  String get id => '${widget.competency['id']}';
  List<Map<String, dynamic>> normalized(dynamic raw) =>
      (raw as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
  Future<Map<String, dynamic>> call(String action,
      [Map<String, dynamic> extra = const {}]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('تتطلب العملية تسجيل دخول موثقًا');
    }
    final token = await user.getIdTokenResult();
    if (token.claims?['institutionId'] != widget.institutionId ||
        token.claims?['role'] != widget.role) {
      throw StateError('تغيرت صلاحيات الحساب');
    }
    await ensureAcademyAppCheck();
    final res = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyCompetencies')
        .call({
      'action': action,
      'institutionId': widget.institutionId,
      'courseId': widget.courseId,
      'competencyId': id,
      ...extra
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> _loadLinks() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await call('criterionLinksGet'), value = res['item'];
      if (!mounted) return;
      final item =
          value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
      setState(() {
        status = item['status'] as String?;
        revision = (item['revision'] as num?)?.toInt() ?? 0;
        links.clear();
        links.addAll(normalized(item['links']));
        if (links.isEmpty) {
          for (final c in normalized(widget.competency['rubric'])) {
            links.add({
              'criterionId': c['id'],
              'assignmentIds': <String>[],
              'questionIds': <String>[],
              'examQuestionRefs': <Map<String, dynamic>>[]
            });
          }
        }
      });
    } catch (e) {
      if (mounted) {
        setState(
            () => error = 'تعذر تحميل روابط المعايير: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _edit(Map<String, dynamic> link) async {
    final assignments = TextEditingController(
        text: (link['assignmentIds'] as List? ?? []).join(', '));
    final questions = TextEditingController(
        text: (link['questionIds'] as List? ?? []).join(', '));
    final examRefs = TextEditingController(
        text: normalized(link['examQuestionRefs'])
            .map(
                (r) => '${r['examId']}@${r['examRevision']}:${r['questionId']}')
            .join(', '));
    try {
      final updated = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [assignments, questions, examRefs],
              child: AlertDialog(
                  title: Text('مصادر المعيار: ${link['criterionId']}'),
                  content: SizedBox(
                      width: 510,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'أدخل معرّفات واجبات الدروس المنشورة وأسئلة البنك المعتمدة للقسم؛ '
                            'سيُتحقق من كل مرجع في الخادم قبل حفظ الربط.'),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.long)
                            ],
                            controller: assignments,
                            decoration: const InputDecoration(
                                labelText: 'معرّفات الواجبات (مفصولة بفواصل)'),
                            maxLines: 2),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.long)
                            ],
                            controller: questions,
                            decoration: const InputDecoration(
                                labelText:
                                    'معرّفات الأسئلة الفردية (مفصولة بفواصل)'),
                            maxLines: 2),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.long)
                            ],
                            controller: examRefs,
                            decoration: const InputDecoration(
                                labelText: 'أسئلة الامتحان المنشور',
                                helperText:
                                    'الصيغة: examId@revision:questionId ، مثال exam1@3:q1'),
                            maxLines: 2),
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تحديث الربط'))
                  ])));
      if (updated != true || !mounted) return;
      List<String> split(String text) => text
          .split(',')
          .map((x) => x.trim())
          .where((x) => x.isNotEmpty)
          .toSet()
          .toList();
      final parsed = <Map<String, dynamic>>[];
      for (final raw in split(examRefs.text)) {
        final match = RegExp(r'^([A-Za-z0-9_-]+)@([0-9]+):([A-Za-z0-9_-]+)$')
            .firstMatch(raw);
        if (match == null || int.tryParse(match.group(2)!) == null) {
          throw const FormatException('صيغة ربط الامتحان غير صالحة');
        }
        parsed.add({
          'examId': match.group(1)!,
          'examRevision': int.parse(match.group(2)!),
          'questionId': match.group(3)!
        });
      }
      setState(() {
        link['assignmentIds'] = split(assignments.text);
        link['questionIds'] = split(questions.text);
        link['examQuestionRefs'] = parsed;
      });
    } catch (e) {
      if (mounted) {
        setState(
            () => error = 'تحقق من صيغة روابط المعايير: ${describeError(e)}');
      }
    } finally {
      assignments.dispose();
      questions.dispose();
      examRefs.dispose();
    }
  }

  Future<void> _act(String action) async {
    if (busy) return;
    String? reason;
    if (action == 'criterionLinksReject') {
      final c = TextEditingController();
      try {
        reason = await showSettledDialog<String>(
            context: context,
            builder: (ctx) => DiscardChangesGuard(
                controllers: [c],
                child: AlertDialog(
                    title: const Text('سبب رفض ربط المعايير'),
                    content: TextField(inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.long)
                    ], controller: c, maxLines: 3),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, c.text),
                          child: const Text('رفض'))
                    ])));
      } finally {
        c.dispose();
      }
      if (reason == null || reason.trim().length < 12) return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await call(action, {
        'expectedRevision': revision,
        if (action == 'criterionLinksSave') 'links': links,
        if (reason != null) 'reason': reason.trim()
      });
      if (!mounted) return;
      setState(() {
        status = '${res['status']}';
        revision = (res['revision'] as num).toInt();
      });
    } catch (e) {
      if (mounted) {
        setState(() => error = 'لم يعتمد الخادم العملية: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _loadGaps({bool reset = false}) async {
    if (busy || cohort.text.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
      if (reset) {
        rows.clear();
        cursor = null;
        more = false;
      }
    });
    try {
      final res = await call('criterionGaps', {
        'cohortId': cohort.text.trim(),
        if (cursor != null) 'cursor': cursor
      });
      if (!mounted) return;
      setState(() {
        rows.addAll(normalized(res['criteria']));
        visible = (res['visiblePageSize'] as num?)?.toInt() ?? 0;
        approved = (res['approvedInPage'] as num?)?.toInt() ?? 0;
        more = res['hasMore'] == true;
        cursor = res['nextCursor'] as String?;
      });
    } catch (e) {
      if (mounted) {
        setState(
            () => error = 'تعذر تحليل فجوات المعايير: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _cohortGap(String action) async {
    if (busy || cohort.text.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final cohortId = cohort.text.trim();
      final report = scannedCohort == cohortId ? cohortGapReport : null;
      if ((action == 'cohortGapAdvance' || action == 'cohortGapAuto') &&
          report == null) {
        throw StateError('اقرأ حالة المسح أولًا لتحديد المراجعة الحالية');
      }
      if (action == 'cohortGapExport') {
        final data = await call(action, {'cohortId': cohortId});
        await Clipboard.setData(ClipboardData(text: '${data['csv']}'));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('نُسخ تقرير المعايير المكتمل بصيغة CSV')));
        }
        return;
      }
      final args = <String, dynamic>{'cohortId': cohortId};
      if (action == 'cohortGapStart' ||
          action == 'cohortGapAdvance' ||
          action == 'cohortGapAuto') {
        args['expectedRevision'] = (report?['revision'] as num?)?.toInt() ?? 0;
      }
      if (action == 'cohortGapAuto') {
        args['enabled'] = report?['backgroundEnabled'] != true;
      }
      if (action == 'cohortGapStart' && threshold.text.trim().isNotEmpty) {
        final value = int.tryParse(threshold.text.trim());
        if (value == null || value < 1 || value > 100) {
          throw const FormatException('الحد بين 1 و100');
        }
        args['threshold'] = value;
      }
      final response = await call(action, args);
      if (!mounted) return;
      setState(() {
        cohortGapReport = response['report'] is Map
            ? Map<String, dynamic>.from(response['report'] as Map)
            : null;
        scannedCohort = cohortId;
      });
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر إكمال مسح الشعبة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _examCoverage() async {
    if (busy || cohort.text.trim().isEmpty || exam.text.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await call('criterionExamCoverage',
          {'cohortId': cohort.text.trim(), 'examId': exam.text.trim()});
      if (!mounted) return;
      final items = normalized(result['criteria']);
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تغطية المعايير في امتحان منشور'),
                  content: SizedBox(
                      width: 520,
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                'الامتحان: ${result['examId']} • المراجعة: ${result['examRevision']}'),
                            for (final item in items)
                              ListTile(
                                  title: Text('${item['title']}'),
                                  subtitle: Text('أسئلة مرتبطة ومتحقق منها: '
                                      '${item['verifiedPublishedExamCount']}')),
                            const Text(
                                'هذه مطابقة نسخة سؤال منشور، وليست درجة طالب أو إثباتًا '
                                'لإتمام اختبار رسمي.'),
                          ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر فحص خريطة الامتحان: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _compare() async {
    if (busy ||
        cohort.text.trim().isEmpty ||
        exam.text.trim().isEmpty ||
        student.text.trim().isEmpty) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await call('officialFormativeCompare', {
        'cohortId': cohort.text.trim(),
        'examId': exam.text.trim(),
        'studentUid': student.text.trim()
      });
      if (!mounted) return;
      final formative = Map<String, dynamic>.from(res['formative'] as Map),
          official = Map<String, dynamic>.from(res['official'] as Map);
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('مقارنة منفصلة: التدريب والنتيجة الرسمية'),
                  content: SizedBox(
                      width: 520,
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                'التدريب: ${formative['score'] ?? 'بيانات غير كافية'} '
                                '• عدد الأدلة: ${formative['attemptedQuizCount']}'),
                            const Divider(),
                            Text(official['status'] == 'approved'
                                ? 'نتيجة الامتحان الرسمية المعتمدة: ${official['percent']}٪ '
                                    '• الإصدار: ${official['revision']}'
                                : 'لا توجد درجة رسمية منشورة لهذا الامتحان.'),
                            const SizedBox(height: 10),
                            const Text(
                                'لا تُجمع الدرجات ولا تُستخدم الممارسة التدريبية لإصدار نتيجة رسمية.',
                                style: TextStyle(fontWeight: FontWeight.w700)),
                          ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      if (mounted) {
        setState(() =>
            error = 'تعذر التحقق من السجلات المعتمدة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor:
                Theme.of(context).extension<InstitutionVisualTheme>()?.mode ==
                        'snow'
                    ? Theme.of(context).scaffoldBackgroundColor
                    : AcademyProgramVisualIdentity.token(
                        context, AcademyProgramVisualIdentity.mist),
            appBar: AcademyAppBar(
                title: Text(
                    _titled('المعايير والفجوات', widget.competency['title']))),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ربط المعايير بمصادرها',
                                style: Theme.of(context).textTheme.titleLarge),
                            Text(
                                'حالة الربط: ${status ?? 'لم يُنشأ'} • المراجعة: $revision'),
                            const Text(
                                'أسئلة بنك الأسئلة والواجبات المنشورة فقط؛ '
                                'تحتاج الخرائط إلى مراجعة منفصلة ولا تُعتمد كدرجات رسمية.'),
                            for (final r in links)
                              ListTile(
                                  title: Text('معيار: ${r['criterionId']}'),
                                  subtitle: Text(
                                      'الواجبات: ${(r['assignmentIds'] as List).length} '
                                      '• أسئلة البنك: ${(r['questionIds'] as List).length} '
                                      '• أسئلة الامتحان: ${(r['examQuestionRefs'] as List? ?? []).length}'),
                                  trailing: widget.role == 'teacher' &&
                                          const {'draft', 'rejected', null}
                                              .contains(status)
                                      ? IconButton(
                                          tooltip: 'تعديل الربط',
                                          icon: const Icon(Icons.edit_note),
                                          onPressed:
                                              busy ? null : () => _edit(r))
                                      : null),
                            Wrap(spacing: 8, children: [
                              if (widget.role == 'teacher' &&
                                  const {'draft', 'rejected', null}
                                      .contains(status))
                                FilledButton(
                                    onPressed: busy
                                        ? null
                                        : () => _act('criterionLinksSave'),
                                    child: const Text('حفظ المسودة')),
                              if (widget.role == 'teacher' &&
                                  const {'draft', 'rejected'}.contains(status))
                                OutlinedButton(
                                    onPressed: busy
                                        ? null
                                        : () => _act('criterionLinksSubmit'),
                                    child: const Text('إرسال للمراجعة')),
                              if (widget.role == 'admin' &&
                                  status == 'submitted') ...[
                                FilledButton(
                                    onPressed: busy
                                        ? null
                                        : () => _act('criterionLinksPublish'),
                                    child: const Text('اعتماد مستقل')),
                                OutlinedButton(
                                    onPressed: busy
                                        ? null
                                        : () => _act('criterionLinksReject'),
                                    child: const Text('رفض مع السبب'))
                              ],
                              IconButton(
                                  tooltip: 'تحديث',
                                  onPressed: busy ? null : _loadLinks,
                                  icon: const Icon(Icons.refresh)),
                            ])
                          ]))),
              const SizedBox(height: 12),
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('تقرير فجوات الأداء لكل معيار',
                                style: Theme.of(context).textTheme.titleLarge),
                            const Text(
                                'هذه إحصاءات الصفحات المحملة من تقييمات Rubric المعتمدة، '
                                'وليست نسبة إتقان جميع الطلاب. المجموعات الصغيرة تُحجب.'),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: cohort,
                                decoration: const InputDecoration(
                                    labelText: 'معرّف الشعبة المعتمدة')),
                            FilledButton.icon(
                                onPressed:
                                    busy ? null : () => _loadGaps(reset: true),
                                icon: const Icon(Icons.analytics_outlined),
                                label: const Text('تحليل الفجوات')),
                            Text(
                                'آخر صفحة: $approved تقييم معتمد من $visible سجل ظاهر'),
                            for (final r in rows)
                              ListTile(
                                  title: Text('${r['title']}'),
                                  subtitle: r['privacySuppressed'] == true
                                      ? const Text(
                                          'بيانات محجوبة لحماية الخصوصية أو نقص الأدلة')
                                      : Text(
                                          'متوسط: ${r['meanScore']}٪ • أقل من المستوى: '
                                          '${r['belowThreshold']} من ${r['assessed']} '
                                          '• فجوة: ${r['gapRatePercent']}٪')),
                            if (more)
                              OutlinedButton(
                                  onPressed: busy ? null : () => _loadGaps(),
                                  child: const Text('تحميل الصفحة التالية')),
                          ]))),
              const SizedBox(height: 12),
              if (widget.role == 'admin')
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('تقرير فجوات الشعبة الكاملة',
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              const Text(
                                  'يمر على جميع الطلاب المسجلين والمقبولين دون تكرار. '
                                  'لا تُعرض نسب أو متوسطات قبل اكتمال المسح. لكل طالب أحدث تقييم Rubric معتمد فقط.'),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: threshold,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                      labelText: 'حد الفجوة 1–100 (اختياري)')),
                              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                                OutlinedButton(
                                    onPressed: busy
                                        ? null
                                        : () => _cohortGap('cohortGapStatus'),
                                    child: const Text('قراءة حالة التقرير')),
                                FilledButton(
                                    onPressed: busy
                                        ? null
                                        : () => _cohortGap('cohortGapStart'),
                                    child:
                                        const Text('بدء / إعادة مسح الشعبة')),
                                OutlinedButton(
                                    onPressed: busy ||
                                            cohortGapReport?['status'] !=
                                                'scanning'
                                        ? null
                                        : () => _cohortGap('cohortGapAdvance'),
                                    child: const Text(
                                        'معالجة طالب والتحقق من أدلته')),
                                OutlinedButton(
                                    onPressed: busy ||
                                            cohortGapReport?['status'] !=
                                                'scanning'
                                        ? null
                                        : () => _cohortGap('cohortGapAuto'),
                                    child: Text(
                                        cohortGapReport?['backgroundEnabled'] ==
                                                true
                                            ? 'إيقاف المعالجة التلقائية'
                                            : 'تفعيل المعالجة التلقائية')),
                                OutlinedButton(
                                    onPressed: busy ||
                                            cohortGapReport?['complete'] != true
                                        ? null
                                        : () => _cohortGap('cohortGapExport'),
                                    child: const Text('نسخ تقرير CSV المكتمل')),
                              ]),
                              if (cohortGapReport != null &&
                                  scannedCohort == cohort.text.trim()) ...[
                                Text(
                                    'الحالة: ${cohortGapReport!['status']} • عولج '
                                    '${cohortGapReport!['processed']} من ${cohortGapReport!['expectedActiveCount']}'),
                                if ((cohortGapReport!['backgroundError']
                                            as String? ??
                                        '')
                                    .isNotEmpty)
                                  Text(
                                      'توقفت المعالجة التلقائية: ${cohortGapReport!['backgroundError']}'),
                                if (cohortGapReport!['stale'] == true)
                                  const Text(
                                      'مصادر البيانات تغيّرت. يجب إعادة المسح.'),
                                if (cohortGapReport!['complete'] == true) ...[
                                  Text(
                                      'الطلاب المؤهلون: ${cohortGapReport!['eligible'] ?? 'محجوب'} '
                                      '• التغطية: ${cohortGapReport!['coverageRatePercent'] ?? 'محجوبة'}٪'),
                                  for (final r in normalized(
                                      cohortGapReport!['criteria']))
                                    ListTile(
                                        title: Text('${r['title']}'),
                                        subtitle: r['privacySuppressed'] == true
                                            ? const Text(
                                                'محجوب: أقل من خمسة تقييمات صالحة')
                                            : Text(
                                                'متوسط: ${r['meanScore']}٪ • نسبة الفجوة: '
                                                '${r['gapRatePercent']}٪ • الطلاب: ${r['assessed']}')),
                                ],
                              ],
                              const Text(
                                  'يُستكمل المسح بالدفعات المحكومة؛ لا تُعتبر الأرقام '
                                  'الجزئية تقريرًا رسميًا أو درجة امتحان.'),
                            ]))),
              const SizedBox(height: 12),
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('النتيجة الرسمية مقابل التدريب',
                                style: Theme.of(context).textTheme.titleLarge),
                            const Text(
                                'عرض للقراءة فقط، يتحقق من إيصالات اعتماد الامتحان وقيد الطالب.'),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: exam,
                                decoration: const InputDecoration(
                                    labelText: 'معرّف الامتحان')),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: student,
                                decoration: const InputDecoration(
                                    labelText: 'معرّف الطالب')),
                            FilledButton.icon(
                                onPressed: busy ? null : _compare,
                                icon: const Icon(Icons.compare_arrows),
                                label: const Text('عرض المصدرين دون دمج')),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                                onPressed: busy ? null : _examCoverage,
                                icon: const Icon(Icons.rule),
                                label: const Text(
                                    'التحقق من تغطية معايير الامتحان')),
                          ]))),
              if (error != null)
                Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error))),
              if (busy) const LinearProgressIndicator(),
            ])));
  }
}

/// «base • name», or just «base» when the record has no name yet.
String _titled(String base, Object? name) {
  final text = '${name ?? ''}'.trim();
  return text.isEmpty || text == 'null' ? base : '$base • $text';
}
