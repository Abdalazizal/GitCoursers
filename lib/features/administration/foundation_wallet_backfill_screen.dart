import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'foundation_backfill_plan_screen.dart';
import 'widgets/foundation_backfill_directory_panel.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';

/// Root-only, explicitly selected historical evidence migration; server owns all amounts.
class FoundationWalletBackfillScreen extends StatelessWidget {
  const FoundationWalletBackfillScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'الترحيل التاريخي الجماعي',
      builder: (_) => _FoundationWalletBackfillScreenBody());
}

class _FoundationWalletBackfillScreenBody extends StatefulWidget {
  const _FoundationWalletBackfillScreenBody();

  @override
  State<_FoundationWalletBackfillScreenBody> createState() => _BackfillState();
}

class _BackfillState extends FoundationInstitutionAdminState<
    _FoundationWalletBackfillScreenBody> {
  final course = TextEditingController(),
      cohort = TextEditingController(),
      lesson = TextEditingController(),
      students = TextEditingController(),
      reason = TextEditingController();
  Map<String, dynamic>? result, previewRequest;
  final history = <Map<String, dynamic>>[];
  String? historyCursor, directoryCursor, rosterCursor;
  String? directoryKind;
  bool rosterPage = false;
  List<Map<String, dynamic>> directoryRows = [];
  @override
  void clearData() {
    result = null;
    previewRequest = null;
    history.clear();
    historyCursor = null;
    directoryCursor = null;
    rosterCursor = null;
    directoryKind = null;
    directoryRows = [];
    rosterPage = false;
    course.clear();
    cohort.clear();
    lesson.clear();
    students.clear();
    reason.clear();
  }

  @override
  void dispose() {
    for (final c in [course, cohort, lesson, students, reason]) {
      c.dispose();
    }
    super.dispose();
  }

  void changed(String _) => setState(() {
        result = null;
        previewRequest = null;
        message = null;
        rosterCursor = null;
        rosterPage = false;
        directoryCursor = null;
        directoryKind = null;
        directoryRows = [];
      });
  Widget field(TextEditingController c, String title, {int lines = 1}) =>
      TextField(
          inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
          controller: c,
          enabled: !busy,
          decoration: InputDecoration(labelText: title),
          maxLines: lines,
          onChanged: changed);
  Future<void> loadDirectory(String kind, {bool more = false}) => run(() async {
        final id = course.text.trim();
        if (kind != 'courses' && id.isEmpty) {
          setState(() => message = 'أدخل معرف الدورة أولًا.');
          return;
        }
        final cursor = more && directoryKind == kind ? directoryCursor : null;
        setState(() {
          directoryKind = null;
          directoryRows = [];
          directoryCursor = null;
        });
        final r = await call('foundationWalletBackfillDirectory', {
          'institutionId': institution.text.trim(),
          if (kind != 'courses') 'courseId': id,
          'action': kind,
          'cursor': cursor
        });
        if (r['scope'] != 'institution_backfill_directory' ||
            r['action'] != kind) {
          throw StateError('scope');
        }
        setState(() {
          directoryKind = kind;
          directoryRows = (r['items'] as List)
              .map((v) => Map<String, dynamic>.from(v as Map))
              .toList();
          directoryCursor = r['nextCursor'] as String?;
        });
      });
  void selectDirectory(String value) {
    final kind = directoryKind;
    if (kind == 'courses') {
      course.text = value;
      cohort.clear();
      lesson.clear();
    } else if (kind == 'lessons') {
      lesson.text = value;
    } else if (kind == 'cohorts') {
      cohort.text = value;
    }
    changed(value);
  }

  Future<void> previewRoster({bool more = false}) => run(() async {
        if (reason.text.trim().length < 12 ||
            [course, cohort, lesson].any((c) => c.text.trim().isEmpty)) {
          setState(() =>
              message = 'اختر الدورة والشعبة والدرس وأدخل سببًا من 12 حرفًا.');
          return;
        }
        final cursor = more ? rosterCursor : null;
        final p = <String, dynamic>{
          'institutionId': institution.text.trim(),
          'courseId': course.text.trim(),
          'cohortId': cohort.text.trim(),
          'lessonId': lesson.text.trim(),
          'reason': reason.text.trim(),
          'action': 'preview'
        };
        setState(() {
          result = null;
          previewRequest = null;
          rosterPage = false;
          rosterCursor = null;
        });
        final r = await call(
            'foundationWalletBackfillDirectory', {...p, 'cursor': cursor},
            timeout: const Duration(seconds: 540));
        if (r['scope'] != 'institution_selected_students_lesson_backfill' ||
            r['action'] != 'preview') {
          throw StateError('scope');
        }
        setState(() {
          result = r;
          previewRequest = p;
          rosterCursor = r['nextCursor'] as String?;
          rosterPage = true;
        });
      });
  Future<void> preview() => run(() async {
        final ids = students.text
            .trim()
            .split(RegExp(r'[,،\s]+'))
            .where((v) => v.isNotEmpty)
            .toList();
        if (ids.isEmpty ||
            ids.length > 8 ||
            ids.toSet().length != ids.length ||
            reason.text.trim().length < 12 ||
            [course, cohort, lesson].any((c) => c.text.trim().isEmpty)) {
          setState(() => message =
              'أدخل معرفات الدورة والشعبة والدرس، من طالب إلى 8 دون تكرار، وسببًا من 12 حرفًا على الأقل.');
          return;
        }
        final p = <String, dynamic>{
          'institutionId': institution.text.trim(),
          'courseId': course.text.trim(),
          'cohortId': cohort.text.trim(),
          'lessonId': lesson.text.trim(),
          'action': 'preview',
          'reason': reason.text.trim(),
          'students': [
            for (final id in ids) {'studentUid': id, 'previewDigest': null}
          ]
        };
        setState(() {
          result = null;
          previewRequest = null;
          rosterPage = false;
          rosterCursor = null;
        });
        final r = await call('foundationWalletBatchBackfill', p,
            timeout: const Duration(seconds: 540));
        if (r['scope'] != 'institution_selected_students_lesson_backfill' ||
            r['action'] != 'preview') {
          throw StateError('scope');
        }
        setState(() {
          result = r;
          previewRequest = p;
        });
      });
  Future<void> claim() async {
    final p = previewRequest, r = result;
    if (p == null || r == null || busy || !same) return;
    final selected = [
      for (final row in r['items'] as List)
        if (row['status'] == 'preview' &&
            row['canClaim'] == true &&
            (row['eligible'] as num) > 0)
          {
            'studentUid': row['studentUid'],
            'previewDigest': row['previewDigest']
          }
    ];
    if (selected.isEmpty) return;
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد الترحيل الجماعي'),
                content: Text(
                    'سيُعاد التحقق من الأدلة والسياسة والرصيد لكل طالب من ${selected.length} طلاب. قد تنجح بعض العمليات دون الأخرى. لا تتغير الدرجات الرسمية.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تنفيذ'))
                ]));
    if (!mounted ||
        !same ||
        yes != true ||
        previewRequest != p ||
        result != r) {
      return;
    }
    await run(() async {
      setState(() => previewRequest = null);
      final out = await call('foundationWalletBatchBackfill',
          {...p, 'action': 'claim', 'students': selected},
          timeout: const Duration(seconds: 540));
      if (out['scope'] != 'institution_selected_students_lesson_backfill' ||
          out['action'] != 'claim') {
        throw StateError('scope');
      }
      setState(() => result = out);
    });
  }

  Future<void> loadHistory({bool more = false}) => run(() async {
        final r = await call('foundationWalletBackfillHistory', {
          'institutionId': institution.text.trim(),
          'cursor': more ? historyCursor : null
        });
        if (r['scope'] != 'institution_administrative_backfill_audit') {
          throw StateError('scope');
        }
        setState(() {
          if (!more) history.clear();
          history.addAll((r['items'] as List)
              .map((v) => Map<String, dynamic>.from(v as Map)));
          historyCursor = r['nextCursor'] as String?;
        });
      });
  String status(Object? s) =>
      const {
        'preview': 'تمت المعاينة',
        'claimed': 'تم الترحيل',
        'unchanged': 'لا تغيير',
        'conflict': 'تغيرت البيانات؛ أعد المعاينة',
        'ineligible': 'غير مؤهل',
        'capacity': 'تجاوز سعة المحفظة',
        'audit_required': 'يلزم تدقيق ممتد صالح',
        'failed': 'تعذر التحقق'
      }[s] ??
      'غير معروف';
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('الترحيل التاريخي الجماعي'),
              actions: [
                IconButton(
                    tooltip: 'خطة دورة وشعبة',
                    onPressed: busy || !same
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    const FoundationBackfillPlanScreen())),
                    icon: const Icon(Icons.account_tree_outlined))
              ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (!same)
              const Text('تغير الحساب؛ أعد فتح الشاشة.')
            else ...[
              institutionField(),
              const Card(
                  child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                          'ترحيل المشاركات الموثقة في درس واحد لمجموعة محددة. تُطبق سياسة النقاط الحالية. لا يُنقل أي دليل ناقص ولا تُمنح نقاط مرتين. المحافظ فوق 2000 إيصال تحتاج تدقيقًا ممتدًا صالحًا قبل كل عملية تغير الرصيد.'))),
              field(course, 'معرف الدورة'),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                    onPressed: busy ? null : () => loadDirectory('courses'),
                    icon: const Icon(Icons.school_outlined),
                    label: const Text('الدورات المنشورة')),
                OutlinedButton.icon(
                    onPressed: busy ? null : () => loadDirectory('cohorts'),
                    icon: const Icon(Icons.groups),
                    label: const Text('الشعب المعتمدة')),
                OutlinedButton.icon(
                    onPressed: busy ? null : () => loadDirectory('lessons'),
                    icon: const Icon(Icons.menu_book),
                    label: const Text('الدروس المنشورة'))
              ]),
              if (directoryKind != null)
                FoundationBackfillDirectoryPanel(
                    title: directoryKind == 'courses'
                        ? 'الدورات'
                        : directoryKind == 'lessons'
                            ? 'الدروس'
                            : 'الشعب',
                    rows: directoryRows,
                    idKey: directoryKind == 'courses'
                        ? 'courseId'
                        : directoryKind == 'lessons'
                            ? 'lessonId'
                            : 'cohortId',
                    onSelect: selectDirectory,
                    onMore: () => loadDirectory(directoryKind!, more: true),
                    hasMore: directoryCursor != null,
                    busy: busy),
              field(cohort, 'معرف الشعبة'),
              field(lesson, 'معرف الدرس'),
              field(students, 'معرفات الطلاب (حتى 8، افصل بينها بفاصلة أو سطر)',
                  lines: 4),
              field(reason, 'سبب الترحيل الإداري', lines: 2),
              FilledButton(
                  onPressed: busy ? null : () => previewRoster(),
                  child: const Text('معاينة دفعة من سجل الشعبة')),
              OutlinedButton(
                  onPressed: busy ? null : preview,
                  child: const Text('معاينة الطلاب المحددين يدويًا')),
              if (rosterPage &&
                  result != null &&
                  result!.containsKey('scanned'))
                Text(
                    'السجلات المفحوصة: ${result!["scanned"]} • المستبعدة: ${result!["excluded"]}'),
              if (rosterPage && rosterCursor != null)
                OutlinedButton(
                    onPressed: busy ? null : () => previewRoster(more: true),
                    child:
                        const Text('معاينة الدفعة التالية (دون منح تلقائي)')),
              if (busy) const LinearProgressIndicator(),
              if (message != null) Text(message!),
              if (result != null) ...[
                Card(
                    child: ListTile(
                        title: Text('النقاط: ${result!['points']}'),
                        subtitle: Text(
                            'المشاركات المرحّلة: ${result!['claimed']} • ${result!['partial'] == true ? 'نتائج جزئية' : 'اكتملت المعالجة'}'))),
                for (final row in result!['items'] as List)
                  Card(
                      child: ListTile(
                          title: Text('${row['studentUid']}'),
                          subtitle: Text(
                              '${status(row['status'])}${row['status'] == 'preview' ? ' • مؤهلة ${row['eligible']} • سابقة ${row['already']} • مستبعدة ${row['excluded']} • نقاط ${row['points']}' : row['status'] == 'claimed' ? ' • ${row['claimed']} نشاط • ${row['points']} نقطة' : ''}')))
              ],
              if (previewRequest != null)
                FilledButton(
                    onPressed: busy ? null : claim,
                    child: const Text('تأكيد ترحيل المؤهلين')),
              const Divider(),
              OutlinedButton(
                  onPressed: busy ? null : () => loadHistory(),
                  child: const Text('سجل الترحيل الإداري للمؤسسة')),
              for (final r in history)
                Card(
                    child: ListTile(
                        title: Text(r['status'] == 'recorded'
                            ? '${r['studentUid']} • ${r['points']} نقطة'
                            : 'سجل غير مطابق'),
                        subtitle: r['status'] == 'recorded'
                            ? Text(
                                '${r['courseId']} / ${r['lessonId']} • ${r['claimed']} نشاط\nالمدير: ${r['actor']} • ${r['reason']}\n${DateTime.fromMillisecondsSinceEpoch(r['createdAtMs'] as int).toLocal()}')
                            : null)),
              if (historyCursor != null)
                OutlinedButton(
                    onPressed: busy ? null : () => loadHistory(more: true),
                    child: const Text('المزيد من سجل الترحيل')),
            ]
          ])));
}
