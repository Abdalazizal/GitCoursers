import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/academy_date_field.dart';

import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/academy_practice_quiz_cloud.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Formative practice only. Score is returned by the server, never sent to
/// official grading, attendance, accreditation or certificates.
class AcademyPracticeQuizzesScreen extends StatefulWidget {
  const AcademyPracticeQuizzesScreen(
      {super.key,
      required this.lessonId,
      required this.lessonTitle,
      required this.programId});
  final String lessonId, lessonTitle, programId;
  @override
  State<AcademyPracticeQuizzesScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<AcademyPracticeQuizzesScreen> {
  String? _institution, _uid, _role, _cohortId, _error;
  bool _busy = false;
  final _items = <Map<String, dynamic>>[];
  bool get _staff => _role == 'teacher' || _role == 'admin';
  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _identity() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        !user.emailVerified ||
        (_uid != null && _uid != user.uid)) {
      throw StateError('يجب تسجيل الدخول ببريد مؤسسي مؤكد');
    }
    final claims = (await user.getIdTokenResult()).claims;
    final inst = claims?['institutionId'], role = claims?['role'];
    if (inst is! String ||
        inst.isEmpty ||
        !const {'student', 'teacher', 'admin'}.contains(role) ||
        (_institution != null && _institution != inst) ||
        (_role != null && _role != role)) {
      throw StateError('تغيرت صلاحيات الحساب؛ أعد فتح الصفحة');
    }
    _institution = inst;
    _uid = user.uid;
    _role = role as String;
  }

  Future<Map<String, dynamic>> _call(
      String action, Map<String, dynamic> fields) async {
    await _identity();
    await ensureAcademyAppCheck();
    final response = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyPracticeQuiz')
        .call(<String, dynamic>{
      'institutionId': _institution!,
      'action': action,
      ...fields
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<void> _initialize() async {
    try {
      await _identity();
      if (!mounted) return;
      setState(() {});
      if (_staff) await _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  void _notice(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> _refresh() async {
    if (_busy || _institution == null || (!_staff && _cohortId == null)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _call('directory',
          {'lessonId': widget.lessonId, if (!_staff) 'cohortId': _cohortId});
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(AcademyPracticeQuizCloud.parse(result['items'],
              lessonId: widget.lessonId, staff: _staff));
      });
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'تعذر تحميل الاختبارات القصيرة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectCohort() async {
    if (_busy || _role != 'student') return;
    setState(() => _busy = true);
    final items = <Map<String, dynamic>>[];
    try {
      await _identity();
      await ensureAcademyAppCheck();
      String? cursor;
      var pages = 0;
      do {
        final response =
            await FirebaseFunctions.instanceFor(region: 'us-central1')
                .sessionCallable('academyProgramAdmissions')
                .call(<String, dynamic>{
          'institutionId': _institution,
          'action': 'registrationCohorts',
          'programId': widget.programId,
          if (cursor != null) 'cursor': cursor
        });
        final data = Map<String, dynamic>.from(response.data as Map);
        for (final raw in data['items'] as List? ?? []) {
          if (raw is Map && raw['id'] is String && raw['title'] is String) {
            items.add(Map<String, dynamic>.from(raw));
          }
        }
        cursor = data['nextCursor'] as String?;
        if (items.length >= 100 || ++pages >= 10) break;
      } while (cursor != null);
      if (!mounted) return;
      final selected = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
              title: const Text('اختر شعبة بتسجيل معتمد'),
              children: items.isEmpty
                  ? [
                      const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text(
                              'ليس لديك تسجيل مستقل ومعتمد في شعبة تابعة لهذا البرنامج.'))
                    ]
                  : items
                      .map((row) => SimpleDialogOption(
                          onPressed: () =>
                              Navigator.pop(ctx, row['id'] as String),
                          child: ListTile(
                              leading: const Icon(Icons.verified_user_outlined),
                              title: Text(row['title'].toString()))))
                      .toList()));
      if (!mounted || selected == null) return;
      setState(() {
        _cohortId = selected;
        _items.clear();
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر التحقق من الشعبة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (_cohortId != null) await _refresh();
  }

  Future<String?> _reason(String title) async {
    final controller = TextEditingController();
    try {
      return await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: Text(title),
                  content: TextField(
                      controller: controller,
                      maxLength: 400,
                      maxLines: 3,
                      decoration:
                          const InputDecoration(border: OutlineInputBorder())),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(ctx, controller.text.trim()),
                        child: const Text('تأكيد'))
                  ])));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _run(
      String action, Map<String, dynamic> fields, String message) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _call(action, fields);
      _notice(message);
    } catch (e) {
      _notice('لم تكتمل العملية: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refresh();
  }

  Future<void> _edit([Map<String, dynamic>? existing]) async {
    if (!_staff || _busy) return;
    final draft = await showSettledDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => _QuizEditorDialog(existing: existing));
    if (draft == null || !mounted) return;
    await _run(
        'save',
        {
          'lessonId': widget.lessonId,
          'quizId': existing?['quizId'] ?? AcademyPracticeQuizCloud.newId(),
          'expectedRevision': existing?['revision'] ?? 0,
          ...draft
        },
        'حُفظت المسودة؛ لا تظهر للطلاب حتى يعتمدها مراجع مستقل');
  }

  Future<void> _decision(Map<String, dynamic> row, String action) async {
    var reason = '';
    if (action == 'reject' || action == 'revoke') {
      final value =
          await _reason(action == 'reject' ? 'سبب رفض النشر' : 'سبب سحب النشر');
      if (value == null) return;
      reason = value;
      if (reason.length < 10) {
        _notice('السبب يجب أن يتكون من 10 أحرف على الأقل');
        return;
      }
    }
    await _run(
        action,
        {
          'quizId': row['quizId'],
          'expectedRevision': row['revision'],
          'reason': reason
        },
        action == 'submit'
            ? 'تم إرسال الاختبار للمراجعة المستقلة'
            : action == 'approve'
                ? 'نُشر الاختبار القصير'
                : action == 'reject'
                    ? 'أُعيد الاختبار للتحرير'
                    : 'سُحب الاختبار');
  }

  Future<void> _attempt(Map<String, dynamic> row) async {
    if (_busy || _role != 'student' || _cohortId == null) return;
    final questions = (row['questions'] as List).whereType<Map>().toList();
    final picked = List<int?>.filled(questions.length, null);
    final prior = row['attempt'] is Map
        ? Map<String, dynamic>.from(row['attempt'] as Map)
        : null;
    final outcome = await showSettledDialog<List<int>>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                  title: Text(row['title'].toString()),
                  content: SizedBox(
                      width: 540,
                      child: SingleChildScrollView(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            const Text(
                                'اختبار تدريبي غير رسمي. راجع إجاباتك قبل التسليم؛ ستُحسب محاولة.'),
                            for (var index = 0;
                                index < questions.length;
                                index++)
                              Card(
                                  margin: const EdgeInsets.only(top: 12),
                                  child: Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                '${index + 1}. ${questions[index]['prompt']}',
                                                style: Theme.of(ctx)
                                                    .textTheme
                                                    .titleMedium),
                                            RadioGroup<int>(
                                                groupValue: picked[index],
                                                onChanged: (value) => update(
                                                    () =>
                                                        picked[index] = value),
                                                child: Column(children: [
                                                  for (var option = 0;
                                                      option <
                                                          (questions[index][
                                                                      'options']
                                                                  as List)
                                                              .length;
                                                      option++)
                                                    RadioListTile<int>(
                                                        dense: true,
                                                        value: option,
                                                        title: Text((questions[
                                                                        index]
                                                                    ['options']
                                                                as List)[option]
                                                            .toString())),
                                                ])),
                                          ]))),
                          ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: picked.any((e) => e == null)
                            ? null
                            : () => Navigator.pop(ctx, picked.cast<int>()),
                        child: const Text('تسليم الإجابات'))
                  ],
                )));
    if (outcome == null || !mounted) return;
    // The server independently verifies each choice, correct key, deadline and
    // active academic membership; the client receives only its own score.
    await _run(
        'attempt',
        {
          'quizId': row['quizId'],
          'cohortId': _cohortId,
          'expectedQuizRevision': row['revision'],
          'expectedRevision': prior?['revision'] ?? 0,
          'choices': outcome
        },
        'أُرسلت المحاولة وصُححت على الخادم. النتيجة تدريبية فقط.');
  }

  Future<void> _roster(Map<String, dynamic> row) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await _call('roster', {'quizId': row['quizId']});
      if (!mounted) return;
      final results = (data['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('ملخص المحاولات التدريبية'),
                  content: SizedBox(
                      width: 480,
                      height: 380,
                      child: ListView.builder(
                          itemCount: results.length,
                          itemBuilder: (_, index) {
                            final item = results[index];
                            return ListTile(
                                title: Text('الطالب: ${item['studentUid']}'),
                                subtitle: Text(
                                    'المحاولات: ${item['count']} • أعلى نتيجة تدريبية: ${item['bestPercentage']}%'));
                          })),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      _notice('تعذر عرض المحاولات: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _quizCard(Map<String, dynamic> row) {
    final attempt = row['attempt'] is Map
        ? Map<String, dynamic>.from(row['attempt'] as Map)
        : null;
    final count = (attempt?['count'] is int) ? attempt!['count'] as int : 0;
    final max = row['maxAttempts'] is int ? row['maxAttempts'] as int : 2;
    final status = row['status'].toString();
    return Card(
        margin: const EdgeInsets.symmetric(vertical: 8),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                Text(row['title'].toString(),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                Chip(
                    label: Text(
                        AcademyPracticeQuizCloud.statuses[status] ?? status)),
              ]),
              const SizedBox(height: 6),
              Text(row['description']?.toString() ?? ''),
              const SizedBox(height: 6),
              Text('الأسئلة: ${(row['questions'] as List).length}  •  '
                  'المحاولات: $max  •  الموعد UTC: ${row['dueOn'].toString().isEmpty ? 'مفتوح' : row['dueOn']}'),
              if (attempt != null) ...[
                const Divider(),
                Text(
                    'محاولاتك: $count/$max • أفضل نتيجة تدريبية: ${attempt['bestPercentage']}%',
                    style: Theme.of(context).textTheme.titleSmall),
              ],
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (_role == 'student' && status == 'published' && count < max)
                  FilledButton.icon(
                      onPressed: _busy ? null : () => _attempt(row),
                      icon: const Icon(Icons.quiz_outlined),
                      label: Text(
                          count == 0 ? 'ابدأ الاختبار' : 'إعادة المحاولة')),
                if (_staff &&
                    row['ownerUid'] == _uid &&
                    const {'draft', 'rejected'}.contains(status))
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _edit(row),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('تحرير')),
                if (_staff && row['ownerUid'] == _uid && status == 'draft')
                  FilledButton(
                      onPressed: _busy ? null : () => _decision(row, 'submit'),
                      child: const Text('إرسال للاعتماد')),
                if (_role == 'admin' &&
                    row['ownerUid'] != _uid &&
                    status == 'submitted') ...[
                  FilledButton(
                      onPressed: _busy ? null : () => _decision(row, 'approve'),
                      child: const Text('اعتماد النشر')),
                  OutlinedButton(
                      onPressed: _busy ? null : () => _decision(row, 'reject'),
                      child: const Text('رفض')),
                ],
                if (_role == 'admin' && status == 'published')
                  OutlinedButton(
                      onPressed: _busy ? null : () => _decision(row, 'revoke'),
                      child: const Text('سحب النشر')),
                if (_staff && row['ownerUid'] == _uid)
                  TextButton.icon(
                      onPressed: _busy ? null : () => _roster(row),
                      icon: const Icon(Icons.analytics_outlined),
                      label: const Text('ملخص المحاولات')),
              ]),
            ])));
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('الاختبارات القصيرة التدريبية'),
              actions: [
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: _busy || _institution == null ? null : _refresh,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          floatingActionButton: autoHideFab(_staff
              ? FloatingActionButton.extended(
                  onPressed: _busy ? null : () => _edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('اختبار جديد'))
              : null),
          body: Column(children: [
            Padding(
                padding: const EdgeInsets.all(16),
                child: HorizonPanel(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.lessonTitle,
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 6),
                          const Text(
                              'أسئلة اختيار من متعدد مع تصحيح خادمي ومحاولات محدودة. '
                              'لا تُضاف النتائج هنا إلى كشف الدرجات أو الشهادات الرسمية.'),
                          if (_role == 'student')
                            Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: OutlinedButton.icon(
                                    onPressed: _busy ? null : _selectCohort,
                                    icon: const Icon(
                                        Icons.verified_user_outlined),
                                    label: Text(_cohortId == null
                                        ? 'اختر الشعبة المسجّل فيها'
                                        : 'الشعبة المعتمدة: $_cohortId'))),
                        ]))),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            Expanded(
                child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _items.length + 1,
              itemBuilder: (ctx, index) => index < _items.length
                  ? _quizCard(_items[index])
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                          child: _role == 'student' && _cohortId == null
                              ? const Text(
                                  'اختر تسجيل شعبة معتمدًا لعرض الاختبارات')
                              : _items.isEmpty
                                  ? const HorizonInlineEmpty(
                                      'لا توجد اختبارات قصيرة متاحة الآن')
                                  : TextButton.icon(
                                      onPressed: _busy ? null : _refresh,
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('تحديث')))),
            )),
          ])));
}

