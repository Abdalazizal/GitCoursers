import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/academy/academy_exam_desk_cloud.dart';
import 'exam_directory_dialog.dart';
import 'academy_exam_studio_screen.dart';
import 'exam_result_feedback.dart';
import 'exam_attempt_progress.dart';
import 'exam_question_editor.dart' show parseExamPoints;

import '../../core/errors/academy_error_text.dart';

import '../../app/widgets/horizon_flow.dart';

typedef _Row = Map<String, dynamic>;

enum _Window { before, open, closed }

class AcademyExamDeskScreen extends StatefulWidget {
  const AcademyExamDeskScreen(
      {super.key,
      this.examId,
      this.studentUid,
      this.cloud = const AcademyExamDeskCloud()});

  final String? examId;
  final String? studentUid;
  final AcademyExamDeskCloud cloud;

  @override
  State<AcademyExamDeskScreen> createState() => _AcademyExamDeskScreenState();
}

class _AcademyExamDeskScreenState extends State<AcademyExamDeskScreen> {
  late final TextEditingController _examInput;
  late final TextEditingController _studentInput;
  final _attendance = TextEditingController();
  final _reason = TextEditingController();
  final _batch = <String, _Row>{};
  final _elapsed = Stopwatch();
  final _secondsLeft = ValueNotifier<int>(0);
  Timer? _deadline;
  DateTime? _serverNow, _start, _end;
  _Window _window = _Window.closed;

  StreamSubscription<ExamDeskIdentity?>? _subscription;
  DialogRoute<_Row>? _directoryRoute;
  ExamDeskIdentity? _identity;
  bool _waitingForAuth = true, _busy = false, _edited = false;
  String? _examId, _studentUid, _error;
  _Row? _exam, _attempt;
  Map<String, String> _answers = {}, _scores = {};
  Map<String, int>? _suggestedMarks;
  int _generation = 0, _formVersion = 0;
  bool get _selectedRecord =>
      _exam != null &&
      _examId == _examInput.text.trim() &&
      (_student || (_studentUid ?? '') == _studentInput.text.trim());
  bool get _student => _identity?.role == 'student';
  bool get _admin => _identity?.role == 'admin';
  bool get _dirty => _edited || _batch.isNotEmpty || _reason.text.isNotEmpty;
  String? get _status => _attempt?['status'] as String?;
  int _answeredCount(Map<String, dynamic> answers) => _questions.where((q) {
        final value = answers[q['id']];
        return value is String && value.trim().isNotEmpty;
      }).length;

  int get _savedAnswerCount {
    final total = _questions.length;
    final localSnapshot = _answeredCount(_row(_attempt?['answers']) ?? {});
    final progress = _row(_attempt?['progress']);
    final answered = progress?['answered'];
    // Older server deployments may not return progress. A malformed or
    // inconsistent summary must never overstate the saved answers.
    if (progress?['total'] == total &&
        answered is int &&
        answered == localSnapshot &&
        progress?['remaining'] == total - answered) {
      return answered;
    }
    return localSnapshot;
  }

  bool get _canMark {
    if (_student || _attempt == null) return false;
    if (_status == 'submitted') return true;
    final original = _row(_attempt?['official']);
    return _status == 'recheck_required' &&
        original != null &&
        ![original['markerUid'], original['reviewerUid']]
            .contains(_identity?.uid);
  }

  List<_Row> get _questions => ((_exam?['questions'] as List?) ?? const [])
      .map((q) => _row(q)!)
      .toList();

