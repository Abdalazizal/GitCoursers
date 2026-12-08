import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_design.dart';
import 'widgets/foundation_backfill_plan_summary.dart';

class FoundationBackfillPlanScreen extends StatelessWidget {
  const FoundationBackfillPlanScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'خطة الترحيل للدورة والشعبة',
      builder: (_) => _FoundationBackfillPlanScreenBody());
}

class _FoundationBackfillPlanScreenBody extends StatefulWidget {
  const _FoundationBackfillPlanScreenBody();

  @override
  State<_FoundationBackfillPlanScreenBody> createState() => _PlanState();
}

class _PlanState
    extends FoundationInstitutionAdminState<_FoundationBackfillPlanScreenBody> {
  final course = TextEditingController(),
      cohort = TextEditingController(),
      reason = TextEditingController();
  Map<String, dynamic>? job, outcome;
  bool loaded = false;
  @override
  void clearData() {
    loaded = false;
    job = null;
    outcome = null;
  }

  @override
  void dispose() {
    course.dispose();
    cohort.dispose();
    reason.dispose();
    super.dispose();
  }

  void accept(Map<String, dynamic> data) {
    if (data['scope'] != 'institution_backfill_plan') throw StateError('scope');
    setState(() {
      loaded = true;
      job = data['job'] == null
          ? null
          : Map<String, dynamic>.from(data['job'] as Map);
      outcome = data['outcome'] == null
          ? null
          : Map<String, dynamic>.from(data['outcome'] as Map);
    });
  }

  Future<void> load() => run(() async {
        setState(clearData);
        accept(await call('foundationWalletBackfillPlan',
            {'institutionId': institution.text.trim(), 'action': 'get'}));
      });
  bool get terminal =>
      job == null ||
      ['complete', 'cancelled', 'capped'].contains(job!['status']) ||
      job!['expired'] == true && job!['status'] != 'executing';
  Future<void> start() => run(() async {
        if (!loaded ||
            !terminal ||
            course.text.trim().isEmpty ||
            cohort.text.trim().isEmpty ||
            reason.text.trim().length < 12) {
          setState(() => message =
              'حمّل الخطة الحالية أولًا، وأدخل معرفي الدورة والشعبة وسببًا من 12 حرفًا.');
          return;
        }
        final p = {
          'institutionId': institution.text.trim(),
          'action': 'start',
          'jobId': job?['id'],
          'expectedRevision': job?['revision'] ?? 0,
          'courseId': course.text.trim(),
          'cohortId': cohort.text.trim(),
          'reason': reason.text.trim()
        };
        setState(clearData);
        accept(await call('foundationWalletBackfillPlan', p));
      });
  Future<void> step(String action, {String? confirm}) async {
    final before = job;
    if (before == null || busy || !same) return;
    if (confirm != null) {
      final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تأكيد الإجراء'),
                  content: Text(confirm),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('رجوع')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('متابعة'))
                  ]));
      if (!mounted || !same || yes != true || job != before) return;
    }
    await run(() async {
      final p = {
        'institutionId': institution.text.trim(),
        'action': action,
        'jobId': before['id'],
        'expectedRevision': before['revision']
      };
      setState(clearData);
      accept(await call('foundationWalletBackfillPlan', p,
          timeout: const Duration(seconds: 540)));
    });
  }

  Widget field(TextEditingController c, String name) => TextField(
      inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
      controller: c,
      enabled: !busy,
      decoration: InputDecoration(labelText: name));
  @override
  Widget build(BuildContext context) {
    final j = job, status = j?['status'], expired = j?['expired'] == true;
    return Theme(
        data: FoundationReportDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('خطة الترحيل للدورة والشعبة'),
                actions: [
                  IconButton(
                      tooltip: 'تحديث البيانات',
                      onPressed: busy || !same ? null : load,
                      icon: const Icon(Icons.refresh_rounded))
                ]),
            body: !same
                ? const Center(child: Text('أعد تسجيل الدخول.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    const Card(
                        child: ListTile(
                            title: Text('خطة محفوظة لمدة سبعة أيام'),
                            subtitle: Text(
                                'تمر على الدروس المنشورة وصفحات التسجيلات. لا تمنح نقاطًا دون موافقة صريحة على كل دفعة. خطة واحدة لكل مسؤول في المؤسسة.'))),
                    institutionField(),
                    FilledButton.icon(
                        onPressed: busy ? null : load,
                        icon: const Icon(Icons.refresh),
                        label: const Text('تحميل / تحديث الخطة الحالية')),
                    if (busy) const LinearProgressIndicator(),
                    if (message != null) Text(message!),
                    if (loaded && terminal) ...[
                      field(course, 'معرف الدورة'),
                      field(cohort, 'معرف الشعبة'),
                      field(reason, 'سبب الترحيل'),
                      FilledButton(
                          onPressed: busy ? null : start,
                          child: const Text('بدء خطة جديدة'))
                    ],
                    if (j != null) ...[
                      FoundationBackfillPlanSummary(job: j),
                      if (status == 'ready' && !expired)
                        FilledButton(
                            onPressed: busy ? null : () => step('preview'),
                            child: const Text('معاينة الدفعة التالية')),
                      if (status == 'pending' && !expired) ...[
                        FilledButton(
                            onPressed: busy
                                ? null
                                : () => step('approve',
                                    confirm:
                                        'تُعاد مراجعة أدلة جميع الطلاب المؤهلين والرصيد والسياسة قبل المنح. قد تكون النتيجة جزئية. لا تتغير الدرجات الرسمية.'),
                            child: const Text('اعتماد الدفعة')),
                        OutlinedButton(
                            onPressed: busy
                                ? null
                                : () => step('skip',
                                    confirm:
                                        'تجاوز هذه الدفعة دون منح أي نقاط؟'),
                            child: const Text('تجاوز الدفعة'))
                      ],
                      if (status == 'executing')
                        OutlinedButton(
                            onPressed: busy
                                ? null
                                : () => step('recover',
                                    confirm:
                                        'يُسمح بالاسترداد بعد انتهاء الحجز (10 دقائق). أعد المعاينة قبل المنح؛ قد تكون بعض النقاط مُنحت سابقًا.'),
                            child: const Text('استرداد التنفيذ المتوقف')),
                      if (['ready', 'pending'].contains(status))
                        OutlinedButton(
                            onPressed: busy
                                ? null
                                : () => step('cancel',
                                    confirm:
                                        'إلغاء الخطة لا يسترجع النقاط التي مُنحت سابقًا.'),
                            child: const Text('إلغاء الخطة')),
                    ],
                    if (outcome != null)
                      Card(
                          child: ListTile(
                              title: Text(
                                  'آخر نتيجة: ${outcome!['claimed']} مشاركة • ${outcome!['points']} نقطة'),
                              subtitle: Text(outcome!['partial'] == true
                                  ? 'معالجة جزئية'
                                  : 'اكتملت معالجة الدفعة')))
                  ])));
  }
}
