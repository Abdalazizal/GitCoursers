import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'academy_prerequisites_screen.dart';
import 'dart:convert';
import 'academy_competency_cohort_rate_screen.dart';
import 'package:file_picker/file_picker.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_competency_assessment_screen.dart';
import 'academy_competency_evidence_screen.dart';
import 'academy_competency_history_screen.dart';
import 'academy_criterion_insights_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Governed skill / competency studio. Uses live server permissions, not client claims.
/// Formative mastery never becomes an official result or a certificate.
class AcademyCompetenciesScreen extends StatefulWidget {
  const AcademyCompetenciesScreen(
      {super.key,
      required this.courseId,
      required this.courseTitle,
      required this.programId});
  final String courseId, courseTitle, programId;
  @override
  State<AcademyCompetenciesScreen> createState() => _CompetenciesState();
}

class _CompetenciesState extends State<AcademyCompetenciesScreen> {
  String? _institution,
      _role,
      _userId,
      _error,
      _cursor,
      _cohortId,
      _cohortTitle;
  bool _busy = false, _more = true, _ready = false;
  String _filter = 'all';
  final _search = TextEditingController();
  final _items = <Map<String, dynamic>>[];
  String? _exportCursor;
  int _exportPart = 0;
  bool _exportFinished = false;
  @override
  void initState() {
    super.initState();
    _identify();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _identify() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يجب تسجيل الدخول بحساب موثّق');
      }
      final result = await user.getIdTokenResult();
      final inst = result.claims?['institutionId'],
          role = result.claims?['role'];
      if (inst is! String ||
          inst.isEmpty ||
          !const {'student', 'teacher', 'admin'}.contains(role)) {
        throw StateError('لا توجد صلاحية أكاديمية لهذا الحساب');
      }
      if (!mounted) return;
      setState(() {
        _institution = inst;
        _role = role as String;
        _userId = user.uid;
      });
      if (role != 'student') await _load();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  Future<Map<String, dynamic>> _call(String action,
      [Map<String, dynamic> extra = const {}]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        user.uid != _userId ||
        !user.emailVerified ||
        _institution == null) {
      throw StateError('تغير الحساب؛ افتح الصفحة مجددًا');
    }
    await ensureAcademyAppCheck();
    final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyCompetencies')
        .call({
      'action': action,
      'institutionId': _institution,
      'courseId': widget.courseId,
      ...extra
    });
    return Map<String, dynamic>.from(reply.data as Map);
  }

  List<Map<String, dynamic>> _rows(dynamic raw) => (raw as List? ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
  Future<void> _load({bool reset = false}) async {
    if (_busy ||
        _institution == null ||
        _role == 'student' && _cohortId == null) {
      return;
    }
    if (reset) {
      setState(() {
        _items.clear();
        _cursor = null;
        _more = true;
        _ready = false;
        _exportCursor = null;
        _exportPart = 0;
        _exportFinished = false;
      });
    }
    if (!_more) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final payload =
          await _call(_role == 'student' ? 'studentMatrix' : 'list', {
        if (_cursor != null) 'cursor': _cursor,
        if (_role == 'student') 'cohortId': _cohortId,
      });
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != _userId) return;
      final next = _rows(payload['items']);
      final known = _items.map((e) => e['id']).toSet();
      setState(() {
        _items.addAll(next.where((r) => known.add(r['id'])));
        _cursor = payload['nextCursor'] as String?;
        _more = payload['hasMore'] == true;
        _ready = true;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل المهارات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseCohort() async {
    if (_busy || _institution == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ensureAcademyAppCheck();
      final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyProgramAdmissions')
          .call({
        'action': 'registrationCohorts',
        'institutionId': _institution,
        'programId': widget.programId
      });
      final rows = _rows(Map<String, dynamic>.from(reply.data as Map)['items']);
      if (!mounted) return;
      final choice = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (dialog) => SimpleDialog(
              title: const Text('اختر شعبة مسجلًا فيها رسميًا'),
              children: rows.isEmpty
                  ? [
                      const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('لا توجد شعب معتمدة متاحة لهذا الحساب.'))
                    ]
                  : [
                      for (final row in rows)
                        SimpleDialogOption(
                            onPressed: () => Navigator.pop(dialog, row),
                            child: ListTile(
                                title: Text('${row['title']}'),
                                leading: const Icon(Icons.groups_outlined)))
                    ]));
      if (!mounted || choice == null) return;
      setState(() {
        _cohortId = '${choice['id']}';
        _cohortTitle = '${choice['title']}';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر جلب الشعب: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _cohortId != null) await _load(reset: true);
  }

  Future<void> _edit([Map<String, dynamic>? existing]) async {
    if (_busy || _role == 'student') return;
    final created = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => _CompetencyEditor(initial: existing, send: _call)));
    if (created == true && mounted) await _load(reset: true);
  }

  Future<void> _act(Map<String, dynamic> row, String action) async {
    if (_busy) return;
    String? reason;
    bool? accepted;
    if (action == 'reject') {
      final ctrl = TextEditingController();
      try {
        reason = await showSettledDialog<String>(
            context: context,
            builder: (ctx) => DiscardChangesGuard(
                controllers: [ctrl],
                child: AlertDialog(
                    title: const Text('سبب رفض طلب اعتماد المهارة'),
                    content: TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: ctrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                            hintText: 'اكتب سببًا تفصيليًا لا يقل عن 8 أحرف')),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                          child: const Text('رفض مع توثيق السبب'))
                    ])));
      } finally {
        ctrl.dispose();
      }
      if (reason == null || reason.trim().length < 8) return;
    }
    if (action == 'approve' || action == 'retireDecide') {
      if (!mounted) return;
      accepted = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text(action == 'approve'
                      ? 'اعتماد الكفاءة'
                      : 'اعتماد إيقاف الكفاءة'),
                  content: Text(action == 'approve'
                      ? 'هل تمت مراجعة معايير القياس ومصادر الأدلة؟ لا يمكن للمحرر اعتماد عمله بنفسه.'
                      : 'هل تريد إيقاف الكفاءة المعتمدة؟ لا يُسمح بالإيقاف إذا كانت مطلوبة لكفاءات منشورة.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('رجوع')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تأكيد الاعتماد'))
                  ]));
      if (accepted != true) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _call(action, {
        'competencyId': row['id'],
        'expectedRevision': row['revision'],
        if (reason != null) 'reason': reason,
        if (action == 'retireDecide') 'accept': true
      });
      if (mounted) {
        setState(() {
          _busy = false;
        });
        await _load(reset: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'رفض الخادم الإجراء: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clone(Map<String, dynamic> row) async {
    if (_busy) return;
    final newId = 'comp_copy_${DateTime.now().millisecondsSinceEpoch}';
    final confirmed = await showSettledDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('نسخ كفاءة إلى مسودة مستقلة'),
                content:
                    Text('سيُنشأ سجل جديد بالمعرّف $newId. لن يُنشر تلقائيًا، '
                        'وسيحتاج إلى مراجعة مستقلة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('نسخ كمسودة'))
                ]));
    if (confirmed != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _call('clone', {
        'competencyId': row['id'],
        'newCompetencyId': newId,
        'expectedRevision': row['revision']
      });
      if (mounted) {
        setState(() => _busy = false);
        await _load(reset: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر نسخ المهارة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openAssessment(Map<String, dynamic> row) async {
    if (_institution == null || _role == null) return;
    await Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) => AcademyCompetencyAssessmentScreen(
                institutionId: _institution!,
                courseId: widget.courseId,
                competency: row,
                role: _role!,
                studentCohortId: _cohortId)));
  }

  Future<void> _inspectVersion(
      Map<String, dynamic> skill, int revision, int latest) async {
    try {
      final response = await _call('versionDetail',
          {'competencyId': skill['id'], 'sourceRevision': revision});
      if (!mounted) return;
      final entry = Map<String, dynamic>.from(response['item'] as Map);
      final compare = latest == revision
          ? null
          : await _call('versionCompare', {
              'competencyId': skill['id'],
              'sourceRevision': revision,
              'compareRevision': latest
            });
      if (!mounted) return;
      final differences = _rows(compare?['changes']);
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('نسخة موثقة رقم $revision'),
                  content: SizedBox(
                      width: 550,
                      height: 370,
                      child: ListView(children: [
                        Text(
                            'العنوان: ${entry['title']} • الحالة: ${entry['status']}'),
                        Text('الوصف: ${entry['description'] ?? ''}'),
                        Text(
                            'المخرجات: ${(entry['outcomes'] as List? ?? const []).join('، ')}'),
                        const SizedBox(height: 10),
                        for (final diff in differences)
                          ListTile(
                              title: Text('حقل متغير: ${diff['field']}'),
                              subtitle: Text(
                                  'القديم: ${diff['from']}\nالجديد: ${diff['to']}')),
                      ])),
                  actions: [
                    if (_role != 'student')
                      OutlinedButton(
                          onPressed: () =>
                              _restoreVersion(skill, revision, ctx),
                          child: const Text('استعادة كمسودة جديدة')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق')),
                  ]));
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'تعذر قراءة النسخة الموثقة: ${describeError(e)}');
      }
    }
  }

  Future<void> _restoreVersion(
      Map<String, dynamic> skill, int revision, BuildContext dialog) async {
    final newId = 'skill_${DateTime.now().microsecondsSinceEpoch}';
    try {
      await _call('restoreVersion', {
        'competencyId': skill['id'],
        'sourceRevision': revision,
        'expectedRevision': skill['revision'],
        'newCompetencyId': newId
      });
      if (!mounted) return;
      if (!context.mounted) return;
      Navigator.pop(dialog);
      await _load(reset: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('تمت الاستعادة كمسودة مستقلة تحتاج مراجعة واعتمادًا.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذرت الاستعادة: ${describeError(e)}');
      }
    }
  }

  Future<void> _history(Map<String, dynamic> row) async {
    if (_busy) return;
    try {
      final data = await _call('history', {'competencyId': row['id']});
      if (!mounted) return;
      final entries = _rows(data['items']);
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('سجل مراجعات الكفاءة'),
                  content: SizedBox(
                      width: 500,
                      height: 380,
                      child: ListView(children: [
                        const Text(
                            'النسخ المحفوظة بعد تحديث V6.46 يمكن مقارنتها واستعادتها كمسودات. النسخ القديمة غير المتاحة لا يمكن استعادتها.'),
                        for (final entry in entries)
                          ListTile(
                            leading: const Icon(Icons.history_edu_outlined),
                            title: Text(
                                'مراجعة ${entry['revision']} • ${entry['action']}'),
                            subtitle: Text(entry['hasSnapshot'] == true
                                ? 'نسخة كاملة متاحة • المستخدم: ${entry['actorUid']}'
                                : 'إيصال فقط — لا تتوفر نسخة تاريخية'),
                            trailing: entry['hasSnapshot'] == true
                                ? TextButton(
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      _inspectVersion(
                                          row,
                                          (entry['revision'] as num).toInt(),
                                          (row['revision'] as num).toInt());
                                    },
                                    child: const Text('تفاصيل ومقارنة'))
                                : null,
                          ),
                        if (data['nextBeforeRevision'] != null)
                          const Text('توجد مراجعات أقدم في صفحات السجل.')
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'تعذر استعراض سجل الكفاءة: ${describeError(e)}');
      }
    }
  }

  Future<void> _exportSkills() async {
    if (_busy || _role == 'student' || _exportFinished) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final buffer = StringBuffer();
      String? cursor = _exportCursor;
      bool more = false;
      int pages = 0, records = 0;
      do {
        final response = await _call(
            'list', {'format': 'csv', if (cursor != null) 'cursor': cursor});
        final csv = '${response['csv'] ?? ''}';
        final line = csv.indexOf('\r\n');
        if (line < 0) throw StateError('تقرير الخادم غير مكتمل');
        if (pages == 0) {
          buffer.write('$csv\r\n');
        } else {
          buffer.write('${csv.substring(line + 2)}\r\n');
        }
        records += _rows(response['items']).length;
        more = response['hasMore'] == true;
        cursor = response['nextCursor'] as String?;
        pages++;
      } while (more && pages < 10);
      final part = _exportPart + 1;
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'تصدير المهارات المعتمدة — الجزء $part',
          fileName: 'competencies_${widget.courseId}_part_$part.csv',
          type: FileType.custom,
          allowedExtensions: const ['csv'],
          bytes: Uint8List.fromList(utf8.encode(buffer.toString())));
      if (path == null || !mounted) return;
      setState(() {
        _exportCursor = cursor;
        _exportPart = part;
        _exportFinished = !more;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('جرى تجهيز $records سجلًا في الجزء $part. '
              '${more ? 'المزيد متاح في الجزء التالي.' : 'اكتمل مسح صفحات التصدير.'}')));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تصدير المهارات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int _count(String status) =>
      _items.where((e) => e['status'] == status).length;
  Widget _metric(String label, String number, IconData icon) {
    return Container(
        width: 145,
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
                  context, AcademyProgramVisualIdentity.royalBlue),
              size: 23),
          const SizedBox(height: 6),
          Text(number,
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: AcademyProgramVisualIdentity.token(
                      context, AcademyProgramVisualIdentity.deepNavy))),
          Text(label,
              style: TextStyle(
                  color: AcademyProgramVisualIdentity.token(
                      context, AcademyProgramVisualIdentity.muted)))
        ]));
  }

  Widget _card(Map<String, dynamic> row) {
    final status = '${row['status'] ?? 'unknown'}',
        isStudent = _role == 'student';
    final translated = {
      'draft': 'مسودة',
      'submitted': 'قيد المراجعة',
      'published': 'معتمدة',
      'rejected': 'مرفوضة',
      'retired': 'موقوفة'
    };
    final score = (row['score'] as num?)?.toInt();
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(
                    backgroundColor: AcademyProgramVisualIdentity.token(
                        context, AcademyProgramVisualIdentity.mist),
                    child: Icon(
                        row['kind'] == 'competency'
                            ? Icons.workspace_premium_outlined
                            : Icons.psychology_alt_outlined,
                        color: AcademyProgramVisualIdentity.token(
                            context, AcademyProgramVisualIdentity.deepNavy))),
                const SizedBox(width: 10),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('${row['title']}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 16)),
                      Text(
                          '${row['domain']} • ${row['kind'] == 'competency' ? 'كفاءة' : 'مهارة'}',
                          style: TextStyle(
                              color: AcademyProgramVisualIdentity.token(
                                  context, AcademyProgramVisualIdentity.muted)))
                    ])),
                Chip(
                    label: Text(isStudent
                        ? (row['complete'] == true
                            ? 'دليل كافٍ'
                            : 'أدلة غير كافية')
                        : (translated[status] ?? status))),
              ]),
              if (!isStudent &&
                  '${row['description'] ?? ''}'.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('${row['description']}')
              ],
              const SizedBox(height: 10),
              if (isStudent) ...[
                Text(
                    score == null
                        ? 'لم تكتمل أدلة القياس الموثقة'
                        : 'مؤشر الممارسة التدريبية: $score٪',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (score != null) ...[
                  const SizedBox(height: 5),
                  LinearProgressIndicator(
                      value: score / 100,
                      minHeight: 8,
                      borderRadius: AcademyDesignMetrics.scaled(context, 10))
                ],
                const SizedBox(height: 6),
                Text(
                    'الأدلة: ${row['attemptedQuizCount']} / ${row['requiredQuizCount']}'
                    '${row['level'] != null ? ' • المستوى: ${row['level']}' : ''}'),
                if (_cohortId != null)
                  OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      AcademyCompetencyEvidenceScreen(
                                          institutionId: _institution!,
                                          courseId: widget.courseId,
                                          competency: row,
                                          role: _role!,
                                          studentCohortId: _cohortId))),
                      icon: const Icon(Icons.folder_shared_outlined),
                      label: const Text('محفظة أدلة الأداء')),
                if (_cohortId != null)
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _openAssessment(row),
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('تقييم المعايير المُعتمد')),
                if (((row['unmetPrerequisiteCount'] as num?)?.toInt() ?? 0) > 0)
                  const Text('توجد متطلبات مهارية سابقة غير مستوفاة',
                      style:
                          TextStyle(color: AcademyProgramVisualIdentity.amber)),
              ] else ...[
                HorizonFlow(spacing: 8, runSpacing: 5, children: [
                  HorizonInfoChip(
                      label: Text(
                          'الدروس: ${(row['lessonIds'] as List? ?? const []).length}')),
                  HorizonInfoChip(
                      label: Text(
                          'التقييمات: ${(row['quizIds'] as List? ?? const []).length}')),
                  HorizonInfoChip(
                      label: Text(
                          'المعايير: ${(row['rubric'] as List? ?? const []).length}')),
                  HorizonInfoChip(label: Text('مراجعة ${row['revision']}')),
                ]),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  if (status == 'published' &&
                      _role == 'admin' &&
                      _institution != null)
                    OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        AcademyCompetencyHistoryScreen(
                                            institutionId: _institution!,
                                            courseId: widget.courseId,
                                            competencyId: '${row['id']}',
                                            title: '${row['title']}'))),
                        icon: const Icon(Icons.query_stats_outlined),
                        label: const Text('مقارنة الشعب والفترات')),
                  if (status == 'published' &&
                      _role == 'admin' &&
                      _institution != null)
                    OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        AcademyCompetencyCohortRateScreen(
                                            institutionId: _institution!,
                                            courseId: widget.courseId,
                                            competencyId: '${row['id']}',
                                            title: '${row['title']}'))),
                        icon: const Icon(Icons.groups_outlined),
                        label: const Text('تحليل إتقان جميع طلاب الشعبة')),
                  if (status == 'published')
                    OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        AcademyCompetencyEvidenceScreen(
                                            institutionId: _institution!,
                                            courseId: widget.courseId,
                                            competency: row,
                                            role: _role!))),
                        icon: const Icon(Icons.folder_shared_outlined),
                        label: const Text('محفظة أدلة الأداء')),
                  if (status == 'published' && _institution != null)
                    OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        AcademyCriterionInsightsScreen(
                                            institutionId: _institution!,
                                            courseId: widget.courseId,
                                            competency: row,
                                            role: _role!))),
                        icon: const Icon(Icons.rule_folder_outlined),
                        label: const Text('ربط المعايير وفجوات الأداء')),
                  if (status == 'published')
                    OutlinedButton.icon(
                        onPressed: _busy ? null : () => _openAssessment(row),
                        icon: const Icon(Icons.grading_outlined),
                        label: Text(_role == 'admin'
                            ? 'مراجعة تقييم المعايير'
                            : 'تقييم الطالب لكل معيار')),
                  if (const {'draft', 'rejected'}.contains(status) &&
                      row['ownerUid'] == _userId)
                    OutlinedButton.icon(
                        onPressed: _busy ? null : () => _edit(row),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('تحرير')),
                  if (const {'draft', 'rejected'}.contains(status) &&
                      row['ownerUid'] == _userId)
                    FilledButton.icon(
                        onPressed: _busy ? null : () => _act(row, 'submit'),
                        icon: const Icon(Icons.send_outlined),
                        label: const Text('إرسال للمراجعة')),
                  if (status == 'submitted' && _role == 'admin') ...[
                    FilledButton.icon(
                        onPressed: _busy ? null : () => _act(row, 'approve'),
                        icon: const Icon(Icons.verified_outlined),
                        label: const Text('اعتماد')),
                    OutlinedButton(
                        onPressed: _busy ? null : () => _act(row, 'reject'),
                        child: const Text('رفض مع سبب')),
                  ],
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _history(row),
                      icon: const Icon(Icons.history_outlined),
                      label: const Text('السجل')),
                  if (status == 'published')
                    OutlinedButton.icon(
                        onPressed: _busy ? null : () => _clone(row),
                        icon: const Icon(Icons.copy_outlined),
                        label: const Text('نسخ كمسودة')),
                  if (status == 'published' && row['ownerUid'] == _userId)
                    OutlinedButton.icon(
                        onPressed:
                            _busy ? null : () => _act(row, 'retirePropose'),
                        icon: const Icon(Icons.pause_circle_outline),
                        label: const Text('طلب إيقاف')),
                  if (status == 'published' &&
                      row['retirementPendingByUid'] != null &&
                      _role == 'admin')
                    FilledButton(
                        onPressed:
                            _busy ? null : () => _act(row, 'retireDecide'),
                        child: const Text('اعتماد الإيقاف')),
                ]),
              ],
            ])));
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
        appBar: AcademyAppBar(
            title: const Text('مركز المهارات والكفاءات'),
            actions: [
              if (_role == 'admin' || _role == 'teacher')
                IconButton(
                  tooltip: 'مركز المتطلبات السابقة المؤسسي',
                  icon: const Icon(Icons.account_tree_outlined),
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => AcademyPrerequisitesScreen(
                              courseId: widget.courseId,
                              courseTitle: widget.courseTitle))),
                ),
            ]),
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
                      borderRadius: AcademyDesignMetrics.scaled(context, 24)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('من تعريف المهارة إلى دليل الإتقان',
                            style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w900,
                                color: Colors.white)),
                        const SizedBox(height: 8),
                        Text(widget.courseTitle,
                            style: const TextStyle(
                                color: Color(0xFFDCEEFF), fontSize: 15)),
                        const SizedBox(height: 8),
                        const Text(
                            'معايير واضحة • مخرجات تعلم • ربط بالدروس والتقييمات • مراجعة مستقلة',
                            style: TextStyle(color: Color(0xFFBCEFFE))),
                      ])),
              const SizedBox(height: 16),
              if (_role != 'student')
                HorizonFlow(spacing: 8, runSpacing: 8, children: [
                  _metric('المعروض في الصفحات', '${_items.length}',
                      Icons.hub_outlined),
                  _metric('المعتمد المعروض', '${_count('published')}',
                      Icons.verified_outlined),
                  _metric('بانتظار المراجعة', '${_count('submitted')}',
                      Icons.pending_actions_outlined),
                ]),
              if (_role == 'student')
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              OutlinedButton.icon(
                                  onPressed: _busy ? null : _chooseCohort,
                                  icon: const Icon(Icons.groups_outlined),
                                  label: Text(
                                      _cohortTitle ?? 'اختر الشعبة المعتمدة')),
                              const Text(
                                  'المؤشرات تدريبية وليست درجات رسمية أو شهادات. '
                                  'لا تُعرض الكفاءات المرتبطة بدروس مغلقة.'),
                            ]))),
              const SizedBox(height: 12),
              if (_role != 'student')
                HorizonFlow(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                      onPressed: _busy || !_ready ? null : () => _edit(),
                      icon: const Icon(Icons.add),
                      label: const Text('مهارة أو كفاءة جديدة')),
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _load(reset: true),
                      icon: const Icon(Icons.refresh),
                      label: const Text('تحديث')),
                  OutlinedButton.icon(
                      onPressed:
                          _busy || _exportFinished ? null : _exportSkills,
                      icon: const Icon(Icons.file_download_outlined),
                      label: Text(_exportFinished
                          ? 'اكتمل التصدير'
                          : 'تصدير CSV • جزء ${_exportPart + 1}')),
                ]),
              const SizedBox(height: 12),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'ابحث داخل الصفحات المحملة',
                      hintText: 'اسم المهارة أو المجال')),
              const SizedBox(height: 10),
              if (_role != 'student')
                Wrap(spacing: 6, children: [
                  for (final pair in const [
                    ('all', 'الكل'),
                    ('skill', 'المهارات'),
                    ('competency', 'الكفاءات'),
                    ('published', 'المعتمدة'),
                    ('submitted', 'المراجعات')
                  ])
                    ChoiceChip(
                        label: Text(pair.$2),
                        selected: _filter == pair.$1,
                        onSelected: (_) => setState(() => _filter = pair.$1)),
                ]),
              if (_error != null)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)))),
              const SizedBox(height: 8),
              if (_busy) const LinearProgressIndicator(minHeight: 3),
              for (final row in _items.where((r) {
                final query = _search.text.trim().toLowerCase();
                return (_filter == 'all' ||
                        r['kind'] == _filter ||
                        r['status'] == _filter) &&
                    (query.isEmpty ||
                        '${r['title']}'.toLowerCase().contains(query) ||
                        '${r['domain']}'.toLowerCase().contains(query));
              })) ...[_card(row), const SizedBox(height: 6)],
              if (!_busy && _ready && _items.isEmpty)
                const Card(
                    child: Padding(
                        padding: EdgeInsets.all(22),
                        child: Text('لا توجد سجلات مؤهلة للعرض حاليًا.'))),
              if (_more && _ready)
                OutlinedButton.icon(
                    onPressed: _busy ? null : () => _load(),
                    icon: const Icon(Icons.expand_more),
                    label: const Text('تحميل الصفحة التالية')),
              const SizedBox(height: 14),
              Text(
                  'ملاحظة: إحصاءات الإدارة تخص الصفحات المحملة فقط؛ '
                  'لا تُعرض على أنها إجمالي جميع طلاب المؤسسة.',
                  style: TextStyle(
                      color: AcademyProgramVisualIdentity.token(
                          context, AcademyProgramVisualIdentity.muted))),
            ])),
      ));
}

