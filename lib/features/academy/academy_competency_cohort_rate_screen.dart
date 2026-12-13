import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/cloud_required.dart';
import '../../core/export/safe_csv.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

import '../../app/widgets/horizon_flow.dart';

/// Reports are derived from the ENTIRE approved cohort roster, not a page of
/// assessment rows. Backend suppresses all interim ratios and small groups.
class AcademyCompetencyCohortRateScreen extends StatelessWidget {
  const AcademyCompetencyCohortRateScreen(
      {super.key,
      required this.institutionId,
      required this.courseId,
      required this.competencyId,
      required this.title});

  final String institutionId, courseId, competencyId, title;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تحليل إتقان طلاب الشعبة',
      builder: (_) => _AcademyCompetencyCohortRateScreenBody(
          institutionId: institutionId,
          courseId: courseId,
          competencyId: competencyId,
          title: title));
}

class _AcademyCompetencyCohortRateScreenBody extends StatefulWidget {
  const _AcademyCompetencyCohortRateScreenBody(
      {required this.institutionId,
      required this.courseId,
      required this.competencyId,
      required this.title});

  final String institutionId, courseId, competencyId, title;

  @override
  State<_AcademyCompetencyCohortRateScreenBody> createState() => _State();
}

class _State extends State<_AcademyCompetencyCohortRateScreenBody> {
  Map<String, dynamic>? report;
  String? cohortId, cohortTitle, error;
  bool busy = false;
  late final String loginUid;
  @override
  void initState() {
    super.initState();
    loginUid = FirebaseAuth.instance.currentUser?.uid ?? '';
  }

  Future<Map<String, dynamic>> call(
      String action, Map<String, dynamic> other) async {
    final current = FirebaseAuth.instance.currentUser;
    if (current == null || current.uid != loginUid || !current.emailVerified) {
      throw StateError('انتهت الجلسة أو تغير حساب المستخدم');
    }
    await ensureAcademyAppCheck();
    final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyCompetencies')
        .call({
      'action': action,
      'institutionId': widget.institutionId,
      'courseId': widget.courseId,
      'competencyId': widget.competencyId,
      if (cohortId != null) 'cohortId': cohortId,
      ...other
    });
    return Map<String, dynamic>.from(r.data as Map);
  }

  List<Map<String, dynamic>> rows(dynamic data) => (data as List? ?? const [])
      .whereType<Map>()
      .map((x) => Map<String, dynamic>.from(x))
      .toList();
  Future<void> selectCohort() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      String? cursor;
      while (mounted) {
        final result = await call(
            'cohortDirectory', {if (cursor != null) 'cursor': cursor});
        if (!mounted) return;
        final entries = rows(result['items']);
        final more = result['hasMore'] == true;
        final choice = await showDialog<Map<String, dynamic>>(
            context: context,
            builder: (ctx) => SimpleDialog(
                    title: const Text('اختر الشعبة المعتمدة'),
                    children: [
                      for (final row in entries)
                        SimpleDialogOption(
                            onPressed: () => Navigator.pop(ctx, row),
                            child: ListTile(
                                leading: const Icon(Icons.groups_outlined),
                                title: Text('${row['title']}'),
                                subtitle: Text('${row['id']}'))),
                      if (more)
                        SimpleDialogOption(
                            onPressed: () =>
                                Navigator.pop(ctx, {'_next': true}),
                            child: const ListTile(
                                leading: Icon(Icons.navigate_next),
                                title: Text('المزيد من الشعب'))),
                      if (entries.isEmpty && !more)
                        const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('لا توجد شعب فعالة لهذه الدورة')),
                    ]));
        if (choice == null) return;
        if (choice['_next'] == true) {
          cursor = result['nextCursor'] as String?;
          continue;
        }
        setState(() {
          cohortId = '${choice['id']}';
          cohortTitle = '${choice['title']}';
          report = null;
        });
        await status();
        return;
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر اختيار الشعبة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> status() async {
    if (cohortId == null) return;
    try {
      final r = await call('cohortRateStatus', {});
      if (mounted) {
        setState(() => report = r['report'] is Map
            ? Map<String, dynamic>.from(r['report'] as Map)
            : null);
      }
    } catch (e) {
      if (mounted) {
        setState(
            () => error = 'تعذر التحقق من حالة التقرير: ${describeError(e)}');
      }
    }
  }

