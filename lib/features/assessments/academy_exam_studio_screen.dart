import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'package:flutter/material.dart';

import '../../core/academy/academy_exam_desk_cloud.dart';
import 'exam_answer_key.dart';
import 'exam_quality_card.dart';
import 'exam_definition_editor.dart';
import 'exam_question_bank_screen.dart';

typedef _Row = Map<String, dynamic>;

const _statuses = {
  'draft': 'مسودة',
  'submitted': 'بانتظار الاعتماد',
  'approved': 'معتمد',
  'rejected': 'معاد للتعديل',
  'cancelled': 'ملغى',
};
const _kinds = {
  'quiz': 'قصير',
  'midterm': 'نصفي',
  'final': 'نهائي',
  'practical': 'عملي'
};
const _questionKinds = {
  'multiple_choice': 'اختيار من متعدد',
  'true_false': 'صواب وخطأ',
  'short_answer': 'إجابة قصيرة',
  'essay': 'مقالي',
  'practical': 'عملي',
};

String _problem(Object error) {
  final text = error.toString();
  for (final entry in const {
    'revision_conflict':
        'تغيّر الإصدار على الخادم. افتح أحدث نسخة قبل تكرار التعديل.',
    'separation_of_duties': 'يتطلب القرار مراجعًا لم يحرّر هذه الورقة.',
    'exam_schedule_conflict':
        'يوجد تداخل مع اختبار معتمد. افحص الموعد والقاعة والمراقبين.',
    'exam_attendance_occurrence_mismatch':
        'لا توجد حصة معتمدة تطابق الشعبة والقاعة ووقت الاختبار.',
    'exam_course_or_term_mismatch':
        'تحقق من المقرر وتواريخ الفصل المرتبط بالشعبة.',
    'exam_proctor_unavailable': 'أحد المراقبين غير متاح في القسم.',
    'course_not_published': 'المقرر غير منشور ضمن هذه الشعبة.',
    'exam_has_attempts_cannot_cancel':
        'بدأت محاولة على هذا الاختبار وتعذّر إلغاؤه.',
    'answer_key': 'راجع مفتاح الإجابات والإصدار المعروض قبل تنفيذ العملية.',
    'permission': 'تحقق من صلاحية حسابك في هذا القسم.',
    'unavailable': 'تعذّر الاتصال. حدّث السجل للتحقق من آخر عملية.',
  }.entries) {
    if (text.contains(entry.key)) return entry.value;
  }
  return 'تعذرت العملية. $error';
}