class _CompetencyEditor extends StatefulWidget {
  const _CompetencyEditor({this.initial, required this.send});
  final Map<String, dynamic>? initial;
  final Future<Map<String, dynamic>> Function(String, Map<String, dynamic>)
      send;
  @override
  State<_CompetencyEditor> createState() => _CompetencyEditorState();
}

class _CompetencyEditorState extends State<_CompetencyEditor> {
  late final Map<String, TextEditingController> _fields;
  String _kind = 'skill';
  bool _busy = false;
  String? _error;
  String val(String field, [String fallback = '']) {
    final raw = widget.initial?[field];
    if (raw is List) return raw.map((e) => e.toString()).join('\n');
    return raw?.toString() ?? fallback;
  }

  String listIds(String field) =>
      (widget.initial?[field] as List? ?? const []).join('\n');
  String rubric() => (widget.initial?['rubric'] as List? ?? const []).isEmpty
      ? 'criterion_1 | المعارف الأساسية | 40 | فهم المبدأ\ncriterion_2 | التطبيق العملي | 60 | إنجاز المهمة'
      : (widget.initial!['rubric'] as List)
          .map((r) =>
              '${r['id']} | ${r['title']} | ${r['weight']} | ${r['description'] ?? ''}')
          .join('\n');
  String levels() => (widget.initial?['levels'] as List? ?? const []).isEmpty
      ? 'مبتدئ | 40\nمتقدم | 70\nمتقن | 100'
      : (widget.initial!['levels'] as List)
          .map((r) => '${r['title']} | ${r['threshold']}')
          .join('\n');
  @override
  void initState() {
    super.initState();
    _kind = val('kind', 'skill');
    _fields = {
      'id': TextEditingController(
          text: val('id', 'comp_${DateTime.now().millisecondsSinceEpoch}')),
      'title': TextEditingController(text: val('title')),
      'domain': TextEditingController(text: val('domain')),
      'description': TextEditingController(text: val('description')),
      'outcomes': TextEditingController(text: listIds('outcomes')),
      'lessonIds': TextEditingController(text: listIds('lessonIds')),
      'quizIds': TextEditingController(text: listIds('quizIds')),
      'prerequisiteIds':
          TextEditingController(text: listIds('prerequisiteIds')),
      'rubric': TextEditingController(text: rubric()),
      'levels': TextEditingController(text: levels()),
      'minimumEvidence':
          TextEditingController(text: val('minimumEvidence', '1')),
      'passingScore': TextEditingController(text: val('passingScore', '70')),
    };
  }