  static _Row? _row(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : null;

  @override
  void initState() {
    super.initState();
    _examInput = TextEditingController(text: widget.examId);
    _studentInput = TextEditingController(text: widget.studentUid);
    try {
      _subscription = widget.cloud.identityChanges().listen(_onIdentity,
          onError: (Object e) => _onIdentity(null, error: e));
    } catch (e) {
      _waitingForAuth = false;
      _error = 'تعذر الاتصال بالحساب المؤسسي. ${describeError(e)}';
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _deadline?.cancel();
    _secondsLeft.dispose();
    _examInput.dispose();
    _studentInput.dispose();
    _attendance.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _onIdentity(ExamDeskIdentity? identity, {Object? error}) {
    if (!mounted ||
        (!_waitingForAuth && identity == _identity && error == null)) {
      return;
    }
    final initial = _waitingForAuth;
    ++_generation;
    final picker = _directoryRoute;
    if (picker != null && picker.isActive) {
      picker.navigator?.removeRoute(picker);
    }
    setState(() {
      _waitingForAuth = false;
      _identity = identity;
      _busy = false;
      _reset();
      if (!initial) {
        _examInput.clear();
        _studentInput.clear();
      }
      _error = error == null ? null : 'تعذر التحقق من الحساب. $error';
    });
    if (initial && identity != null && _examInput.text.isNotEmpty) {
      _open();
    }
  }

  void _reset() {
    _deadline?.cancel();
    _elapsed.stop();
    _examId = null;
    _studentUid = null;
    _exam = _attempt = null;
    _answers = {};
    _scores = {};
    _suggestedMarks = null;
    _batch.clear();
    _edited = false;
    _attendance.clear();
    _reason.clear();
    _error = null;
    _formVersion++;
  }

  DateTime get _clock => _serverNow!.add(_elapsed.elapsed);

  _Window _windowAt(DateTime now) {
    if (now.isBefore(_start!)) return _Window.before;
    return now.isBefore(_end!) ? _Window.open : _Window.closed;
  }

  void _trackWindow() {
    _deadline?.cancel();
    if (!mounted || _exam == null || !_student) return;
    final now = _clock;
    final phase = _windowAt(now);
    if (phase != _window) setState(() => _window = phase);
    if (phase == _Window.closed ||
        (_attempt != null && _status != 'in_progress')) {
      return;
    }
    if (phase == _Window.before) {
      final wait = _start!.difference(now);
      _deadline = Timer(
          wait > const Duration(hours: 12) ? const Duration(hours: 12) : wait,
          _trackWindow);
      return;
    }
    final remaining = _end!.difference(now);
    final seconds = (remaining.inMicroseconds + 999999) ~/ 1000000;
    _secondsLeft.value = seconds;
    // Update only the clock label every second, and the answer form at a window boundary.
    final tick =
        _status == 'in_progress' && remaining > const Duration(seconds: 1)
            ? const Duration(seconds: 1)
            : remaining;
    _deadline = Timer(tick, _trackWindow);
  }

  String _countdown(int seconds) {
    final parts = [seconds ~/ 3600, (seconds ~/ 60) % 60, seconds % 60];
    return parts.map((part) => part.toString().padLeft(2, '0')).join(':');
  }

  bool _current(int generation) => mounted && generation == _generation;

  Future<void> _run(Future<void> Function(int generation) body) async {
    if (_busy || _identity == null) return;
    final generation = _generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await body(generation);
    } catch (e) {
      if (_current(generation)) setState(() => _error = _message(e));
    } finally {
      if (_current(generation)) setState(() => _busy = false);
    }
  }

  String _message(Object error) {
    final raw = error.toString();
    for (final entry in const {
      'revision_conflict':
          'تغيّر السجل على الخادم. حدّث السجل وراجع النسخة الجديدة.',
      'separation_of_duties':
          'يتطلب هذا القرار موظفًا مستقلًا عن صاحب التصحيح.',
      'submission_locked':
          'هذه المحاولة مسلّمة بالفعل. حدّث السجل للتحقق من التسليم.',
      'attempt_already_submitted':
          'هذه المحاولة مسلّمة بالفعل. حدّث السجل للتحقق من التسليم.',
      'invalid_answer':
          'أحد الأجوبة أطول من الحد المسموح أو تجاوز مجموع الإجابات حجم الطلب.',
      'attendance':
          'تعذر إثبات حضور الطالب لهذه الجلسة. راجع كشف الحضور المعتمد.',
      'enrollment': 'تعذر إثبات تسجيل الطالب في شعبة هذا الاختبار.',
      'exam_window': 'موعد أداء الاختبار مغلق.',
      'permission-denied': 'يتطلب الإجراء حسابًا مؤسسيًا وصلاحية مناسبة.',
      'unavailable': 'تعذر الاتصال بالخادم. أعد فتح السجل للتحقق من آخر عملية.',
    }.entries) {
      if (raw.contains(entry.key)) return entry.value;
    }
    return 'تعذرت العملية. $raw';
  }

  void _notice(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: Text(title),
                content: Text(body),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(action)),
                ],
              )) ??
      false;

  Future<bool> _discard({bool includeBatch = false}) async {
    if (!_edited && _reason.text.isEmpty && (!includeBatch || _batch.isEmpty)) {
      return true;
    }
    return _confirm(
        'تغييرات غير محفوظة',
        'سيُستبدل الإدخال الحالي بالبيانات المحفوظة على الخادم.'
            '${includeBatch && _batch.isNotEmpty ? ' ستُفرغ أيضًا قائمة التصحيح المعدّة للإرسال.' : ''}',
        'تجاهل التغييرات');
  }

  Future<void> _view(int generation, String examId, String? studentUid) async {
    final identity = _identity!;
    if (_suggestedMarks != null) setState(() => _suggestedMarks = null);
    final data = await widget.cloud.invoke(identity, examId, 'view', {
      if (identity.role != 'student' && studentUid != null)
        'studentUid': studentUid,
    });
    if (!_current(generation)) return;
    final exam = _row(data['exam']);
    final attempt = _row(data['attempt']);
    final expectedUid = identity.role == 'student' ? identity.uid : studentUid;
    if (data['role'] != identity.role ||
        exam == null ||
        exam['examId'] != examId ||
        (attempt != null &&
            (attempt['studentUid'] != expectedUid ||
                attempt['revision'] is! int))) {
      throw const FormatException('لم تتطابق بيانات العرض مع الطلب.');
    }
    final start = DateTime.tryParse('${exam['startAt']}');
    final end = DateTime.tryParse('${exam['endAt']}');
    if (start == null || end == null || !end.isAfter(start)) {
      throw const FormatException('تعذر تحديد نافذة أداء الاختبار.');
    }
    final answers = _row(attempt?['answers']) ?? <String, dynamic>{};
    final queued = _batch[studentUid];
    final useQueued =
        queued != null && queued['expectedRevision'] == attempt?['revision'];
    final marks = _row(useQueued ? queued['marks'] : (attempt?['marks'])) ??
        <String, dynamic>{};
    final stale = queued != null && !useQueued;
    setState(() {
      if (stale) _batch.remove(studentUid);
      _examId = examId;
      _studentUid = studentUid;
      _exam = exam;
      _attempt = attempt;
      _start = start;
      _end = end;
      _serverNow =
          DateTime.tryParse('${data['serverNow']}') ?? DateTime.now().toUtc();
      _elapsed
        ..reset()
        ..start();
      _window = _windowAt(_clock);
      _answers = answers.map((k, v) => MapEntry(k, v.toString()));
      _scores = marks.map((k, v) => MapEntry(k, v.toString()));
      _edited = false;
      _reason.clear();
      _formVersion++;
    });
    _trackWindow();
    if (stale) {
      _notice(
          'تغيّر سجل الطالب على الخادم. راجع درجاته وأضف النسخة الحالية إلى الدفعة.');
    }
  }

  Future<void> _open() async {
    final account = _generation;
    final id = _examInput.text.trim();
    final uid = _studentInput.text.trim();
    if (id.isEmpty) {
      _notice('أدخل معرّف الاختبار الذي تسلّمته من المؤسسة.');
      return;
    }
    final newExam = id != _examId;
    if (!await _discard(includeBatch: newExam) || !_current(account)) {
      if (_current(account) && _examId != null) {
        setState(() {
          _examInput.text = _examId!;
          _studentInput.text = _studentUid ?? '';
        });
      }
      return;
    }
    await _run((generation) async {
      final target = _student || uid.isEmpty ? null : uid;
      if (newExam) {
        setState(() {
          _reset();
          _examInput.text = id;
        });
      } else if (target != _studentUid) {
        setState(() {
          _attempt = null;
          _exam = null;
          _studentUid = target;
          _edited = false;
          _reason.clear();
        });
      }
      await _view(generation, id, target);
    });
  }

  Future<_Row?> _pick(String action, String title,
      [_Row fields = const {}]) async {
    if (_directoryRoute != null) return null;
    final identity = _identity!;
    FocusManager.instance.primaryFocus?.unfocus();
    final route = DialogRoute<_Row>(
        context: context,
        builder: (_) => ExamDirectoryDialog(
            title: title,
            action: action,
            statusLabel: _label,
            errorLabel: _message,
            load: (cursor) => widget.cloud.directory(identity, action, {
                  ...fields,
                  if (cursor != null) 'cursor': cursor,
                })));
    _directoryRoute = route;
    try {
      return await Navigator.of(context).push(route);
    } finally {
      if (identical(route, _directoryRoute)) _directoryRoute = null;
    }
  }

  Future<void> _chooseExam() async {
    final account = _generation;
    final cohort = await _pick('cohorts', 'اختر شعبة من تسجيلاتك');
    if (cohort == null || !_current(account)) return;
    final exam = await _pick(
        'exams',
        'اختبارات ${cohort['title'] ?? cohort['id']}',
        {'cohortId': cohort['id']});
    if (exam == null || !_current(account)) return;
    setState(() => _examInput.text = exam['id'] as String);
    await _open();
  }

  Future<void> _chooseStudent() async {
    final account = _generation;
    final entry =
        await _pick('attempts', 'محاولات هذا الاختبار', {'examId': _examId});
    if (entry == null || !_current(account)) return;
    setState(() => _studentInput.text = entry['id'] as String);
    await _open();
  }

  Future<void> _refresh() async {
    final account = _generation;
    if (!await _discard() || !_current(account)) return;
    await _run((generation) => _view(generation, _examId!, _studentUid));
  }

  Future<void> _write(String action, _Row fields, String confirmation) async {
    await _run((generation) async {
      final id = _examId!;
      final uid = _studentUid;
      final response =
          await widget.cloud.invoke(_identity!, id, action, fields);
      if (!_current(generation)) return;
      if (response['ok'] != true) {
        throw StateError('لم يؤكد الخادم الحفظ. حدّث السجل.');
      }
      // The write has committed even if the following read goes offline.
      setState(() {
        if (action == 'mark') _batch.clear();
        _suggestedMarks = null;
        _edited = false;
        _reason.clear();
        _attempt = null;
        _exam = null;
        _deadline?.cancel();
      });
      _notice(confirmation);
      await _view(generation, id, uid);
    });
  }

  Future<void> _studentAction(String action) async {
    if (_windowAt(_clock) != _Window.open) {
      _trackWindow();
      return;
    }
    if (action == 'start') {
      final attendanceId = _attendance.text.trim();
      return _write(
          action,
          {if (attendanceId.isNotEmpty) 'attendanceId': attendanceId},
          'بدأت جلسة الاختبار');
    }
    final account = _generation;
    if (action == 'submit' && _answeredCount(_answers) == 0) {
      _notice('سجّل إجابة واحدة على الأقل قبل التسليم.');
      return;
    }
    if (action == 'submit' &&
        !await _confirm(
            'تسليم الإجابات',
            'ستُرسل الإجابات الحالية ويُغلق تحرير هذه المحاولة. أجبت عن ${_answeredCount(_answers)} من ${_questions.length} سؤالًا. المتبقي: ${_questions.length - _answeredCount(_answers)}.',
            'تسليم نهائي')) {
      return;
    }
    if (!_current(account)) return;
    if (_windowAt(_clock) != _Window.open) {
      _trackWindow();
      return;
    }
    await _write(
        action,
        {'expectedRevision': _attempt!['revision'], 'answers': _answers},
        action == 'submit'
            ? 'تسلّم الخادم إجاباتك'
            : 'حُفظت الإجابات على الخادم');
  }

  Future<void> _suggest() async {
    if (!_canMark || !_selectedRecord || _studentUid == null) return;
    final identity = _identity!;
    final examId = _examId!, uid = _studentUid!;
    final revision = _attempt!['revision'] as int;
    final form = _formVersion;
    await _run((generation) async {
      setState(() => _suggestedMarks = null);
      final preview = await widget.cloud.invoke(identity, examId, 'suggest',
          {'studentUid': uid, 'expectedRevision': revision});
      if (!_current(generation) ||
          _identity != identity ||
          !_canMark ||
          !_selectedRecord ||
          examId != _examId ||
          uid != _studentUid ||
          revision != _attempt?['revision'] ||
          form != _formVersion) {
        return;
      }
      const invalid =
          FormatException('تعذّر مطابقة اقتراح التصحيح مع المحاولة الحالية.');
      final marks = _row(preview['suggestedMarks']);
      final manual = preview['manualQuestionIds'];
      if (preview['examId'] != examId ||
          preview['studentUid'] != uid ||
          preview['revision'] is! int ||
          preview['revision'] != revision ||
          preview['available'] is! bool ||
          marks == null ||
          manual is! List ||
          manual.any((id) => id is! String)) {
        throw invalid;
      }
      final questions = {for (final q in _questions) q['id'] as String: q};
      final covered = manual.cast<String>().toSet();
      if (covered.length != manual.length ||
          !questions.keys.toSet().containsAll(covered) ||
          (preview['available'] == false && marks.isNotEmpty)) {
        throw invalid;
      }
      final scores = <String, int>{};
      for (final entry in marks.entries) {
        final question = questions[entry.key];
        final score = entry.value;
        if (question == null ||
            !covered.add(entry.key) ||
            !const {'true_false', 'multiple_choice'}
                .contains(question['kind']) ||
            score is! int ||
            (score != 0 && score != question['points'])) {
          throw invalid;
        }
        scores[entry.key] = score;
      }
      if (covered.length != questions.length ||
          preview['available'] != scores.isNotEmpty) {
        throw invalid;
      }
      setState(() => _suggestedMarks = scores);
    });
  }

  Future<void> _applySuggestions({required bool replace}) async {
    final preview = _suggestedMarks;
    if (preview == null || !_selectedRecord || !_canMark || _busy) return;
    final generation = _generation;
    final changed = Map<String, int>.fromEntries(preview.entries.where((entry) {
      final existing = (_scores[entry.key] ?? '').trim();
      return replace
          ? existing.isNotEmpty && parseExamPoints(existing) != entry.value
          : existing.isEmpty;
    }));
    if (changed.isEmpty) return;
    if (replace &&
        !await _confirm(
            'استبدال الدرجات الموضوعية',
            'سيُعدّل النموذج درجات ${changed.length} من الأسئلة الموضوعية التي تختلف عن الاقتراح.',
            'استبدال الدرجات')) {
      return;
    }
    if (!_current(generation) ||
        !identical(_suggestedMarks, preview) ||
        !_selectedRecord ||
        !_canMark) {
      return;
    }
    setState(() {
      for (final entry in changed.entries) {
        _scores[entry.key] = entry.value.toString();
      }
      _formVersion++;
      _edited = true;
    });
  }

  List<Widget> _suggestionControls() {
    final preview = _suggestedMarks;
    final empty =
        preview?.keys.any((id) => (_scores[id] ?? '').trim().isEmpty) ?? false;
    final different = preview?.entries.any((entry) {
          final existing = (_scores[entry.key] ?? '').trim();
          return existing.isNotEmpty &&
              parseExamPoints(existing) != entry.value;
        }) ??
        false;
    return [
      Align(
          alignment: AlignmentDirectional.centerStart,
          child: _action('معاينة التصحيح الموضوعي', _suggest)),
      if (preview != null && preview.isEmpty)
        const Text(
            'لا تتوفر درجات مقترحة لهذه المحاولة. أدخل درجات الأسئلة يدويًا.'),
      if (preview != null && preview.isNotEmpty) ...[
        Text(
            'اقتراحات الخادم لعدد ${preview.length} من الأسئلة. راجعها بجانب إجابات الطالب.'),
        HorizonFlow(spacing: 8, children: [
          if (empty)
            _action('تعبئة الدرجات الفارغة',
                () => _applySuggestions(replace: false)),
          if (different)
            _action('استبدال الدرجات المختلفة',
                () => _applySuggestions(replace: true)),
        ]),
      ],
    ];
  }

  void _queueMarks() {
    final marks = <String, int>{};
    for (final q in _questions) {
      final id = q['id'] as String;
      final score = parseExamPoints(_scores[id] ?? '');
      if (score == null || score < 0 || score > (q['points'] as num)) {
        _notice('أدخل درجة صحيحة بين 0 و${q['points']} للسؤال «${q['stem']}».');
        return;
      }
      marks[id] = score;
    }
    if (marks.isEmpty) return;
    if (_batch.length >= 20 && !_batch.containsKey(_studentUid)) {
      _notice('يمكن إرسال عشرين طالبًا في الدفعة الواحدة.');
      return;
    }
    final uid = _studentUid!;
    setState(() {
      _batch[uid] = {
        'studentUid': uid,
        'expectedRevision': _attempt!['revision'],
        'marks': marks
      };
      _edited = false;
    });
    _notice('أُضيف تصحيح الطالب إلى الدفعة');
  }

  Future<void> _commitBatch() async {
    if (_edited) {
      _notice('أضف درجات الطالب الحالية إلى الدفعة أولًا.');
      return;
    }
    final account = _generation;
    if (!await _confirm(
            'إرسال التصحيح للمراجعة',
            'سيُحفظ تصحيح ${_batch.length} من الطلاب على الخادم بانتظار قرار المراجع.',
            'حفظ وإرسال') ||
        !_current(account)) {
      return;
    }
    await _write('mark', {'rows': _batch.values.toList()},
        'حُفظت الدفعة وأُرسلت للمراجعة');
  }

  Future<void> _decide(String action) async {
    final reason = _reason.text.trim();
    final needsReason = action != 'approve';
    if (needsReason &&
        (reason.length < (action == 'appeal' ? 15 : 12) ||
            reason.length > 1000)) {
      _notice(action == 'appeal'
          ? 'اكتب سبب الاعتراض في 15 إلى 1000 حرف.'
          : 'اكتب سبب القرار في 12 إلى 1000 حرف.');
      return;
    }
    final account = _generation;
    if (action == 'approve' &&
        !await _confirm(
            'اعتماد الدرجة',
            'ستظهر الدرجة التي راجعتها في سجل النتائج الرسمية للطالب.',
            'اعتماد')) {
      return;
    }
    if (!_current(account)) return;
    await _write(
        action,
        {
          if (!_student) 'studentUid': _studentUid!,
          'expectedRevision': _attempt!['revision'],
          if (needsReason) 'reason': reason,
        },
        action == 'appeal'
            ? 'أُرسل الاعتراض للمراجعة'
            : 'حُفظ القرار على الخادم');
  }

  String _label(dynamic code) =>
      const {
        'in_progress': 'جارٍ أداء الاختبار',
        'submitted': 'مُسلّم',
        'marked': 'تصحيح بانتظار الاعتماد',
        'approved': 'معتمد',
        'recheck_required': 'مطلوب إعادة التصحيح',
        'under_review': 'إعادة التصحيح قيد المراجعة',
        'rejected': 'مرفوض',
        'rechecked': 'أُنجزت إعادة التصحيح',
      }[code] ??
      '${code ?? ''}';

  String _date(dynamic value) {
    final date = DateTime.tryParse(value.toString())?.toLocal();
    if (date == null) return value.toString();
    final local = MaterialLocalizations.of(context);
    return '${local.formatMediumDate(date)}، ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
  }

  Widget _question(_Row q, int i) {
    final id = q['id'] as String;
    final limit = q['points'];
    final editing =
        _student && _status == 'in_progress' && _window == _Window.open;
    final marking = _canMark;
    final suggestion = marking ? (_suggestedMarks?[id]) : null;
    final choices = switch (q['kind']) {
      'true_false' => <String>['true', 'false'],
      'multiple_choice' => (q['options'] as List).cast<String>(),
      _ => <String>[],
    };
    String optionLabel(String s) => q['kind'] != 'true_false'
        ? s
        : s == 'true'
            ? 'صحيح'
            : 'خطأ';
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('السؤال ${i + 1} · $limit درجة',
                      style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Text(q['stem'].toString()),
                  const SizedBox(height: 10),
                  if (editing && choices.isNotEmpty)
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      for (final s in choices)
                        ChoiceChip(
                            label: Text(optionLabel(s)),
                            selected: _answers[id] == s,
                            onSelected: _busy
                                ? null
                                : (selected) => setState(() {
                                      if (selected) {
                                        _answers[id] = s;
                                      } else {
                                        _answers.remove(id);
                                      }
                                      _edited = true;
                                    })),
                    ])
                  else if (editing)
                    TextFormField(
                        key: ValueKey('answer:$_formVersion:$id'),
                        enabled: !_busy,
                        initialValue: _answers[id] ?? '',
                        minLines: 2,
                        maxLines: 8,
                        maxLength: 8000,
                        decoration: const InputDecoration(labelText: 'إجابتك'),
                        onChanged: (s) => setState(() {
                              if (s.trim().isEmpty) {
                                _answers.remove(id);
                              } else {
                                _answers[id] = s;
                              }
                              _edited = true;
                            }))
                  else ...[
                    SelectableText(
                        'الإجابة: ${_answers.containsKey(id) ? optionLabel(_answers[id]!) : 'لم تُسجل إجابة'}'),
                    if (!_student && q['rubric'] is String)
                      Text('معيار التصحيح: ${q['rubric']}'),
                    if (suggestion != null)
                      Text(
                          'الاقتراح: ${(_answers[id] ?? '').trim().isEmpty ? 'دون إجابة' : suggestion == 0 ? 'إجابة غير صحيحة' : 'إجابة صحيحة'} · $suggestion من $limit')
                    else if (marking &&
                        _suggestedMarks != null &&
                        _suggestedMarks!.isNotEmpty)
                      const Text('يتطلب هذا السؤال تصحيحًا يدويًا.'),
                    if (marking)
                      TextFormField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          key: ValueKey('marks:$_formVersion:$id'),
                          enabled: !_busy,
                          initialValue: _scores[id] ?? '',
                          keyboardType: TextInputType.number,
                          decoration:
                              InputDecoration(labelText: 'الدرجة من $limit'),
                          onChanged: (s) => setState(() {
                                _scores[id] = s;
                                _edited = true;
                              }))
                    else if (_scores.containsKey(id))
                      Text('الدرجة المحفوظة: ${_scores[id]} / $limit'),
                  ],
                ])));
  }

  Widget _action(String label, VoidCallback run, {bool primary = false}) =>
      primary
          ? FilledButton(onPressed: _busy ? null : run, child: Text(label))
          : OutlinedButton(onPressed: _busy ? null : run, child: Text(label));

  Widget _reasonField(String label) => TextField(
      controller: _reason,
      enabled: !_busy,
      minLines: 2,
      maxLines: 4,
      maxLength: 1000,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(labelText: label));

  List<Widget> _workspace() {
    final official = _row(_attempt?['official']);
    final appeal = _row(_attempt?['appeal']);
    final questions = _questions;
    final originalStaff = official != null &&
        [official['markerUid'], official['reviewerUid']]
            .contains(_identity?.uid);
    final canReview =
        _admin && _attempt?['markerUid'] != _identity?.uid && !originalStaff;
    final editableMarks = _canMark;
    final note = _attempt?['markReviewNote'];
    final noteText = note is Map ? note['reason'] : note;
    final savedMarks = _row(_attempt?['marks']);
    final pendingPoints =
        savedMarks?.values.whereType<num>().fold<num>(0, (a, b) => a + b);
    return [
      const Divider(height: 28),
      Text(_exam!['title'].toString(),
          style: Theme.of(context).textTheme.titleLarge),
      SelectableText('معرّف الاختبار: $_examId'),
      Text(
          'يبدأ ${_date(_exam!['startAt'])} • ينتهي ${_date(_exam!['endAt'])}'),
      if (!_student && _studentUid != null)
        SelectableText('الطالب: $_studentUid'),
      if (_attempt != null)
        Text(
            'حالة المحاولة: ${_student && _status == 'in_progress' && _window == _Window.closed ? 'انتهت المدة دون تسليم' : _label(_status)}'),
      if (_student && _attempt != null && questions.isNotEmpty)
        ExamAttemptProgress(
            total: questions.length,
            answered: _answeredCount(_answers),
            saved: _savedAnswerCount,
            hasUnsavedChanges: _edited),
      if (_student && _status == 'in_progress' && _window == _Window.open)
        ValueListenableBuilder<int>(
            valueListenable: _secondsLeft,
            builder: (_, seconds, child) =>
                Text('الوقت المتبقي: ${_countdown(seconds)}')),
      if (_student &&
          (_attempt == null || _status == 'in_progress') &&
          _window == _Window.before)
        const Text('يفتح أداء الاختبار عند موعد البداية.'),
      if (_student && _window == _Window.closed && _attempt == null)
        const Text('انتهى موعد بدء هذا الاختبار.'),
      if (_student && _window == _Window.closed && _status == 'in_progress')
        Text(_edited
            ? 'انتهى موعد التسليم. تظهر تعديلاتك غير المحفوظة هنا حتى مغادرة الشاشة.'
            : 'انتهى موعد التسليم. تعرض الشاشة آخر الإجابات المحفوظة في المحاولة.'),
      if (!_student && noteText is String && noteText.isNotEmpty)
        Text('سبب إرجاع التصحيح: $noteText'),
      if (!_student && _status == 'marked' && pendingPoints != null)
        Text(
            '${official == null ? 'التصحيح الأولي' : 'التصحيح بعد الاعتراض'} بانتظار الاعتماد: '
            '$pendingPoints من ${_exam!['maxPoints']}'),
      if (official != null)
        ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.verified_outlined),
            title: Text('الدرجة الرسمية: ${official['percent']}٪'),
            subtitle: Text(
                '${official['passed'] == true ? 'ناجح' : 'غير ناجح'} • إصدار ${official['revision']}')),
      if (_student &&
          official?['revision'] is int &&
          _row(_attempt?['feedback']) != null)
        ExamResultFeedback(
            data: _row(_attempt?['feedback'])!,
            questions: _questions,
            officialRevision: official!['revision'] as int),
      if (_student && official != null && _window == _Window.open)
        const Text('يتاح تفصيل الدرجات بعد انتهاء موعد الاختبار وتحديث السجل.'),
      if (appeal != null) ...[
        Text(
            'الاعتراض: ${appeal['status'] == 'submitted' ? 'بانتظار القرار' : _label(appeal['status'])}'),
        Text('سبب الاعتراض: ${appeal['reason']}'),
        if (appeal['decisionReason'] != null)
          Text('سبب القرار: ${appeal['decisionReason']}'),
      ],
      if (_attempt == null && _student && _window == _Window.open) ...[
        TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            controller: _attendance,
            enabled: !_busy,
            decoration:
                const InputDecoration(labelText: 'معرّف كشف الحضور (اختياري)')),
        _action('بدء جلسة الاختبار', () => _studentAction('start'),
            primary: true),
      ],
      if (_attempt == null && !_student)
        Text(_studentUid == null
            ? 'أدخل معرّف الطالب وافتح سجله لعرض الإجابات والقرارات.'
            : 'لم يبدأ هذا الطالب جلسة لهذا الاختبار.'),
      if (_attempt != null) ...[
        if (editableMarks) ..._suggestionControls(),
        if (!_student && _status == 'in_progress')
          const Text('تتاح الإجابات للموظف بعد تسليم المحاولة.')
        else
          for (var i = 0; i < questions.length; i++) _question(questions[i], i),
        if (!_student && _status == 'marked')
          Text(canReview
              ? 'راجع درجات الأسئلة قبل اعتماد النتيجة.'
              : 'التصحيح بانتظار مراجع مستقل.'),
        if (!_student && _status == 'recheck_required' && !editableMarks)
          const Text('يتولى إعادة التصحيح موظف مستقل عن قرار الدرجة الأصلية.'),
        if (_student && _status == 'in_progress' && _window == _Window.open)
          HorizonFlow(spacing: 8, children: [
            _action('حفظ الإجابات', () => _studentAction('saveAnswers')),
            _action('تسليم الإجابات', () => _studentAction('submit'),
                primary: true),
          ]),
        if (editableMarks)
          _action(
              _batch.containsKey(_studentUid)
                  ? 'تحديث درجات الطالب في الدفعة'
                  : 'إضافة درجات الطالب للدفعة',
              _queueMarks),
        if (_student &&
            official != null &&
            _status == 'approved' &&
            appeal?['referenceRevision'] != official['revision']) ...[
          _reasonField('سبب الاعتراض على الدرجة'),
          _action('تقديم اعتراض', () => _decide('appeal')),
        ],
        if (canReview && _status == 'marked') ...[
          _reasonField('سبب إعادة التصحيح عند الرفض'),
          HorizonFlow(spacing: 8, children: [
            _action('اعتماد الدرجة', () => _decide('approve'), primary: true),
            _action('إرجاع التصحيح', () => _decide('reject')),
          ]),
        ],
        if (_admin && !originalStaff && appeal?['status'] == 'submitted') ...[
          _reasonField('سبب قرار الاعتراض'),
          HorizonFlow(spacing: 8, children: [
            _action('قبول إعادة التصحيح', () => _decide('acceptAppeal'),
                primary: true),
            _action('رفض الاعتراض', () => _decide('rejectAppeal')),
          ]),
        ],
      ],
      if (!_student && _batch.isNotEmpty) ...[
        const Divider(height: 24),
        Text('دفعة التصحيح (${_batch.length}/20)',
            style: Theme.of(context).textTheme.titleMedium),
        Wrap(spacing: 6, children: [
          for (final uid in _batch.keys)
            InputChip(
                label: Text(uid),
                onPressed: _busy
                    ? null
                    : () {
                        _studentInput.text = uid;
                        _examInput.text = _examId!;
                        _open();
                      },
                onDeleted:
                    _busy ? null : () => setState(() => _batch.remove(uid))),
        ]),
        _action('حفظ الدفعة وإرسالها للمراجعة', _commitBatch, primary: true),
      ],
    ];
  }

  Future<void> _studio() async {
    final identity = _identity;
    if (identity == null || _student || _busy) return;
    final account = _generation;
    final examId = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
            builder: (_) => AcademyExamStudioScreen(
                cloud: widget.cloud, identity: identity)));
    if (examId == null || !_current(account)) return;
    // The desk may hold unsaved marks for another paper. Keep its usual
    // discard confirmation when opening the published exam from the studio.
    setState(() {
      _examInput.text = examId;
      _studentInput.clear();
    });
    await _open();
  }

  Future<void> _leave() async {
    if (_busy || !await _discard(includeBatch: true) || !mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
        canPop: !_busy && !_dirty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !_busy) _leave();
        },
        child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              appBar: AcademyAppBar(
                  title: const Text('الاختبارات المؤسسية'),
                  actions: [
                    if (_selectedRecord)
                      IconButton(
                          tooltip: 'تحديث سجل الاختبار',
                          onPressed: _busy ? null : _refresh,
                          icon: const Icon(Icons.refresh)),
                  ]),
              body: SafeArea(
                  child: Center(
                      child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  if (_waitingForAuth || _busy) const LinearProgressIndicator(),
                  if (!_waitingForAuth && _identity == null)
                    const Text('ادخل بحساب المؤسسة الموثّق لفتح اختباراتك.'),
                  if (_identity != null) ...[
                    if (!_student)
                      Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.edit_calendar_outlined),
                            label: const Text('استوديو إعداد الاختبارات'),
                            onPressed: _busy ? null : _studio,
                          )),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _examInput,
                        enabled: !_busy,
                        onChanged: (_) =>
                            setState(() => _suggestedMarks = null),
                        decoration:
                            const InputDecoration(labelText: 'معرّف الاختبار')),
                    if (!_student)
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: _studentInput,
                          enabled: !_busy,
                          onChanged: (_) =>
                              setState(() => _suggestedMarks = null),
                          decoration:
                              const InputDecoration(labelText: 'معرّف الطالب')),
                    Wrap(spacing: 8, children: [
                      _action('فتح السجل', _open),
                      if (_student)
                        _action('اختيار من اختبارات شعبتي', _chooseExam),
                      if (!_student &&
                          _exam != null &&
                          _examId == _examInput.text.trim())
                        _action('اختيار طالب من المحاولات', _chooseStudent),
                    ]),
                  ],
                  if (_error != null)
                    Semantics(
                        liveRegion: true,
                        child: Text(_error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))),
                  if (_identity != null && _selectedRecord) ..._workspace(),
                  if (_identity != null && _exam != null && !_selectedRecord)
                    TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                  _examInput.text = _examId!;
                                  _studentInput.text = _studentUid ?? '';
                                }),
                        child: const Text('العودة إلى السجل المفتوح')),
                ]),
              ))),
            )));
  }
}