String _date(BuildContext context, dynamic raw) {
  final date = DateTime.tryParse('$raw')?.toLocal();
  if (date == null) return raw?.toString() ?? '—';
  final local = MaterialLocalizations.of(context);
  return '${local.formatMediumDate(date)}، ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

/// Removing the nested navigator removes the paper, question bank and open
/// dialogs together when the authenticated principal changes.
class AcademyExamStudioScreen extends StatefulWidget {
  const AcademyExamStudioScreen(
      {super.key,
      required this.identity,
      this.cloud = const AcademyExamDeskCloud()});
  final ExamDeskIdentity identity;
  final AcademyExamDeskCloud cloud;

  @override
  State<AcademyExamStudioScreen> createState() =>
      _AcademyExamStudioScreenState();
}

class _AcademyExamStudioScreenState extends State<AcademyExamStudioScreen> {
  final _navigator = GlobalKey<NavigatorState>();
  late final Stream<ExamDeskIdentity?> _identity =
      widget.cloud.identityChanges();

  @override
  Widget build(BuildContext context) => StreamBuilder<ExamDeskIdentity?>(
      stream: _identity,
      builder: (context, snapshot) {
        final actor = snapshot.data;
        if (snapshot.connectionState == ConnectionState.waiting ||
            actor == null ||
            actor != widget.identity ||
            snapshot.hasError ||
            !{'teacher', 'admin'}.contains(actor.role)) {
          return Scaffold(
              appBar:
                  AcademyAppBar(title: const Text('استوديو إعداد الاختبارات')),
              body: Center(
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const CircularProgressIndicator()
                      : const Text('أعد فتح الاستوديو بحساب الموظف المؤسسي.')));
        }
        final api = _StudioApi(widget.cloud, actor);
        return Directionality(
            textDirection: TextDirection.rtl,
            child: NavigatorPopHandler<Object?>(
                onPopWithResult: (_) {
                  // Honor the editor's unsaved-changes and in-flight save guards on system back.
                  _navigator.currentState?.maybePop();
                },
                child: Navigator(
                    key: _navigator,
                    onGenerateRoute: (_) => MaterialPageRoute<void>(
                          builder: (_) => _Departments(
                              api: api,
                              exit: () => Navigator.of(context).pop(),
                              openDesk: (id) => Navigator.of(context).pop(id)),
                        ))));
      });
}

class _StudioApi {
  const _StudioApi(this.cloud, this.actor);
  final AcademyExamDeskCloud cloud;
  final ExamDeskIdentity actor;

  Future<_Row> read(String action, [_Row fields = const {}]) => cloud.staffCall(
      actor, 'academyExaminationStudio', {'action': action, ...fields});

  Future<_Row> preview(String departmentId, _Row exam) => read('preview', {
        'departmentId': departmentId,
        'exam': {
          'institutionId': actor.institutionId,
          'departmentId': departmentId,
          for (final key in [
            'examId',
            'title',
            'examKind',
            'cohortId',
            'courseId',
            'resourceId',
            'startAt',
            'endAt',
            'proctorUids',
            'passPoints',
            'outcomeIds',
            'questions',
            'expectedRevision'
          ])
            if (exam.containsKey(key)) key: exam[key],
        },
      });

  Future<Map<String, String>> answerKey(String departmentId, _Row exam) async {
    final result = await read('key', {
      'departmentId': departmentId,
      'examId': exam['examId'],
      'expectedRevision': exam['revision']
    });
    final raw = result['answerKeys'];
    if (result['examId'] != exam['examId'] ||
        result['revision'] != exam['revision'] ||
        raw is! Map ||
        raw.entries
            .any((entry) => entry.key is! String || entry.value is! String)) {
      throw const FormatException('تعذرت مطابقة المفتاح مع الإصدار المعروض.');
    }
    final answers = Map<String, String>.from(raw);
    if (!completeExamKey((exam['questions'] as List).cast<Map>(), answers)) {
      throw const FormatException('المفتاح المستلم لا يغطي أسئلة هذه الورقة.');
    }
    return answers;
  }

  Future<_Row> write(String name, _Row fields, String expectedStatus) async {
    final result = await cloud.staffCall(actor, name, fields);
    if (result['examId'] != fields['examId'] ||
        result['status'] != expectedStatus ||
        result['revision'] != (fields['expectedRevision'] as int) + 1) {
      throw const FormatException('تعذّر تأكيد إصدار العملية. أعد فتح السجل.');
    }
    return result;
  }
}

class _Departments extends StatelessWidget {
  const _Departments(
      {required this.api, required this.exit, required this.openDesk});
  final _StudioApi api;
  final VoidCallback exit;
  final ValueChanged<String> openDesk;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(
            leading: BackButton(onPressed: exit),
            title: const Text('استوديو إعداد الاختبارات')),
        body: _PagedList(
            load: (cursor) =>
                api.read('departments', {if (cursor != null) 'cursor': cursor}),
            idField: 'id',
            heading: const Text('الأقسام المتاحة لحسابك'),
            empty: 'لا توجد أقسام مخوّلة لهذا الحساب.',
            tile: (department) => ListTile(
                title: Text('${department['title']}'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => _Department(
                        api: api,
                        department: department,
                        openDesk: openDesk))))),
      );
}

class _Department extends StatefulWidget {
  const _Department(
      {required this.api, required this.department, required this.openDesk});
  final _StudioApi api;
  final _Row department;
  final ValueChanged<String> openDesk;

  @override
  State<_Department> createState() => _DepartmentState();
}

class _DepartmentState extends State<_Department> {
  String? _status, _error;
  int _refresh = 0;
  bool _busy = false;
  String get _id => widget.department['id'] as String;
  bool get _edit =>
      (widget.department['rights'] as List?)?.contains('edit') == true;

