import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';

import 'exam_answer_key.dart';
import 'exam_question_editor.dart';
import 'exam_schedule_picker.dart';
import '../../core/errors/academy_error_text.dart';
export 'exam_question_editor.dart' show editExamQuestion;

typedef _Row = Map<String, dynamic>;

const _examKinds = {
  'quiz': 'اختبار قصير',
  'midterm': 'اختبار نصفي',
  'final': 'اختبار نهائي',
  'practical': 'اختبار عملي',
};

class ExamDefinitionEditor extends StatefulWidget {
  const ExamDefinitionEditor(
      {super.key,
      required this.initial,
      required this.departmentId,
      required this.resources,
      required this.pickBankQuestions,
      required this.preview,
      required this.save,
      this.loadSlots,
      this.initialAnswerKeys});

  final Map<String, dynamic>? initial;
  final String departmentId;
  final Map<String, dynamic> resources;
  final Future<List<Map<String, dynamic>>> Function() pickBankQuestions;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>) preview;
  final Future<void> Function(Map<String, dynamic>) save;
  final ExamSlotLoader? loadSlots;
  final Map<String, String>? initialAnswerKeys;

  @override
  State<ExamDefinitionEditor> createState() => _ExamDefinitionEditorState();
}

class _ExamDefinitionEditorState extends State<ExamDefinitionEditor> {
  late final TextEditingController _title, _pass;
  final _newOutcome = TextEditingController();
  late final String _examId;
  late final int _revision;
  late final Set<String> _declaredOutcomes;
  late final List<_Row> _questions;
  late final Set<String> _proctors;
  late final Map<String, String> _answerKeys;
  late bool _keyed;
  bool _keySettingChanged = false;
  late DateTime _start, _end;
  late String _kind;
  String? _cohort, _room, _error;
  bool _dirty = false, _busy = false, _stale = false, _asking = false;
  _Row? _preview;
  String? _selectedSlot;

  @override
  void initState() {
    super.initState();
    final data = widget.initial;
    _examId = data?['examId'] as String? ?? newExamIdentifier('exam');
    _revision = data?['revision'] as int? ?? 0;
    _title = TextEditingController(text: data?['title'] as String?);
    _pass = TextEditingController(text: '${data?['passPoints'] ?? 1}');
    _kind = data?['examKind'] as String? ?? 'quiz';
    _questions = [
      for (final q in data?['questions'] as List? ?? const [])
        copyExamQuestion(q as Map)
    ];
    _keyed = data != null && examUsesAnswerKey(data);
    _answerKeys = Map.of(widget.initialAnswerKeys ?? const <String, String>{});
    if (_keyed && !completeExamKey(_questions, _answerKeys)) {
      _answerKeys.clear();
      _stale = true;
      _error = 'تعذر تحميل مفتاح هذا الإصدار من الاختبار. أعد فتح الورقة.';
    }
    _declaredOutcomes =
        Set<String>.from(data?['outcomeIds'] as List? ?? const []);
    _proctors = Set<String>.from(data?['proctorUids'] as List? ?? const []);
    _cohort = data?['cohortId'] as String?;
    _room = data?['resourceId'] as String?;
    final now = DateTime.now();
    _start = DateTime.tryParse('${data?['startAt']}')?.toLocal() ??
        DateTime(now.year, now.month, now.day + 1, 9);
    _end = DateTime.tryParse('${data?['endAt']}')?.toLocal() ??
        _start.add(const Duration(hours: 1));
  }

  @override
  void didUpdateWidget(covariant ExamDefinitionEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.departmentId != oldWidget.departmentId ||
        widget.initial?['examId'] != oldWidget.initial?['examId'] ||
        (widget.initial?['revision'] ?? 0) != _revision) {
      _stale = true;
      _error = 'تغيّر سجل الاختبار. أعد فتحه لتحرير الإصدار الحالي.';
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _pass.dispose();
    _newOutcome.dispose();
    super.dispose();
  }

  List<_Row> _rows(String key) => [
        for (final item in widget.resources[key] as List? ?? const [])
          Map<String, dynamic>.from(item as Map),
      ];