/// Small controlled editor: up to eight short multiple-choice questions.
class _QuizEditorDialog extends StatefulWidget {
  const _QuizEditorDialog({this.existing});
  final Map<String, dynamic>? existing;
  @override
  State<_QuizEditorDialog> createState() => _QuizEditorDialogState();
}

class _QuestionControllers {
  _QuestionControllers([Map? original])
      : prompt =
            TextEditingController(text: original?['prompt']?.toString() ?? ''),
        options = List.generate(
            original?['options'] is List
                ? (original!['options'] as List).length
                : 3,
            (i) => TextEditingController(
                text: original?['options'] is List &&
                        i < (original!['options'] as List).length
                    ? (original['options'] as List)[i].toString()
                    : '')),
        correct = original?['correctIndex'] is int
            ? original!['correctIndex'] as int
            : 0;
  final TextEditingController prompt;
  final List<TextEditingController> options;
  int correct;
  void dispose() {
    prompt.dispose();
    for (final item in options) {
      item.dispose();
    }
  }

  Map<String, dynamic> toData() => {
        'prompt': prompt.text.trim(),
        'options': options.map((e) => e.text.trim()).toList(),
        'correctIndex': correct
      };
}

class _QuizEditorDialogState extends State<_QuizEditorDialog> {
  late final TextEditingController title, description, dueOn;
  late final List<_QuestionControllers> questions;
  int maxAttempts = 2;
  String? error;
  @override
  void initState() {
    super.initState();
    final data = widget.existing;
    title = TextEditingController(text: data?['title']?.toString() ?? '');
    description =
        TextEditingController(text: data?['description']?.toString() ?? '');
    dueOn = TextEditingController(text: data?['dueOn']?.toString() ?? '');
    if (data?['maxAttempts'] is int) maxAttempts = data!['maxAttempts'] as int;
    questions = (data?['questions'] is List
        ? (data!['questions'] as List)
            .whereType<Map>()
            .map((q) => _QuestionControllers(q))
            .toList()
        : <_QuestionControllers>[]);
    while (questions.length < 2) {
      questions.add(_QuestionControllers());
    }
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    dueOn.dispose();
    for (final q in questions) {
      q.dispose();
    }
    super.dispose();
  }