  Future<void> _open(String examId) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _Paper(
            api: widget.api,
            department: widget.department,
            examId: examId,
            openDesk: widget.openDesk)));
    if (mounted) setState(() => _refresh++);
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await _editPaper(context, widget.api, _id, null);
      if (mounted && id != null) await _open(id);
    } catch (e) {
      if (mounted) setState(() => _error = _problem(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(title: Text('${widget.department['title']}')),
        body: _PagedList(
            key: ValueKey((_refresh, _status)),
            load: (cursor) => widget.api.read('list', {
                  'departmentId': _id,
                  if (_status != null) 'status': _status,
                  if (cursor != null) 'cursor': cursor
                }),
            idField: 'examId',
            empty: 'لا توجد اختبارات في هذه القائمة.',
            heading: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HorizonFlow(spacing: 8, runSpacing: 6, children: [
                    if (_edit)
                      FilledButton.icon(
                          onPressed: _busy ? null : _create,
                          icon: const Icon(Icons.add),
                          label: const Text('إعداد اختبار')),
                    OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) => ExamQuestionBankScreen(
                                        cloud: widget.api.cloud,
                                        identity: widget.api.actor,
                                        departmentId: _id,
                                        canEdit: _edit))),
                        icon: const Icon(Icons.library_books_outlined),
                        label: const Text('بنك أسئلة القسم')),
                  ]),
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null) _ErrorText(_error!),
                  AcademyDropdownFormField<String>(
                      isExpanded: true,
                      initialValue: _status ?? 'all',
                      decoration:
                          const InputDecoration(labelText: 'حالة الاختبار'),
                      items: [
                        const DropdownMenuItem(
                            value: 'all', child: Text('جميع الحالات')),
                        for (final entry in _statuses.entries)
                          DropdownMenuItem(
                              value: entry.key, child: Text(entry.value))
                      ],
                      onChanged: _busy
                          ? null
                          : (s) => setState(() {
                                _status = s == 'all' ? null : s;
                              })),
                ]),
            tile: (row) => ListTile(
                enabled: !_busy,
                title: Text('${row['title']}'),
                subtitle: Text(
                    '${_statuses[row['status']]} • ${_date(context, row['startAt'])}'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => _open(row['examId'] as String))),
      );
}

Future<String?> _editPaper(BuildContext context, _StudioApi api,
    String departmentId, _Row? initial) async {
  final initialKeys = initial != null && examUsesAnswerKey(initial)
      ? await api.answerKey(departmentId, initial)
      : null;
  if (!context.mounted) return null;
  final resources = await api.read('resources', {'departmentId': departmentId});
  if (!context.mounted) return null;
  String? savedId;
  final saved = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (editorContext) => ExamDefinitionEditor(
          initial: initial,
          departmentId: departmentId,
          resources: resources,
          initialAnswerKeys: initialKeys,
          loadSlots: (cohortId, from, to) => api.read('slots', {
                'departmentId': departmentId,
                'cohortId': cohortId,
                'from': from,
                'to': to,
              }),
          pickBankQuestions: () async =>
              await Navigator.of(editorContext).push<List<_Row>>(
                  MaterialPageRoute<List<_Row>>(
                      builder: (_) => ExamQuestionBankScreen(
                          cloud: api.cloud,
                          identity: api.actor,
                          departmentId: departmentId,
                          canEdit: true,
                          picking: true))) ??
              [],
          preview: (paper) => api.preview(departmentId, paper),
          save: (paper) async {
            await api.write(
                'academyExaminationSave',
                {
                  ...paper,
                  'departmentId': departmentId,
                  'expectedRevision': initial?['revision'] ?? 0
                },
                'draft');
            savedId = paper['examId'] as String;
          })));
  return saved == true ? savedId : null;
}

class _PagedList extends StatefulWidget {
  const _PagedList(
      {super.key,
      required this.load,
      required this.idField,
      required this.heading,
      required this.empty,
      required this.tile});
  final Future<_Row> Function(String?) load;
  final String idField, empty;
  final Widget heading;
  final Widget Function(_Row) tile;

  @override
  State<_PagedList> createState() => _PagedListState();
}

class _PagedListState extends State<_PagedList> {
  final _items = <String, _Row>{};
  String? _next, _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      if (reset) {
        _items.clear();
        _next = null;
      }
    });
    try {
      final result = await widget.load(reset ? null : _next);
      if (!mounted) return;
      final raw = result['items'], next = result['nextCursor'];
      if (raw is! List ||
          (next != null &&
              (next is! String || next.isEmpty || next == _next))) {
        throw const FormatException('استجابة قائمة الاختبارات غير صالحة.');
      }
      final rows = <String, _Row>{};
      for (final item in raw) {
        if (item is! Map || item[widget.idField] is! String) {
          throw const FormatException('معرّف السجل مفقود.');
        }
        rows[item[widget.idField] as String] = _Row.from(item);
      }
      setState(() {
        _items.addAll(rows);
        _next = next as String?;
      });
    } catch (e) {
      if (mounted) setState(() => _error = _problem(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
      child: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                widget.heading,
                Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: IconButton(
                        tooltip: 'تحديث القائمة',
                        icon: const Icon(Icons.refresh),
                        onPressed: _busy ? null : () => _load(reset: true))),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null) _ErrorText(_error!),
                if (_items.isEmpty && !_busy && _error == null)
                  Text(_next == null
                      ? widget.empty
                      : 'توجد صفحة أخرى ضمن البحث.'),
                for (final row in _items.values) widget.tile(row),
                if (_next != null || _error != null)
                  TextButton(
                      onPressed: _busy ? null : () => _load(),
                      child: Text(
                          _error != null ? 'إعادة المحاولة' : 'عرض المزيد')),
              ]))));
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Semantics(
      liveRegion: true,
      child: Text(message,
          style: TextStyle(color: Theme.of(context).colorScheme.error)));
}