  String? get _course {
    for (final c in _rows('cohorts')) {
      if (c['id'] == _cohort) return c['courseId'] as String?;
    }
    if (_cohort != widget.initial?['cohortId']) return null;
    return widget.initial?['courseId'] as String?;
  }

  Set<String> get _linkedOutcomes => {
        for (final q in _questions)
          ...List<String>.from(q['outcomeIds'] as List? ?? const []),
      };

  int get _maxPoints =>
      _questions.fold<int>(0, (v, q) => v + (q['points'] as int));

  void _change([VoidCallback? update]) {
    if (_busy) return;
    setState(() {
      update?.call();
      _dirty = true;
      _preview = null;
      if (!_stale) _error = null;
    });
  }

  bool _addDeclaredOutcome() {
    final code = _newOutcome.text.trim();
    if (!examIdentifier.hasMatch(code)) {
      setState(() =>
          _error = 'رمز ناتج التعلم يتكون من حروف لاتينية أو أرقام أو شرطة.');
      return false;
    }
    _change(() {
      _declaredOutcomes.add(code);
      _newOutcome.clear();
    });
    return true;
  }

  String? _issue() {
    if (_title.text.trim().isEmpty || _title.text.trim().length > 240) {
      return 'أدخل عنوان الاختبار في حدود 240 حرفًا.';
    }
    if (_cohort == null || _course == null) {
      return 'اختر الشعبة المرتبطة بالمقرر.';
    }
    if (_room == null) return 'اختر قاعة الاختبار.';
    if (_proctors.isEmpty || _proctors.length > 20) {
      return 'اختر من مراقب واحد إلى عشرين مراقبًا.';
    }
    final duration = _end.difference(_start);
    if (duration <= Duration.zero || duration > const Duration(days: 1)) {
      return 'اجعل النهاية بعد البداية، ومدة الاختبار في حدود 24 ساعة.';
    }
    if (_questions.isEmpty || _questions.length > 200) {
      return 'أضف من سؤال واحد إلى 200 سؤال.';
    }
    final ids = <String>{};
    for (var i = 0; i < _questions.length; i++) {
      final q = _questions[i];
      if (!ids.add(q['id'] as String)) return 'يوجد سؤال مكرر في الورقة.';
      final problem = examQuestionIssue(q);
      if (problem != null) return 'السؤال ${i + 1} • $problem';
    }
    if (_linkedOutcomes.isEmpty) {
      return 'اربط سؤالًا واحدًا على الأقل بناتج تعلم.';
    }
    if (_maxPoints > 10000) return 'الحد الأعلى لمجموع درجات الاختبار 10000.';
    final pass = parseExamPoints(_pass.text);
    if (pass == null || pass < 0 || pass > _maxPoints) {
      return 'حدد درجة اجتياز من صفر إلى $_maxPoints.';
    }
    return null;
  }

  _Row _fields() => {
        'examId': _examId,
        'departmentId': widget.departmentId,
        'expectedRevision': _revision,
        'title': _title.text.trim(),
        'examKind': _kind,
        'cohortId': _cohort,
        'courseId': _course,
        'resourceId': _room,
        'proctorUids': _proctors.toList(),
        'startAt': _start.toUtc().toIso8601String(),
        'endAt': _end.toUtc().toIso8601String(),
        'passPoints': parseExamPoints(_pass.text)!,
        'outcomeIds': {..._declaredOutcomes, ..._linkedOutcomes}.toList(),
        'questions': _questions.map(copyExamQuestion).toList(),
      };

