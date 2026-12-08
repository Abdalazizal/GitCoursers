import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_official_results_cloud.dart';
import 'academy_imported_corrections_screen.dart';
import '../assessments/academy_exam_desk_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Institution staff grade register. Approvals are deliberately server-side;
/// this form is not a substitute for institution-issued exam source material.
class AcademyOfficialResultsScreen extends StatelessWidget {
  const AcademyOfficialResultsScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'سجل النتائج والاعتمادات المؤسسية',
      builder: (_) => _AcademyOfficialResultsScreenBody());
}

class _AcademyOfficialResultsScreenBody extends StatefulWidget {
  const _AcademyOfficialResultsScreenBody();

  @override
  State<_AcademyOfficialResultsScreenBody> createState() =>
      _AcademyOfficialResultsScreenState();
}

class _AcademyOfficialResultsScreenState
    extends State<_AcademyOfficialResultsScreenBody> {
  final AcademyOfficialResultsCloud _api = AcademyOfficialResultsCloud();
  final TextEditingController _find = TextEditingController();
  List<Map<String, dynamic>> _records = [];
  String _role = '';
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final identity = await _api.identity();
      final rows = await _api.queue();
      if (mounted) {
        setState(() {
          _role = identity.role;
          _records = rows;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _act(Future<dynamic> Function() action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('حُفظت العملية على الخادم مع سجل تدقيق')));
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text('تعذرت العملية دون تغيير النتيجة: ${describeError(e)}')));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _findRecord() async {
    final id = _find.text.trim();
    if (id.isEmpty) return;
    Map<String, dynamic>? found;
    final ok = await _act(() async {
      found = await _api.get(id);
    });
    if (ok && found != null && mounted) {
      setState(() {
        _records = [found!, ..._records.where((r) => r['recordId'] != id)];
      });
    }
  }

  Future<void> _decide(Map<String, dynamic> row, String action) async {
    final ok = await _act(() => _api.decision(
        row['recordId'] as String, action, row['revision'] as int));
    if (ok) await _reload();
  }

  Future<void> _history(Map<String, dynamic> row) async {
    List<Map<String, dynamic>> events = [];
    final ok = await _act(() async {
      events = await _api.history(row['recordId'] as String);
    });
    if (!ok || !mounted) return;
    await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text('تاريخ ${row['recordId']} — محفوظ على الخادم'),
              content: SizedBox(
                  width: 540,
                  height: 420,
                  child: ListView(children: [
                    for (final event in events)
                      ListTile(
                        title: Text(
                            'الإصدار ${event['revision']} • ${event['action']}'),
                        subtitle: Text(_eventDescription(event)),
                      ),
                  ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إغلاق'))
              ],
            ));
  }

  String _eventDescription(Map<String, dynamic> event) {
    final lines = <String>['المراجع: ${event['actorUid']} • ${event['at']}'];
    if (event['reason'] is String) lines.add('سبب القرار: ${event['reason']}');
    final snapshot = event['approvedSnapshot'];
    if (snapshot is Map) {
      lines.add('نتيجة الاعتماد: '
          '${snapshot['percent'] ?? 'إنجاز'} • ساري: ${snapshot['active']}');
    }
    return lines.join('\n');
  }

  String _statusText(dynamic value) {
    const labels = {
      'draft': 'مسودة',
      'submitted': 'بانتظار الاعتماد',
      'approved': 'معتمد',
      'revoked': 'مسحوب'
    };
    return labels[value] ?? '$value';
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    final current = row?['current'] is Map
        ? Map<String, dynamic>.from(row!['current'] as Map)
        : null;
    final pending = row?['pending'] is Map
        ? Map<String, dynamic>.from(row!['pending'] as Map)
        : null;
    final effective = pending?['record'] is Map
        ? Map<String, dynamic>.from(pending!['record'] as Map)
        : current;
    final recordId = TextEditingController(text: '${row?['recordId'] ?? ''}');
    final studentUid =
        TextEditingController(text: '${row?['studentUid'] ?? ''}');
    final disciplineId =
        TextEditingController(text: '${row?['disciplineId'] ?? ''}');
    final storedLink = pending?['courseContext'] ?? row?['courseContext'];
    final courseContext = storedLink is Map
        ? Map<String, dynamic>.from(storedLink)
        : <String, dynamic>{};
    final departmentId =
        TextEditingController(text: '${courseContext['departmentId'] ?? ''}');
    final cohortId =
        TextEditingController(text: '${courseContext['cohortId'] ?? ''}');
    final trackId =
        TextEditingController(text: '${courseContext['trackId'] ?? ''}');
    final reference =
        TextEditingController(text: '${row?['sourceReference'] ?? ''}');
    final score = TextEditingController(text: '${effective?['percent'] ?? ''}');
    final completedAt = TextEditingController(
        text:
            '${effective?['completedAt'] ?? DateTime.now().toUtc().toIso8601String()}');
    final reason = TextEditingController(text: '${pending?['reason'] ?? ''}');
    String kind = '${row?['kind'] ?? 'assessment'}';
    String result = '${effective?['result'] ?? 'passed'}';
    String mode =
        '${pending?['mode'] ?? (current == null ? 'initial' : 'correction')}';
    try {
      await showDialog<void>(
          context: context,
          builder: (dialogContext) => DiscardChangesGuard(
                  controllers: [
                    recordId,
                    studentUid,
                    disciplineId,
                    departmentId,
                    cohortId,
                    trackId,
                    reference,
                    score,
                    completedAt,
                    reason
                  ],
                  child: StatefulBuilder(
                      builder: (dialogContext, update) => AlertDialog(
                            title: Text(row == null
                                ? 'إعداد نتيجة مؤسسية جديدة'
                                : 'تصحيح أو سحب نتيجة مؤسسية'),
                            content: SizedBox(
                                width: 520,
                                child: SingleChildScrollView(
                                    child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                      const Text(
                                          'اعتماد النتيجة يتطلب معلّمًا/محررًا ثم مسؤولًا آخر. '
                                          'السجلات المحلية ليست إثباتًا رسميًا.'),
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: recordId,
                                          readOnly: row != null,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'معرّف النتيجة (حروف لاتينية/أرقام/_)')),
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: studentUid,
                                          readOnly: row != null,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'معرّف الطالب UID في Firebase')),
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: disciplineId,
                                          readOnly: row != null,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'معرّف التخصص المنشور على الخادم')),
                                      const Padding(
                                          padding:
                                              EdgeInsets.symmetric(vertical: 8),
                                          child: Text(
                                              'لإدخال درجة، حدد القسم والشعبة والمقرر المسجل فيه الطالب. '
                                              'يتحقق الخادم من التسجيل عند الحفظ والاعتماد.')),
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: departmentId,
                                          readOnly: courseContext.isNotEmpty,
                                          decoration: const InputDecoration(
                                              labelText: 'القسم التعليمي')),
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: cohortId,
                                          readOnly: courseContext.isNotEmpty,
                                          decoration: const InputDecoration(
                                              labelText: 'الشعبة')),
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: trackId,
                                          readOnly: courseContext.isNotEmpty,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'المقرر أو المسار المنشور')),
                                      AcademyDropdownFormField<String>(
                                          isExpanded: true,
                                          initialValue: kind,
                                          decoration: const InputDecoration(
                                              labelText: 'نوع السجل'),
                                          items: const [
                                            DropdownMenuItem(
                                                value: 'assessment',
                                                child: Text('تقييم بدرجة')),
                                            DropdownMenuItem(
                                                value: 'achievement',
                                                child: Text('إثبات إكمال'))
                                          ],
                                          onChanged: row == null
                                              ? (v) => update(() => kind = v!)
                                              : null),
                                      if (current != null)
                                        AcademyDropdownFormField<String>(
                                            isExpanded: true,
                                            initialValue: mode,
                                            decoration: const InputDecoration(
                                                labelText: 'نوع الإجراء'),
                                            items: const [
                                              DropdownMenuItem(
                                                  value: 'correction',
                                                  child: Text('تصحيح النتيجة')),
                                              DropdownMenuItem(
                                                  value: 'revoke',
                                                  child: Text('سحب الاعتماد'))
                                            ],
                                            onChanged: pending == null
                                                ? (v) => update(() => mode = v!)
                                                : null),
                                      if (mode != 'revoke') ...[
                                        TextField(
                                            inputFormatters: [
                                              LengthLimitingTextInputFormatter(
                                                  TextLimits.short)
                                            ],
                                            controller: reference,
                                            readOnly: row != null,
                                            decoration: const InputDecoration(
                                                labelText:
                                                    'مرجع الاختبار أو وثيقة التقييم الأصلية')),
                                        if (kind == 'assessment') ...[
                                          TextField(
                                              inputFormatters: [
                                                LengthLimitingTextInputFormatter(
                                                    TextLimits.short)
                                              ],
                                              controller: score,
                                              keyboardType:
                                                  TextInputType.number,
                                              decoration: const InputDecoration(
                                                  labelText: 'الدرجة من 100')),
                                          AcademyDropdownFormField<String>(
                                              isExpanded: true,
                                              initialValue: result,
                                              decoration: const InputDecoration(
                                                  labelText: 'قرار النجاح'),
                                              items: const [
                                                DropdownMenuItem(
                                                    value: 'passed',
                                                    child: Text('ناجح')),
                                                DropdownMenuItem(
                                                    value: 'failed',
                                                    child: Text('غير ناجح'))
                                              ],
                                              onChanged: (v) =>
                                                  update(() => result = v!)),
                                        ] else
                                          TextField(
                                              inputFormatters: [
                                                LengthLimitingTextInputFormatter(
                                                    TextLimits.short)
                                              ],
                                              controller: completedAt,
                                              decoration: const InputDecoration(
                                                  labelText:
                                                      'تاريخ الإكمال UTC (ISO 8601)')),
                                      ],
                                      if (mode != 'initial')
                                        TextField(
                                            inputFormatters: [
                                              LengthLimitingTextInputFormatter(
                                                  TextLimits.long)
                                            ],
                                            controller: reason,
                                            maxLines: 2,
                                            decoration: const InputDecoration(
                                                labelText:
                                                    'سبب التصحيح/السحب (10 أحرف على الأقل)')),
                                    ]))),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(dialogContext),
                                  child: const Text('إلغاء')),
                              FilledButton(
                                  onPressed: _busy
                                      ? null
                                      : () async {
                                          final fields = <String, dynamic>{
                                            'recordId': recordId.text.trim(),
                                            'studentUid':
                                                studentUid.text.trim(),
                                            'disciplineId':
                                                disciplineId.text.trim(),
                                            'kind': kind,
                                            'mode': mode,
                                            'expectedRevision':
                                                row?['revision'] ?? 0,
                                          };
                                          if (kind == 'assessment' &&
                                              mode != 'revoke' &&
                                              [
                                                departmentId.text,
                                                cohortId.text,
                                                trackId.text
                                              ].any((value) =>
                                                  value.trim().isEmpty)) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(const SnackBar(
                                                    content: Text(
                                                        'أدخل القسم والشعبة والمقرر لحفظ درجة الطالب.')));
                                            return;
                                          }
                                          if (mode != 'revoke' &&
                                              [
                                                departmentId.text,
                                                cohortId.text,
                                                trackId.text
                                              ].any((value) =>
                                                  value.trim().isNotEmpty)) {
                                            fields['courseContext'] = {
                                              'departmentId':
                                                  departmentId.text.trim(),
                                              'cohortId': cohortId.text.trim(),
                                              'trackId': trackId.text.trim(),
                                            };
                                          }
                                          if (mode != 'revoke') {
                                            fields['sourceReference'] =
                                                reference.text.trim();
                                            if (kind == 'assessment') {
                                              fields['percent'] =
                                                  double.tryParse(
                                                      score.text.trim());
                                              fields['result'] = result;
                                            } else {
                                              fields['status'] = 'completed';
                                              fields['completedAt'] =
                                                  completedAt.text.trim();
                                            }
                                          }
                                          if (mode != 'initial') {
                                            fields['reason'] =
                                                reason.text.trim();
                                          }
                                          final ok = await _act(
                                              () => _api.saveDraft(fields));
                                          if (ok && dialogContext.mounted) {
                                            Navigator.pop(dialogContext);
                                          }
                                          if (ok) await _reload();
                                        },
                                  child: const Text('حفظ مسودة على الخادم')),
                            ],
                          ))));
    } finally {
      recordId.dispose();
      studentUid.dispose();
      disciplineId.dispose();
      reference.dispose();
      departmentId.dispose();
      cohortId.dispose();
      trackId.dispose();
      score.dispose();
      completedAt.dispose();
      reason.dispose();
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(
            title: const Text('سجل النتائج والاعتمادات المؤسسية'),
            actions: [
              IconButton(
                  onPressed: _busy ? null : _reload,
                  tooltip: 'تحديث السجل',
                  icon: const Icon(Icons.refresh)),
            ]),
        floatingActionButton: autoHideFab(_role.isNotEmpty
            ? FloatingActionButton.extended(
                onPressed: _busy ? null : () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('نتيجة جديدة'))
            : null),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Card(
              child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                      'مصدر داخلي خادمي: يعتمد المدير نتيجة أعدها موظف مختلف. '
                      'تصحيح النتيجة وسحبها لا يمحوان تاريخها. '
                      'لا يثبت هذا وحده صحة إجراءات الاختبار في المؤسسة أو اعتمادًا خارجيًا.'))),
          if (_role.isNotEmpty)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    const AcademyImportedCorrectionsScreen())),
                    icon: const Icon(Icons.rule_folder_outlined),
                    label: const Text(
                        'تصحيحات وسحب الأدلة المستوردة من مصدر رسمي موقّع'))),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          Text(
              _role == 'admin'
                  ? 'قائمة النتائج المرسلة بانتظار الاعتماد'
                  : 'النتائج التي حرّرتها',
              style: Theme.of(context).textTheme.titleMedium),
          Row(children: [
            Expanded(
                child: TextField(
                    inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                    controller: _find,
                    decoration: const InputDecoration(
                        labelText: 'فتح نتيجة بمعرّفها'))),
            IconButton(
                onPressed: _busy ? null : _findRecord,
                tooltip: 'بحث آمن',
                icon: const Icon(Icons.search))
          ]),
          if (!_busy && _records.isEmpty)
            const Padding(
                padding: EdgeInsets.all(16),
                child: Text('لا توجد نتائج في النطاق المتاح لحسابك.')),
          for (final row in _records)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '${row['recordId']} • ${_statusText(row['workflowStatus'])}',
                              style: Theme.of(context).textTheme.titleSmall),
                          Text(
                              'الطالب: ${row['studentUid']} • التخصص: ${row['disciplineId']} '
                              '• الإصدار: ${row['revision']}'),
                          if (row['courseContext'] is Map)
                            Text('ربط مؤسسي داخلي: القسم '
                                '${(row['courseContext'] as Map)['departmentId']} • الشعبة '
                                '${(row['courseContext'] as Map)['cohortId']} • المقرر '
                                '${(row['courseContext'] as Map)['trackId']}'),
                          if (row['courseContext'] == null)
                            const Text('غير مربوط بشعبة ومقرر محددين؛ '
                                'لا يُعامل كنتيجة مقرر موثَّقة الرابط.'),
                          if (row['current'] is Map)
                            Text('السجل المعتمد حاليًا: '
                                '${(row['current'] as Map)['active'] == false ? 'مسحوب' : ((row['current'] as Map)['percent'] ?? 'إكمال')}'),
                          Wrap(spacing: 8, children: [
                            TextButton(
                                onPressed: _busy ? null : () => _history(row),
                                child: const Text('سجل القرارات والإصدارات')),
                            if (row['examId'] is String)
                              FilledButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  AcademyExamDeskScreen(
                                                      examId: row['examId']
                                                          as String,
                                                      studentUid:
                                                          row['studentUid']
                                                              as String))),
                                  icon: const Icon(Icons.assignment_outlined),
                                  label: const Text(
                                      'فتح ورقة الاختبار والمراجعة')),
                            if (row['examId'] == null &&
                                row['workflowStatus'] == 'draft' &&
                                row['lastEditorUid'] != null)
                              OutlinedButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _decide(row, 'submit'),
                                  child: const Text('إرسال للمراجعة')),
                            if (row['examId'] == null &&
                                _role == 'admin' &&
                                row['workflowStatus'] == 'submitted') ...[
                              FilledButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _decide(row, 'approve'),
                                  child: const Text('اعتماد مستقل')),
                              OutlinedButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _decide(row, 'reject'),
                                  child: const Text('إعادة للمراجعة')),
                            ],
                            if (row['examId'] == null &&
                                row['workflowStatus'] != 'submitted' &&
                                (row['current'] == null ||
                                    (row['current'] is Map &&
                                        (row['current'] as Map)['active'] ==
                                            true)))
                              TextButton(
                                  onPressed: _busy ? null : () => _edit(row),
                                  child: Text(row['current'] == null
                                      ? 'تعديل مسودة'
                                      : 'تصحيح / سحب')),
                          ]),
                        ]))),
        ]),
      );
}