class _Paper extends StatefulWidget {
  const _Paper(
      {required this.api,
      required this.department,
      required this.examId,
      required this.openDesk});
  final _StudioApi api;
  final _Row department;
  final ValueChanged<String> openDesk;
  final String examId;

  @override
  State<_Paper> createState() => _PaperState();
}

class _PaperState extends State<_Paper> {
  _Row? _exam, _preview;
  String? _error;
  bool _canReview = false, _busy = true, _dialogOpen = false;
  int? _reviewedKeyRevision;
  String get _dept => widget.department['id'] as String;
  bool get _canEdit =>
      (widget.department['rights'] as List?)?.contains('edit') == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({String? message}) async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _exam = null;
      _preview = null;
      _error = message;
      _canReview = false;
      _reviewedKeyRevision = null;
    });
    try {
      final result = await widget.api
          .read('get', {'departmentId': _dept, 'examId': widget.examId});
      if (!mounted) return;
      final exam = result['exam'];
      if (exam is! Map ||
          exam['examId'] != widget.examId ||
          exam['departmentId'] != _dept ||
          exam['institutionId'] != widget.api.actor.institutionId ||
          exam['revision'] is! int ||
          exam['questions'] is! List) {
        throw const FormatException('لم تتطابق الورقة مع القسم والطلب.');
      }
      examUsesAnswerKey(
          exam); // Reject malformed metadata before offering an approval or an edit.
      setState(() {
        _exam = _Row.from(exam);
        _canReview = result['canReview'] == true &&
            widget.api.actor.role == 'admin' &&
            (widget.department['rights'] as List?)?.contains('approve') ==
                true &&
            exam['editorUid'] != widget.api.actor.uid;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error =
            [if (message != null) message, _problem(error)].join('\n'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _editPaper(context, widget.api, _dept, _exam);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) await _load(message: _problem(error));
    }
  }

  Future<void> _checkSchedule() async {
    final exam = _exam;
    if (_busy || exam == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _preview = null;
    });
    try {
      final data = await widget.api.preview(_dept, {
        for (final key in [
          'examId',
          'title',
          'examKind',
          'cohortId',
          'courseId',
          'resourceId',
          'startAt',
          'endAt',
          'proctorUids',
          'passPoints',
          'outcomeIds',
          'questions'
        ])
          key: exam[key],
      });
      if (data['conflicts'] is! List ||
          data['maxPoints'] is! num ||
          data['questionCount'] is! int) {
        throw const FormatException('تعذّرت قراءة نتيجة فحص الموعد.');
      }
      if (mounted) setState(() => _preview = data);
    } catch (error) {
      if (mounted) await _load(message: _problem(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _confirm(WidgetBuilder builder) async {
    setState(() => _dialogOpen = true);
    try {
      return await showDialog<bool>(
          context: context, useRootNavigator: false, builder: builder);
    } finally {
      if (mounted) setState(() => _dialogOpen = false);
    }
  }

  Future<void> _reviewKey(_Row exam) async {
    if (_busy ||
        !_canReview ||
        exam['status'] != 'submitted' ||
        !examUsesAnswerKey(exam)) {
      return;
    }
    setState(() {
      _busy = true;
      _reviewedKeyRevision = null;
      _error = null;
    });
    try {
      final answers = await widget.api.answerKey(_dept, exam);
      if (!mounted || !identical(_exam, exam)) return;
      final questions = (exam['questions'] as List)
          .cast<Map>()
          .where(isObjectiveExamQuestion)
          .toList();
      final inspected = await _confirm((ctx) => AlertDialog(
              title: const Text('مراجعة مفتاح الإجابات'),
              content: SizedBox(
                  width: 520,
                  height: MediaQuery.sizeOf(ctx).height * .45,
                  child: ListView.separated(
                      itemCount: questions.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (_, index) {
                        final question = questions[index];
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${question['stem']}'),
                              Text(
                                  'الإجابة المعتمدة في المفتاح • ${examKeyAnswerLabel(question, answers[question['id']]!)}'),
                            ]);
                      })),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إغلاق')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text('راجعت مفتاح الإصدار ${exam['revision']}')),
              ]));
      if (mounted && identical(_exam, exam) && inspected == true) {
        setState(() => _reviewedKeyRevision = exam['revision'] as int);
      }
    } catch (error) {
      if (mounted) await _load(message: _problem(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(String action, String label, String status) async {
    final exam = _exam;
    if (_busy || exam == null) return;
    if (action == 'approve' &&
        examUsesAnswerKey(exam) &&
        _reviewedKeyRevision != exam['revision']) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final needsReason = action == 'reject' || action == 'cancel';
      var reason = '';
      final proceed = await _confirm((ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
                  scrollable: true,
                  title: Text(label),
                  content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('${exam['title']} • الإصدار ${exam['revision']}'),
                        if (needsReason)
                          TextField(
                              maxLength: 1000,
                              minLines: 2,
                              maxLines: 4,
                              decoration: InputDecoration(
                                  labelText: action == 'reject'
                                      ? 'سبب الإعادة'
                                      : 'سبب الإلغاء'),
                              onChanged: (s) =>
                                  update(() => reason = s.trim())),
                      ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('رجوع')),
                    FilledButton(
                        onPressed: needsReason && reason.isEmpty
                            ? null
                            : () => Navigator.pop(ctx, true),
                        child: const Text('تأكيد القرار')),
                  ])));
      if (!mounted || proceed != true) return;
      await widget.api.write(
          'academyExaminationDecision',
          {
            'departmentId': _dept,
            'examId': widget.examId,
            'action': action,
            'expectedRevision': exam['revision'],
            if (needsReason) 'reason': reason
          },
          status);
      if (mounted) await _load(message: null);
    } catch (error) {
      // A stale revision or lost confirmation requires a fresh server read;
      // an independent approval must never be retried automatically.
      if (mounted) await _load(message: _problem(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> _content(_Row exam) {
    final status = exam['status'];
    final questions = (exam['questions'] as List).cast<Map>();
    final conflicts = _preview?['conflicts'] as List?;
    final coverage = _preview?['coverage'];
    final quality = _preview?['quality'];
    final actions = <Widget>[
      if (_canEdit && (status == 'draft' || status == 'rejected'))
        OutlinedButton(
            onPressed: _busy ? null : _edit, child: const Text('تعديل الورقة')),
      if (_canEdit &&
          status == 'draft' &&
          exam['editorUid'] == widget.api.actor.uid)
        FilledButton(
            onPressed: _busy
                ? null
                : () => _decide('submit', 'إرسال للمراجعة', 'submitted'),
            child: const Text('إرسال للمراجعة')),
      if (_canReview && status == 'submitted') ...[
        if (examUsesAnswerKey(exam))
          OutlinedButton.icon(
              onPressed: _busy ? null : () => _reviewKey(exam),
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('مراجعة مفتاح الإجابات')),
        FilledButton(
            onPressed: _busy ||
                    (examUsesAnswerKey(exam) &&
                        _reviewedKeyRevision != exam['revision'])
                ? null
                : () => _decide('approve', 'اعتماد الاختبار', 'approved'),
            child: const Text('اعتماد الاختبار')),
        OutlinedButton(
            onPressed: _busy
                ? null
                : () => _decide('reject', 'إعادة للمؤلف', 'rejected'),
            child: const Text('إعادة للمؤلف')),
      ],
      if (status == 'approved')
        FilledButton.tonal(
            onPressed: _busy ? null : () => widget.openDesk(widget.examId),
            child: const Text('فتح جلسات الاختبار')),
      if (_canReview && status == 'approved')
        OutlinedButton(
            onPressed: _busy
                ? null
                : () => _decide('cancel', 'إلغاء الاختبار', 'cancelled'),
            child: const Text('إلغاء الاختبار')),
    ];
    return [
      Text('${exam['title']}',
          style: Theme.of(context).textTheme.headlineSmall),
      SelectableText('معرّف الاختبار: ${exam['examId']}'),
      Text(
          '${_statuses[status]} • الإصدار ${exam['revision']} • ${_kinds[exam['examKind']] ?? 'اختبار'}'),
      if (exam['reason'] is String && (exam['reason'] as String).isNotEmpty)
        Text('سبب القرار: ${exam['reason']}'),
      const SizedBox(height: 12),
      Text(
          'الشعبة: ${exam['cohortId']} • المقرر: ${exam['courseId']} • القاعة: ${exam['resourceId']}'),
      Text('بداية الاختبار: ${_date(context, exam['startAt'])}'),
      Text('نهاية الاختبار: ${_date(context, exam['endAt'])}'),
      Text('المراقبون: ${(exam['proctorUids'] as List).join('، ')}'),
      Text('نواتج التعلم: ${(exam['outcomeIds'] as List).join('، ')}'),
      Text(examUsesAnswerKey(exam)
          ? 'التصحيح الموضوعي • مفتاح إجابات خاص بهذه الورقة'
          : 'طريقة التصحيح • يدوي'),
      Text('حد النجاح: ${exam['passPoints']} من ${exam['maxPoints']}'),
      if (status != 'cancelled')
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
                onPressed: _busy ? null : _checkSchedule,
                icon: const Icon(Icons.event_available),
                label: const Text('فحص الموعد وتغطية المخرجات'))),
      if (conflicts != null) ...[
        if (conflicts.isEmpty) const Text('لم يظهر تعارض في الموعد.'),
        for (final item in conflicts.whereType<Map>())
          Text('${item['examId'] ?? 'اختبار في قسم آخر'} • ${[
            if (item['sharedResource'] == true) 'القاعة',
            if (item['sharedCohort'] == true) 'الشعبة',
            if (item['sharedProctor'] == true) 'المراقب',
          ].join('، ')}'),
      ],
      if (coverage is Map)
        Card(
            child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('تغطية مخرجات التعلم',
                style: Theme.of(context).textTheme.titleMedium),
            const Text('تحليل إرشادي؛ قد ترتبط نقاط السؤال بأكثر من مخرج.'),
            for (final row in (coverage['outcomes'] is List
                    ? coverage['outcomes'] as List
                    : const [])
                .whereType<Map>())
              ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${row['outcomeId']}'),
                  subtitle: Text(
                      '${row['questionCount']} سؤال • ${row['points']} نقطة')),
            if (coverage['uncoveredOutcomeIds'] is List &&
                (coverage['uncoveredOutcomeIds'] as List).isNotEmpty)
              Text(
                  'مخرجات غير مغطاة: ${(coverage['uncoveredOutcomeIds'] as List).join('، ')}'),
            if (coverage['undeclaredOutcomeIds'] is List &&
                (coverage['undeclaredOutcomeIds'] as List).isNotEmpty)
              Text(
                  'مخرجات غير معلنة: ${(coverage['undeclaredOutcomeIds'] as List).join('، ')}'),
            Text('أسئلة بلا مخرج: ${coverage['unlinkedQuestions'] ?? 0}'),
          ]),
        )),
      if (quality is Map) ExamQualityCard(quality: quality),
      const Divider(),
      Text('ورقة الأسئلة (${questions.length})',
          style: Theme.of(context).textTheme.titleMedium),
      for (final (index, q) in questions.indexed)
        ExpansionTile(
          key: ValueKey('question-${q['id']}'),
          tilePadding: EdgeInsets.zero,
          title: Text('${index + 1}. ${q['stem']}'),
          subtitle: Text('${_questionKinds[q['kind']]} • ${q['points']} درجة'),
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final option in q['options'] as List? ?? const [])
                Text('• $option'),
              if (q['rubric'] != null) Text('معيار التصحيح: ${q['rubric']}'),
              if ((q['outcomeIds'] as List?)?.isNotEmpty == true)
                Text('نواتج السؤال: ${(q['outcomeIds'] as List).join('، ')}'),
            ])
          ],
        ),
      if (actions.isNotEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Wrap(spacing: 8, runSpacing: 6, children: actions)),
      if (status == 'submitted' && !_canReview)
        const Text('بانتظار مراجع مستقل مخوّل بالاعتماد.'),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(title: const Text('تفاصيل الاختبار'), actions: [
          IconButton(
              tooltip: 'تحديث الورقة',
              onPressed: _busy ? null : () => _load(),
              icon: const Icon(Icons.refresh)),
        ]),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child:
                        ListView(padding: const EdgeInsets.all(16), children: [
                      if (_busy && !_dialogOpen)
                        const LinearProgressIndicator(),
                      if (_error != null) _ErrorText(_error!),
                      if (_exam != null) ..._content(_exam!),
                    ])))),
      );
}