  Future<void> start() async {
    if (busy || cohortId == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await call('cohortRateStart',
          {'expectedRevision': (report?['revision'] as num?)?.toInt() ?? 0});
      if (mounted) {
        setState(() => report = Map<String, dynamic>.from(r['report'] as Map));
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر بدء مسح جديد: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> advance({int steps = 1}) async {
    if (busy ||
        cohortId == null ||
        report?['status'] != 'scanning' ||
        report?['stale'] == true) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      for (int i = 0; i < steps && mounted; i++) {
        final revision = (report?['revision'] as num?)?.toInt();
        if (revision == null || report?['status'] != 'scanning') break;
        final r =
            await call('cohortRateAdvance', {'expectedRevision': revision});
        if (!mounted) return;
        setState(() => report = Map<String, dynamic>.from(r['report'] as Map));
      }
    } catch (e) {
      if (mounted) {
        setState(() => error =
            'توقف المسح بسبب تغيير البيانات أو خطأ: ${describeError(e)}');
        await status();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> toggleBackground(bool enabled) async {
    if (busy || cohortId == null || report?['status'] != 'scanning') return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await call('cohortRateAuto', {
        'expectedRevision': (report?['revision'] as num).toInt(),
        'enabled': enabled
      });
      if (mounted) {
        setState(() => report = Map<String, dynamic>.from(r['report'] as Map));
      }
    } catch (e) {
      if (mounted) {
        setState(
            () => error = 'تعذر تغيير التشغيل الخلفي: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> exportAggregate() async {
    if (report?['complete'] != true || report?['stale'] == true || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await status();
      if (report?['complete'] != true || report?['stale'] == true) {
        throw StateError('تغير مصدر التقرير');
      }
      final data =
          '\ufeff"الشعبة","المهارة","المسجلون المؤهلون","الأدلة المكتملة","المتقنون","نسبة الإتقان","تغطية الأدلة","النطاق"\r\n'
          '${[
        cohortId,
        widget.competencyId,
        for (final key in [
          'eligible',
          'evidenceComplete',
          'mastered',
          'masteryRatePercent',
          'evidenceCoveragePercent'
        ])
          report?[key],
        'تدريبي غير رسمي'
      ].map(SafeCsv.cell).join(',')}\r\n';
      await FilePicker.platform.saveFile(
          dialogTitle: 'تقرير إتقان الشعبة المعتمد',
          fileName: 'competency_cohort_${widget.competencyId}_$cohortId.csv',
          type: FileType.custom,
          allowedExtensions: const ['csv'],
          bytes: Uint8List.fromList(utf8.encode(data)));
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر تصدير تقرير مكتمل: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget indicator(String title, String value, IconData icon) => Container(
      width: 158,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: AcademyProgramVisualIdentity.cardFor(context),
          borderRadius: AcademyDesignMetrics.scaled(context, 18),
          border: Border.all(
              color: AcademyProgramVisualIdentity.token(
                  context, AcademyProgramVisualIdentity.stroke))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon,
            color: AcademyProgramVisualIdentity.token(
                context, AcademyProgramVisualIdentity.royalBlue)),
        const SizedBox(height: 7),
        Text(value,
            style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: AcademyProgramVisualIdentity.token(
                    context, AcademyProgramVisualIdentity.deepNavy))),
        Text(title,
            style: TextStyle(
                color: AcademyProgramVisualIdentity.token(
                    context, AcademyProgramVisualIdentity.muted)))
      ]));
  @override
  Widget build(BuildContext context) {
    final completed = report?['complete'] == true,
        stale = report?['stale'] == true;
    final processed = (report?['processed'] as num?)?.toInt() ?? 0;
    final expected = (report?['expectedActiveCount'] as num?)?.toInt() ?? 0;
    return Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar: AcademyAppBar(title: const Text('تحليل إتقان طلاب الشعبة')),
            body: Container(
                decoration: BoxDecoration(
                    gradient: AcademyProgramVisualIdentity.backgroundFor(
                        Theme.of(context))),
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                          gradient: AcademyProgramVisualIdentity.navigationFor(
                              Theme.of(context)),
                          borderRadius:
                              AcademyDesignMetrics.scaled(context, 24)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.title,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w900)),
                            const SizedBox(height: 9),
                            const Text(
                                'المصدر: جميع العضويات المعتمدة، والقبول، ومحاولات التدريب الموثقة',
                                style: TextStyle(color: Color(0xFFD6EDFF))),
                            const SizedBox(height: 6),
                            const Text(
                                'مؤشر تكويني لا يمثل درجة رسمية أو شهادة',
                                style: TextStyle(color: Color(0xFFBCEFFE)))
                          ])),
                  const SizedBox(height: 16),
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                OutlinedButton.icon(
                                    onPressed: busy ? null : selectCohort,
                                    icon: const Icon(Icons.groups),
                                    label:
                                        Text(cohortTitle ?? 'اختيار الشعبة')),
                                if (cohortId != null) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                      stale
                                          ? 'تغير مصدر البيانات: يجب إعادة بدء المسح'
                                          : completed
                                              ? 'اكتمل فحص جميع السجلات المعتمدة'
                                              : 'المسح غير مكتمل',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 8),
                                  LinearProgressIndicator(
                                      value: expected == 0
                                          ? 0.0
                                          : (processed / expected)
                                              .clamp(0.0, 1.0)
                                              .toDouble(),
                                      minHeight: 9),
                                  const SizedBox(height: 7),
                                  Text(
                                      'تم فحص $processed من أصل $expected عضوية نشطة'),
                                  const SizedBox(height: 10),
                                  Wrap(spacing: 8, runSpacing: 7, children: [
                                    OutlinedButton.icon(
                                        onPressed: busy ? null : status,
                                        icon: const Icon(Icons.refresh),
                                        label: const Text('تحديث الحالة')),
                                    FilledButton.icon(
                                        onPressed: busy ? null : start,
                                        icon: const Icon(Icons.restart_alt),
                                        label: Text(report == null
                                            ? 'بدء المسح'
                                            : 'إعادة المسح')),
                                    if (!completed &&
                                        !stale &&
                                        report?['status'] == 'scanning') ...[
                                      FilledButton.tonalIcon(
                                          onPressed:
                                              busy ? null : () => advance(),
                                          icon: const Icon(Icons.navigate_next),
                                          label: const Text(
                                              'فحص العضوية التالية')),
                                      OutlinedButton.icon(
                                          onPressed: busy
                                              ? null
                                              : () => advance(steps: 10),
                                          icon: const Icon(Icons.playlist_play),
                                          label: const Text('فحص 10 عضويات')),
                                    ],
                                    if (report?['status'] == 'scanning') ...[
                                      OutlinedButton.icon(
                                          onPressed: busy
                                              ? null
                                              : () => toggleBackground(report?[
                                                      'backgroundEnabled'] !=
                                                  true),
                                          icon: Icon(
                                              report?['backgroundEnabled'] ==
                                                      true
                                                  ? Icons.pause_circle_outline
                                                  : Icons.cloud_sync_outlined),
                                          label: Text(
                                              report?['backgroundEnabled'] ==
                                                      true
                                                  ? 'إيقاف الاستكمال الخلفي'
                                                  : 'استكمال تلقائي بالخلفية')),
                                      if (report?['backgroundEnabled'] == true)
                                        const Text(
                                            'الاستكمال الخلفي مُفعّل. حدّث الحالة لمشاهدة التقدّم.'),
                                      if ('${report?['backgroundError'] ?? ''}'
                                          .isNotEmpty)
                                        Text(
                                            'سبب توقف الاستكمال: ${report?['backgroundError']}',
                                            style: TextStyle(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .error)),
                                    ],
                                    if (completed && !stale)
                                      OutlinedButton.icon(
                                          onPressed:
                                              busy ? null : exportAggregate,
                                          icon: const Icon(Icons.download),
                                          label: const Text(
                                              'تصدير المؤشر المكتمل')),
                                  ]),
                                ],
                              ]))),
                  if (completed && !stale) ...[
                    const SizedBox(height: 14),
                    HorizonFlow(spacing: 9, runSpacing: 9, children: [
                      indicator('المسجلون المؤهلون',
                          '${report?['eligible'] ?? '—'}', Icons.groups),
                      indicator(
                          'مستوفو الأدلة',
                          '${report?['evidenceComplete'] ?? 'محجوب'}',
                          Icons.fact_check_outlined),
                      indicator('المتقنون', '${report?['mastered'] ?? 'محجوب'}',
                          Icons.verified_outlined),
                      indicator(
                          'نسبة الإتقان',
                          report?['masteryRatePercent'] == null
                              ? 'محجوبة'
                              : '${report?['masteryRatePercent']}٪',
                          Icons.insights_outlined),
                      indicator(
                          'تغطية الأدلة',
                          report?['evidenceCoveragePercent'] == null
                              ? 'محجوبة'
                              : '${report?['evidenceCoveragePercent']}٪',
                          Icons.auto_graph),
                      indicator(
                          'غير المقبولين',
                          '${report?['excludedUnadmitted'] ?? '—'}',
                          Icons.person_off_outlined),
                    ]),
                    if (report?['privacySuppressed'] == true)
                      const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                              'حُجبت نسب النتائج بسبب صغر حجم المجموعة (أقل من خمسة طلاب).')),
                  ],
                  if (busy)
                    const Padding(
                        padding: EdgeInsets.all(14),
                        child: Center(child: CircularProgressIndicator())),
                  if (error != null)
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))),
                ]))));
  }
}