  void _save() {
    final rows = questions.map((q) => q.toData()).toList();
    if (title.text.trim().length < 3 ||
        title.text.length > 140 ||
        description.text.length > 1200 ||
        !AcademyPracticeQuizCloud.validDate(dueOn.text.trim()) ||
        !AcademyPracticeQuizCloud.validQuestions(rows)) {
      setState(() =>
          error = 'الاسم 3 أحرف على الأقل، كل سؤال 6 أحرف، 2-4 خيارات مختلفة، '
              'وتاريخ صحيح من التقويم أو بدون موعد.');
      return;
    }
    Navigator.pop(context, {
      'title': title.text.trim(),
      'description': description.text.trim(),
      'dueOn': dueOn.text.trim(),
      'maxAttempts': maxAttempts,
      'questions': rows
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('محرر الاختبار القصير'),
        content: SizedBox(
            width: 650,
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  TextField(
                      controller: title,
                      maxLength: 140,
                      decoration: const InputDecoration(
                          labelText: 'عنوان الاختبار',
                          border: OutlineInputBorder())),
                  TextField(
                      controller: description,
                      maxLength: 1200,
                      maxLines: 2,
                      decoration: const InputDecoration(
                          labelText: 'وصف اختياري',
                          border: OutlineInputBorder())),
                  AcademyDateField(
                      controller: dueOn,
                      label: 'آخر موعد (اختياري)',
                      helperText: 'يُحفظ بتوقيت UTC',
                      decoration:
                          const InputDecoration(border: OutlineInputBorder())),
                  AcademyDropdownFormField<int>(
                      isExpanded: true,
                      initialValue: maxAttempts,
                      decoration: const InputDecoration(
                          labelText: 'الحد الأقصى للمحاولات'),
                      items: const [1, 2, 3]
                          .map((n) =>
                              DropdownMenuItem(value: n, child: Text('$n')))
                          .toList(),
                      onChanged: (n) => setState(() => maxAttempts = n ?? 2)),
                  for (var index = 0; index < questions.length; index++)
                    Card(
                        margin: const EdgeInsets.only(top: 14),
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Expanded(
                                        child: Text('السؤال ${index + 1}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium)),
                                    if (questions.length > 2)
                                      IconButton(
                                          tooltip: 'حذف السؤال ${index + 1}',
                                          icon:
                                              const Icon(Icons.delete_outline),
                                          onPressed: () {
                                            final removed =
                                                questions.removeAt(index);
                                            setState(() {});
                                            WidgetsBinding.instance
                                                .addPostFrameCallback(
                                                    (_) => removed.dispose());
                                          })
                                  ]),
                                  TextField(
                                      controller: questions[index].prompt,
                                      maxLength: 350,
                                      decoration: const InputDecoration(
                                          labelText: 'نص السؤال',
                                          border: OutlineInputBorder())),
                                  for (var k = 0;
                                      k < questions[index].options.length;
                                      k++)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: TextField(
                                            controller:
                                                questions[index].options[k],
                                            maxLength: 150,
                                            decoration: InputDecoration(
                                                labelText: 'الخيار ${k + 1}',
                                                border:
                                                    const OutlineInputBorder()))),
                                  Row(children: [
                                    if (questions[index].options.length > 2)
                                      TextButton.icon(
                                          onPressed: () {
                                            final last = questions[index]
                                                .options
                                                .removeLast();
                                            if (questions[index].correct >=
                                                questions[index]
                                                    .options
                                                    .length) {
                                              questions[index].correct = 0;
                                            }
                                            setState(() {});
                                            WidgetsBinding.instance
                                                .addPostFrameCallback(
                                                    (_) => last.dispose());
                                          },
                                          icon: const Icon(
                                              Icons.remove_circle_outline),
                                          label: const Text('حذف خيار')),
                                    if (questions[index].options.length < 4)
                                      TextButton.icon(
                                          onPressed: () => setState(() =>
                                              questions[index].options.add(
                                                  TextEditingController())),
                                          icon: const Icon(
                                              Icons.add_circle_outline),
                                          label: const Text('إضافة خيار')),
                                  ]),
                                  AcademyDropdownFormField<int>(
                                      isExpanded: true,
                                      key: ValueKey(
                                          'choice_${index}_${questions[index].options.length}'),
                                      initialValue: questions[index].correct,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'رقم الإجابة الصحيحة (سري على الخادم)'),
                                      items: List<int>.generate(
                                              questions[index].options.length,
                                              (i) => i)
                                          .map((i) => DropdownMenuItem(
                                              value: i,
                                              child: Text('الخيار ${i + 1}')))
                                          .toList(),
                                      onChanged: (i) => setState(() =>
                                          questions[index].correct = i ?? 0)),
                                ]))),
                  if (questions.length < 8)
                    TextButton.icon(
                        onPressed: () => setState(
                            () => questions.add(_QuestionControllers())),
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('أضف سؤالًا')),
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(onPressed: _save, child: const Text('حفظ المسودة'))
        ],
      );
}