  @override
  void dispose() {
    for (final ctrl in _fields.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  String f(String key) => _fields[key]!.text.trim();
  List<String> lines(String key) => f(key)
      .split(RegExp(r'[\n,]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  List<Map<String, dynamic>> parseRubric() {
    return f('rubric')
        .split('\n')
        .where((e) => e.trim().isNotEmpty)
        .map((line) {
      final parts = line.split('|').map((e) => e.trim()).toList();
      if (parts.length < 3) {
        throw const FormatException(
            'تنسيق المعيار: المعرف | الاسم | الوزن | الوصف');
      }
      return {
        'id': parts[0],
        'title': parts[1],
        'weight': int.tryParse(parts[2]),
        'description': parts.length > 3 ? parts.skip(3).join(' | ') : ''
      };
    }).toList();
  }

  List<Map<String, dynamic>> parseLevels() {
    return f('levels')
        .split('\n')
        .where((e) => e.trim().isNotEmpty)
        .map((line) {
      final parts = line.split('|').map((e) => e.trim()).toList();
      if (parts.length != 2) {
        throw const FormatException('تنسيق المستوى: العنوان | الحد');
      }
      return {'title': parts[0], 'threshold': int.tryParse(parts[1])};
    }).toList();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.send('save', {
        'competencyId': f('id'),
        'expectedRevision': widget.initial?['revision'] ?? 0,
        'profile': {
          'kind': _kind,
          'title': f('title'),
          'domain': f('domain'),
          'description': f('description'),
          'outcomes': lines('outcomes'),
          'lessonIds': lines('lessonIds'),
          'quizIds': lines('quizIds'),
          'prerequisiteIds': lines('prerequisiteIds'),
          'rubric': parseRubric(),
          'levels': parseLevels(),
          'minimumEvidence': int.tryParse(f('minimumEvidence')),
          'passingScore': int.tryParse(f('passingScore'))
        }
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر حفظ بطاقة المهارة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget field(String key, String title, {int lines = 1, String? hint}) {
    return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.long)
            ],
            controller: _fields[key],
            maxLines: lines,
            minLines: lines == 1 ? 1 : null,
            decoration: InputDecoration(labelText: title, hintText: hint),
            enabled: key != 'id' || widget.initial == null));
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: Text(widget.initial == null
                  ? 'إنشاء مهارة أو كفاءة'
                  : 'تحرير مسودة')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                    gradient: AcademyProgramVisualIdentity.navigationFor(
                        Theme.of(context)),
                    borderRadius: AcademyDesignMetrics.scaled(context, 20)),
                child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('بطاقة المهارة المؤسسية',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold)),
                      SizedBox(height: 5),
                      Text(
                          'حدد مخرجات التعلم ومعايير الأداء ومصادر الأدلة أولًا. '
                          'الحفظ ينشئ مسودة ولا ينشر المحتوى تلقائيًا.',
                          style: TextStyle(color: Color(0xFFBCEFFE)))
                    ])),
            const SizedBox(height: 15),
            SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                      value: 'skill',
                      label: Text('مهارة'),
                      icon: Icon(Icons.psychology_outlined)),
                  ButtonSegment(
                      value: 'competency',
                      label: Text('كفاءة'),
                      icon: Icon(Icons.workspace_premium_outlined))
                ],
                selected: {
                  _kind
                },
                onSelectionChanged: (next) =>
                    setState(() => _kind = next.first)),
            const SizedBox(height: 14),
            field('id', 'المعرف الثابت'),
            field('title', 'العنوان'),
            field('domain', 'المجال'),
            field('description', 'الوصف', lines: 3),
            field('outcomes', 'مخرجات التعلم (سطر لكل مخرج)', lines: 3),
            field('lessonIds', 'معرفات الدروس المنشورة (سطر لكل درس)',
                lines: 3),
            field('quizIds',
                'معرفات الاختبارات التدريبية المنشورة (سطر لكل اختبار)',
                lines: 3, hint: 'qz_...'),
            field('prerequisiteIds', 'معرفات المهارات السابقة (اختياري)',
                lines: 2),
            field('rubric', 'معايير التقييم: المعرف | الاسم | الوزن | الوصف',
                lines: 4),
            field('levels', 'المستويات: العنوان | النسبة (تنتهي عند 100)',
                lines: 3),
            Wrap(spacing: 8, runSpacing: 8, children: [
              SizedBox(
                  width: 170,
                  child: field('minimumEvidence', 'أقل عدد أدلة مطلوبة')),
              SizedBox(
                  width: 170,
                  child: field('passingScore', 'درجة الاجتياز التدريبية %')),
            ]),
            Text(
                'أوزان معايير التقييم يجب أن تساوي 100٪. '
                'مؤشر الممارسة يُحسب من الاختبارات الفعلية المعتمدة، '
                'وليس من كتابة نسبة يدويًا.',
                style: TextStyle(
                    color: AcademyProgramVisualIdentity.token(
                        context, AcademyProgramVisualIdentity.muted))),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            const SizedBox(height: 14),
            FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('حفظ المسودة بأمان')),
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 28),
          ])));
}