  Future<void> _request({required bool save}) async {
    if (_busy || _stale) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_newOutcome.text.trim().isNotEmpty && !_addDeclaredOutcome()) return;
    final problem = _issue();
    if (problem == null &&
        save &&
        _keyed &&
        !completeExamKey(_questions, _answerKeys)) {
      setState(() =>
          _error = 'حدد إجابة صحيحة لكل سؤال موضوعي أو اختر التصحيح اليدوي.');
      return;
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final fields = _fields();
      if (save) {
        await widget.save({
          ...fields,
          if (_keyed)
            'answerKeys': Map<String, String>.of(_answerKeys)
          else if (_keySettingChanged)
            'answerKeys': <String, String>{},
        });
        if (mounted) Navigator.pop(context, true);
      } else {
        final result = await widget.preview(fields);
        if (mounted) setState(() => _preview = result);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          final message = e.toString();
          if (message.contains('revision_conflict') ||
              message.contains('exam_locked')) {
            _stale = true;
            _error =
                'تغيّر إصدار الاختبار أو حالته على الخادم. احتفظ بتعديلاتك المهمة ثم أعد فتحه.';
          } else if (message.contains('occurrence') ||
              message.contains('schedule') ||
              message.contains('term') ||
              message.contains('proctor') ||
              message.contains('resource')) {
            _error =
                'تعذرت مطابقة الجدول. راجع الشعبة والقاعة والمراقبين وموعد الحصة المعتمدة. $message';
          } else {
            _error = 'تعذر ${save ? 'حفظ المسودة' : 'فحص الجدول'}. $message';
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([int? index]) async {
    if (_busy || _stale) return;
    if (index == null && _questions.length >= 200) {
      setState(() => _error = 'بلغت الورقة 200 سؤال.');
      return;
    }
    final q = await editExamQuestion(context,
        initial: index == null ? null : _questions[index],
        suggestedOutcomes: {..._declaredOutcomes, ..._linkedOutcomes}.toList());
    if (!mounted || q == null) return;
    if (_questions
        .asMap()
        .entries
        .any((e) => e.key != index && e.value['id'] == q['id'])) {
      setState(() => _error = 'معرّف السؤال مستخدم في الورقة.');
      return;
    }
    _change(() {
      if (index == null) {
        _questions.add(q);
      } else {
        final old = _questions[index];
        final id = old['id'] as String;
        if (old['kind'] != q['kind'] ||
            old['stem'] != q['stem'] ||
            !examKeyChoices(q).contains(_answerKeys[id])) {
          _answerKeys.remove(id);
        }
        _questions[index] = q;
      }
    });
  }

  Future<void> _fromBank() async {
    if (_busy || _stale) return;
    try {
      final picked = await widget.pickBankQuestions();
      if (!mounted || picked.isEmpty) return;
      final ids = {for (final q in _questions) q['id']};
      final added = [
        for (final q in picked)
          if (ids.add(q['id'])) copyExamQuestion(q)
      ];
      if (_questions.length + added.length > 200) {
        setState(() =>
            _error = 'تتجاوز المجموعة المختارة الحد الأقصى البالغ 200 سؤال.');
        return;
      }
      if (added.isEmpty) {
        setState(() => _error = 'الأسئلة المختارة موجودة بالفعل في الورقة.');
        return;
      }
      _change(() => _questions.addAll(added));
      if (added.length < picked.length) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'أضيف ${added.length} من الأسئلة. سبق إدراج بقية الاختيار.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر إدراج أسئلة البنك. ${describeError(e)}');
      }
    }
  }

  Future<void> _pickSlot() async {
    final cohort = _cohort;
    final loader = widget.loadSlots;
    if (_busy || _stale || cohort == null || loader == null) return;
    final roomTitles = {
      for (final row in _rows('resources'))
        (row['id'] as String): row['title']?.toString() ?? row['id'].toString()
    };
    final slot = await Navigator.of(context).push<_Row>(MaterialPageRoute<_Row>(
        builder: (_) => ExamSchedulePicker(
            cohortId: cohort,
            initialDay: _start,
            roomTitles: roomTitles,
            load: loader)));
    if (!mounted ||
        slot == null ||
        _stale ||
        _cohort != cohort ||
        slot['cohortId'] != cohort) {
      return;
    }
    _change(() {
      _start = DateTime.parse(slot['startAt'] as String).toLocal();
      _end = DateTime.parse(slot['endAt'] as String).toLocal();
      _room = slot['resourceId'] as String;
      _selectedSlot =
          "${slot['date']} • ${examSlotMinute(slot['startMinute'] as int)} – "
          "${examSlotMinute(slot['endMinute'] as int)} • ${slot['timeZone']}";
    });
  }

  Future<void> _date(bool start) async {
    final current = start ? _start : _end;
    final date = await showDatePicker(
        context: context,
        useRootNavigator: false,
        initialDate: current,
        firstDate: DateTime(current.year - 25),
        lastDate: DateTime(current.year + 25, 12, 31));
    if (!mounted || date == null) return;
    final time = await showTimePicker(
        context: context,
        useRootNavigator: false,
        initialTime: TimeOfDay.fromDateTime(current));
    if (!mounted || time == null) return;
    final value =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    final previousDuration = _end.difference(_start);
    _change(() {
      _selectedSlot = null;
      if (start) {
        _start = value;
        if (!_end.isAfter(_start)) {
          _end = _start.add(previousDuration > Duration.zero &&
                  previousDuration <= const Duration(days: 1)
              ? previousDuration
              : const Duration(hours: 1));
        }
      } else {
        _end = value;
      }
    });
  }

  Future<void> _remove(int index) async {
    final ok = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (ctx) => AlertDialog(
                title: const Text('إزالة السؤال من الورقة؟'),
                content: Text('${_questions[index]['stem']}',
                    maxLines: 4, overflow: TextOverflow.ellipsis),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إزالة')),
                ]));
    if (mounted && ok == true) {
      _change(() {
        _answerKeys.remove(_questions[index]['id']);
        _questions.removeAt(index);
      });
    }
  }

  void _move(int index, int delta) => _change(() {
        final item = _questions.removeAt(index);
        _questions.insert(index + delta, item);
      });

  Future<void> _leave() async {
    if (_busy || _asking) return;
    _asking = true;
    final exit = await confirmDiscardExamEdits(context);
    _asking = false;
    if (exit && mounted) Navigator.pop(context, false);
  }

  String _when(DateTime value) {
    final f = MaterialLocalizations.of(context);
    return '${f.formatMediumDate(value)}، ${f.formatTimeOfDay(TimeOfDay.fromDateTime(value))}';
  }

  Widget _selectResource(String label, String? value, List<_Row> rows,
      ValueChanged<String> onPick) {
    final existing = rows.any((r) => r['id'] == value);
    return AcademyDropdownFormField<String>(
      key: ValueKey('$label:$value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
          labelText: label,
          helperText:
              rows.isEmpty ? 'لا توجد خيارات معتمدة في هذا القسم.' : null),
      items: [
        if (value != null && !existing)
          DropdownMenuItem(
              value: value,
              enabled: false,
              child: Text('$value • لم يعد متاحًا',
                  overflow: TextOverflow.ellipsis)),
        for (final row in rows)
          DropdownMenuItem(
              value: row['id'] as String,
              child: Text('${row['title'] ?? row['id']}',
                  overflow: TextOverflow.ellipsis)),
      ],
      onChanged: (v) {
        if (v != null) onPick(v);
      },
    );
  }

  Widget _header(BuildContext context) {
    final staff = {
      for (final r in _rows('proctors'))
        r['uid'] as String: r['title']?.toString() ?? r['uid'].toString()
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
          controller: _title,
          key: const Key('exam-title'),
          maxLength: 240,
          decoration: const InputDecoration(labelText: 'عنوان الاختبار'),
          onChanged: (_) => _change()),
      AcademyDropdownFormField<String>(
          initialValue: _kind,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'نوع الاختبار'),
          items: [
            for (final k in _examKinds.entries)
              DropdownMenuItem(value: k.key, child: Text(k.value))
          ],
          onChanged: (v) {
            if (v != null) _change(() => _kind = v);
          }),
      _selectResource(
          'الشعبة',
          _cohort,
          _rows('cohorts'),
          (v) => _change(() {
                _cohort = v;
                _selectedSlot = null;
              })),
      if (_course != null) Text('المقرر المرتبط بالشعبة • $_course'),
      _selectResource(
          'القاعة',
          _room,
          _rows('resources'),
          (v) => _change(() {
                _room = v;
                _selectedSlot = null;
              })),
      const SizedBox(height: 12),
      Text('المراقبون', style: Theme.of(context).textTheme.titleMedium),
      if (staff.isEmpty)
        const HorizonInlineEmpty('لا يوجد مراقبون متاحون في هذا القسم.'),
      Wrap(spacing: 6, children: [
        for (final entry in staff.entries)
          FilterChip(
              label: Text(entry.value),
              selected: _proctors.contains(entry.key),
              onSelected: (on) {
                if (on && _proctors.length >= 20) {
                  setState(() => _error = 'الحد الأعلى 20 مراقبًا.');
                  return;
                }
                _change(() {
                  if (on) {
                    _proctors.add(entry.key);
                  } else {
                    _proctors.remove(entry.key);
                  }
                });
              }),
        for (final uid in _proctors.where((id) => !staff.containsKey(id)))
          InputChip(
              label: Text('$uid • لم يعد متاحًا'),
              onDeleted: () => _change(() => _proctors.remove(uid))),
      ]),
      const SizedBox(height: 12),
      if (_cohort != null && widget.loadSlots != null)
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
                onPressed: _pickSlot,
                icon: const Icon(Icons.event_available),
                label: const Text('اختيار حصة من الجدول'))),
      if (_selectedSlot != null)
        Text('موعد الحصة بتوقيت الفصل • $_selectedSlot'),
      Text('موعد الحصة بتوقيت الجهاز',
          style: Theme.of(context).textTheme.titleMedium),
      HorizonFlow(spacing: 8, children: [
        OutlinedButton(
            onPressed: () => _date(true),
            child: Text('البداية • ${_when(_start)}')),
        OutlinedButton(
            onPressed: () => _date(false),
            child: Text('النهاية • ${_when(_end)}')),
      ]),
      TextField(
          inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
          controller: _pass,
          key: const Key('exam-pass'),
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
              labelText: 'درجة الاجتياز',
              helperText: 'مجموع درجات الأسئلة • $_maxPoints'),
          onChanged: (_) => _change()),
      const SizedBox(height: 16),
      ExpansionTile(title: const Text('نواتج تعلم الورقة'), children: [
        Wrap(spacing: 6, children: [
          for (final code in {..._declaredOutcomes, ..._linkedOutcomes})
            InputChip(
                label: Text(code),
                onDeleted: _linkedOutcomes.contains(code)
                    ? null
                    : () => _change(() => _declaredOutcomes.remove(code))),
        ]),
        Row(children: [
          Expanded(
              child: TextField(
                  inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
                  controller: _newOutcome,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                      labelText: 'رمز ناتج تعلم للورقة', hintText: 'LO_1'),
                  onChanged: (_) => _change(),
                  onSubmitted: (_) => _addDeclaredOutcome())),
          IconButton(
              tooltip: 'إضافة الناتج للورقة',
              onPressed: _addDeclaredOutcome,
              icon: const Icon(Icons.add)),
        ]),
        if (_linkedOutcomes.isNotEmpty)
          const Text('تُدار ارتباطات النواتج المستخدمة من محرّر السؤال.'),
      ]),
      if (_keyed || _questions.any(isObjectiveExamQuestion))
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _keyed,
            key: const Key('exam-key-toggle'),
            title: const Text('تصحيح الأسئلة الموضوعية بمفتاح الإجابات'),
            subtitle: Text(_keyed
                ? 'اختر الإجابة الصحيحة في كل سؤال اختيار أو صواب وخطأ.'
                : 'تُصحّح هذه الورقة يدويًا.'),
            onChanged: _stale
                ? null
                : (enabled) => _change(() {
                      _keyed = enabled;
                      _keySettingChanged = true;
                    })),
      Text('أسئلة الورقة (${_questions.length})',
          style: Theme.of(context).textTheme.titleMedium),
      HorizonFlow(spacing: 8, children: [
        TextButton.icon(
            onPressed: () => _edit(),
            icon: const Icon(Icons.add),
            label: const Text('تأليف سؤال')),
        TextButton.icon(
            onPressed: _fromBank,
            icon: const Icon(Icons.library_books_outlined),
            label: const Text('اختيار من بنك الأسئلة')),
      ]),
      if (_preview != null) _conflicts(),
    ]);
  }

  Widget _conflicts() {
    final conflicts = _preview!['conflicts'] as List;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(conflicts.isEmpty
                  ? 'لم يتعارض الموعد مع اختبار معتمد عند الفحص.'
                  : 'تعارض الموعد مع ${conflicts.length} اختبار معتمد.'),
              for (final c in conflicts)
                Text('${c['examId'] ?? 'اختبار في قسم آخر'} • ${[
                  if (c['sharedResource'] == true) 'القاعة',
                  if (c['sharedCohort'] == true) 'الشعبة',
                  if (c['sharedProctor'] == true) 'المراقب',
                ].join('، ')}'),
              Text(
                  'عدد الأسئلة ${_preview!['questionCount']} • مجموع الدرجات ${_preview!['maxPoints']}'),
            ])));
  }

  Widget _question(int index) {
    final q = _questions[index];
    return Card(
        key: ValueKey<String>(q['id'] as String),
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${index + 1}. ${q['stem']}',
                      maxLines: 3, overflow: TextOverflow.ellipsis),
                  Text('${examQuestionKinds[q['kind']]} • ${q['points']} درجة'),
                  if (_keyed && isObjectiveExamQuestion(q))
                    AcademyDropdownFormField<String>(
                        key: ObjectKey(q),
                        initialValue: _answerKeys[q['id']],
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'الإجابة الصحيحة للمصحح'),
                        items: [
                          for (final choice in examKeyChoices(q))
                            DropdownMenuItem(
                                value: choice,
                                child: Text(examKeyAnswerLabel(q, choice),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis))
                        ],
                        onChanged: _stale
                            ? null
                            : (value) {
                                if (value != null) {
                                  _change(() =>
                                      _answerKeys[q['id'] as String] = value);
                                }
                              }),
                  Wrap(spacing: 4, children: [
                    IconButton(
                        tooltip: 'تحرير السؤال ${index + 1}',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _edit(index)),
                    IconButton(
                        tooltip: 'تقديم السؤال ${index + 1}',
                        icon: const Icon(Icons.arrow_upward),
                        onPressed: index > 0 ? () => _move(index, -1) : null),
                    IconButton(
                        tooltip: 'تأخير السؤال ${index + 1}',
                        icon: const Icon(Icons.arrow_downward),
                        onPressed: index < _questions.length - 1
                            ? () => _move(index, 1)
                            : null),
                    IconButton(
                        tooltip: 'إزالة السؤال ${index + 1}',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _remove(index)),
                  ]),
                ])));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
        canPop: !_busy && !_dirty,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && !_busy) _leave();
        },
        child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              appBar: AcademyAppBar(
                  title: Text(widget.initial == null
                      ? 'إعداد اختبار جديد'
                      : 'تحرير مسودة الاختبار')),
              body: SafeArea(
                  child: Center(
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: AbsorbPointer(
                              absorbing: _busy,
                              child: ListView.builder(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: _questions.length + 1,
                                  itemBuilder: (context, i) => i == 0
                                      ? _header(context)
                                      : _question(i - 1)))))),
              bottomNavigationBar: SafeArea(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (_busy) const LinearProgressIndicator(),
                        if (_error != null)
                          Semantics(
                              liveRegion: true,
                              child: Text(_error!,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error))),
                        HorizonFlow(spacing: 8, children: [
                          OutlinedButton(
                              onPressed: _busy || _stale
                                  ? null
                                  : () => _request(save: false),
                              child: const Text('فحص الجدول')),
                          FilledButton(
                              onPressed: _busy || _stale
                                  ? null
                                  : () => _request(save: true),
                              child: const Text('حفظ المسودة')),
                        ]),
                      ]))),
            )));
  }
}
