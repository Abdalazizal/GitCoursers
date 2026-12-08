import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/text_limits.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/errors/academy_error_text.dart';
import '../../core/files/bounded_file_stream.dart';
import '../../core/labs/lab_challenges.dart';
import '../../core/labs/lab_practice.dart';
import '../../core/labs/lab_workflow.dart';
import '../../core/storage/local_store.dart';

/// Section 05 practice tabs: training plans (section_05_item_05), challenges
/// and submissions (_04, _06), rubric review (_07) and the attempt log (_08).

const labStepDoneKey = 'labs_step_done_v1';

/// Built-in walkthrough, kept as a labelled sample next to real plans.
const labSampleSteps = <Map<String, dynamic>>[
  {'id': 'lab05_step1', 'order': 0, 'title': 'راجع هدف المختبر'},
  {'id': 'lab05_step2', 'order': 1, 'title': 'نفّذ الأمر help في المحاكي'},
  {'id': 'lab05_step3', 'order': 2, 'title': 'اكتب حلك للتحدي الأول'},
];

const labSampleChallenges = <LabChallenge>[
  LabChallenge(
    id: 'lab05_ch1',
    title: 'اكتب دالة تجمع رقمين',
    scenario: 'لديك رقمان ويجب إرجاع مجموعهما بدقة.',
    level: 'beginner',
    hints: [
      'ابدأ بتعريف الدالة واسم المعاملين.',
      'استخدم return لإرجاع المجموع.'
    ],
    timeLimitMinutes: 10,
    acceptanceTests: [
      'تعيد الدالة 2 + 3 = 5',
      'تعيد الدالة 0 عند إدخال صفر وصفر',
      'تعمل مع الأرقام السالبة'
    ],
  ),
  LabChallenge(
    id: 'lab05_ch2',
    title: 'اكتب شرطاً يتحقق من عدد زوجي',
    scenario: 'أعطِ الدالة عدداً صحيحاً وأرجِع هل هو زوجي.',
    level: 'beginner',
    hints: ['استخدم باقي القسمة على 2.'],
    timeLimitMinutes: 15,
    acceptanceTests: ['يعيد true للعدد 4', 'يعيد false للعدد 7'],
  ),
  LabChallenge(
    id: 'lab05_ch3',
    title: 'ابحث عن عنصر في قائمة مرتبة',
    scenario: 'لديك قائمة مرتبة تصاعدياً ويجب تحديد موضع عنصر بسرعة.',
    level: 'advanced',
    hints: [
      'قسّم القائمة إلى نصفين في كل خطوة.',
      'توقف عند تساوي الحدين.',
      'تحقق من الحالة الفارغة.'
    ],
    timeLimitMinutes: 45,
    acceptanceTests: [
      'تجد العنصر الموجود',
      'تعيد -1 للعنصر الغائب',
      'تعمل مع قائمة فارغة'
    ],
  ),
];

const _readError = 'تعذر قراءة هذه البيانات، والكتابة معطّلة لحمايتها.';

List<Map<String, dynamic>>? _readOrNull(LocalStore store, String key) {
  try {
    return store.readRecords(key);
  } catch (_) {
    return null;
  }
}

void _snack(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));

String _err(Object e) => e is FormatException
    ? e.message
    : e is StateError
        ? e.message
        : describeError(e);

/// Authored challenges plus the built-in samples, samples last.
List<LabChallenge> labAllChallenges(LocalStore store) {
  final rows = _readOrNull(store, LabChallengeStore.key) ?? const [];
  return [
    for (final r in rows)
      if (r['archived'] != true) LabChallengeStore.fromRow(r),
    ...labSampleChallenges,
  ];
}

/// Live, non-archived curriculum nodes of one type, as id → title.
Map<String, String> _curriculumOptions(LocalStore store, String type) {
  final nodes = _readOrNull(store, AcademyCurriculum.nodesKey) ?? const [];
  return {
    for (final n in nodes)
      if (n['type'] == type && n['archived'] != true)
        n['id'].toString(): '${n['title']}'
            '${n['status'] == 'published' ? '' : ' (${AcademyCurriculum.stateLabels[n['status']] ?? n['status']})'}'
  };
}

// ---------------------------------------------------------------------------
// Training plans — section_05_item_05

class LabStepsTab extends StatefulWidget {
  const LabStepsTab({super.key, required this.store});
  final LocalStore store;
  @override
  State<LabStepsTab> createState() => _LabStepsTabState();
}

class _LabStepsTabState extends State<LabStepsTab> {
  String? selectedPlan;

  Set<String> _sampleDone() {
    final rows = _readOrNull(widget.store, labStepDoneKey) ??
        const <Map<String, dynamic>>[];
    return {for (final row in rows) row['id'].toString()};
  }

  Future<void> _toggleSample(String id, bool value) async {
    final done = _sampleDone();
    value ? done.add(id) : done.remove(id);
    if (_readOrNull(widget.store, labStepDoneKey) == null) {
      if (mounted) _snack(context, _readError);
      return;
    }
    await widget.store.writeRecords(labStepDoneKey, [
      for (final d in done) {'id': d}
    ]);
    if (mounted) setState(() {});
  }

  Future<void> _editPlan([Map<String, dynamic>? original]) async {
    final lessons = _curriculumOptions(widget.store, 'lesson');
    final skills = _curriculumOptions(widget.store, 'skill');
    if (lessons.isEmpty || skills.isEmpty) {
      _snack(context,
          'أنشئ درسًا ومهارة في المنهج أولًا؛ كل خطة تدريب ترتبط بدرس ومهارة مستهدفة.');
      return;
    }
    final title =
        TextEditingController(text: original?['title']?.toString() ?? '');
    final objective =
        TextEditingController(text: original?['objective']?.toString() ?? '');
    final steps = TextEditingController(
        text: original == null ? '' : LabPlans.stepLines(original));
    var lessonId = lessons.containsKey(original?['lessonId'])
        ? original!['lessonId'] as String
        : lessons.keys.first;
    var skillId = skills.containsKey(original?['skillId'])
        ? original!['skillId'] as String
        : skills.keys.first;
    String? problem;
    try {
      final plan = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, objective, steps],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: Text(original == null
                            ? 'خطة تدريب جديدة'
                            : 'تعديل خطة التدريب'),
                        content: SizedBox(
                            width: 620,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  TextField(
                                      controller: title,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            LabPlans.maxTitle)
                                      ],
                                      decoration: const InputDecoration(
                                          labelText: 'عنوان الخطة *')),
                                  const SizedBox(height: 8),
                                  AcademySelectField<String>(
                                      label: 'الدرس المرتبط *',
                                      icon: Icons.menu_book_outlined,
                                      value: lessonId,
                                      options: lessons,
                                      onChanged: (v) => update(
                                          () => lessonId = v ?? lessonId)),
                                  const SizedBox(height: 8),
                                  AcademySelectField<String>(
                                      label: 'المهارة المستهدفة *',
                                      icon: Icons.workspace_premium_outlined,
                                      value: skillId,
                                      options: skills,
                                      onChanged: (v) =>
                                          update(() => skillId = v ?? skillId)),
                                  const SizedBox(height: 8),
                                  TextField(
                                      controller: objective,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      decoration: const InputDecoration(
                                          labelText: 'هدف التدريب')),
                                  const SizedBox(height: 8),
                                  TextField(
                                      controller: steps,
                                      minLines: 4,
                                      maxLines: 10,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(8000)
                                      ],
                                      decoration: const InputDecoration(
                                          labelText: 'الخطوات *',
                                          helperMaxLines: 3,
                                          helperText:
                                              'سطر لكل خطوة: العنوان | المدخلات | المشاهدة المتوقعة | معيار النجاح')),
                                  if (problem != null)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Text(problem!,
                                            style: TextStyle(
                                                color: Theme.of(ctx)
                                                    .colorScheme
                                                    .error))),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                try {
                                  final now = DateTime.now();
                                  Navigator.pop(
                                      ctx,
                                      LabPlans.create(
                                          id: original?['id']?.toString() ??
                                              'plan_${now.microsecondsSinceEpoch}',
                                          title: title.text,
                                          lessonId: lessonId,
                                          lessonTitle: lessons[lessonId]!,
                                          skillId: skillId,
                                          skillTitle: skills[skillId]!,
                                          objective: objective.text,
                                          steps:
                                              LabPlans.parseSteps(steps.text),
                                          now: now,
                                          previous: original));
                                } on FormatException catch (e) {
                                  update(() => problem = e.message);
                                }
                              },
                              child: const Text('حفظ الخطة')),
                        ],
                      ))));
      if (plan == null || !mounted) return;
      final rows = _readOrNull(widget.store, LabPlans.key);
      if (rows == null) return _snack(context, _readError);
      await widget.store.writeRecords(LabPlans.key, [
        for (final r in rows)
          if (r['id'] != plan['id']) r,
        plan,
      ]);
      if (mounted) setState(() => selectedPlan = plan['id'] as String);
    } catch (e) {
      if (mounted) _snack(context, 'تعذر حفظ الخطة: ${_err(e)}');
    } finally {
      title.dispose();
      objective.dispose();
      steps.dispose();
    }
  }

  Future<void> _execute(Map<String, dynamic> plan, Map<String, dynamic> step,
      {String? retryOf}) async {
    final observation = TextEditingController();
    final evidence = TextEditingController();
    final environment = TextEditingController();
    final error = TextEditingController();
    var outcome = 'passed';
    String? problem;
    try {
      final row = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [observation, evidence, environment, error],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: Text('تنفيذ: ${step['title']}'),
                        content: SizedBox(
                            width: 560,
                            child: SingleChildScrollView(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  if ((step['input'] ?? '')
                                      .toString()
                                      .isNotEmpty)
                                    Text('المدخلات: ${step['input']}'),
                                  if ((step['expected'] ?? '')
                                      .toString()
                                      .isNotEmpty)
                                    Text('المتوقع: ${step['expected']}'),
                                  Text('معيار النجاح: ${step['criterion']}'),
                                  Text(
                                      'يُسجل التنفيذ على الدرس «${plan['lessonTitle']}» والمهارة «${plan['skillTitle']}».'),
                                  const SizedBox(height: 8),
                                  AcademySelectField<String>(
                                      label: 'النتيجة',
                                      icon: Icons.fact_check_outlined,
                                      value: outcome,
                                      options: _outcomes,
                                      onChanged: (v) =>
                                          update(() => outcome = v ?? outcome)),
                                  for (final (c, label) in [
                                    (observation, 'ما شاهدته'),
                                    (evidence, 'الدليل (لقطة، ناتج، رابط ملف)'),
                                    (environment, 'البيئة (الجهاز، الإصدار)'),
                                    (error, 'الخطأ إن وجد'),
                                  ])
                                    TextField(
                                        controller: c,
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              LabWorkflow.maxAttemptText)
                                        ],
                                        decoration:
                                            InputDecoration(labelText: label)),
                                  if (problem != null)
                                    Text(problem!,
                                        style: TextStyle(
                                            color: Theme.of(ctx)
                                                .colorScheme
                                                .error)),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                try {
                                  final now = DateTime.now();
                                  Navigator.pop(
                                      ctx,
                                      LabPlans.execution(
                                          plan: plan,
                                          step: step,
                                          id: 'att_${now.microsecondsSinceEpoch}',
                                          outcome: outcome,
                                          at: now,
                                          observation: observation.text.trim(),
                                          evidence: evidence.text.trim(),
                                          environment: environment.text.trim(),
                                          error: error.text.trim(),
                                          retryOf: retryOf));
                                } on FormatException catch (e) {
                                  update(() => problem = e.message);
                                }
                              },
                              child: const Text('تسجيل التنفيذ')),
                        ],
                      ))));
      if (row == null || !mounted) return;
      final rows = _readOrNull(widget.store, LabWorkflow.attemptsKey);
      if (rows == null) return _snack(context, _readError);
      await widget.store.writeRecords(
          LabWorkflow.attemptsKey, LabWorkflow.recordAttempt(rows, row));
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) _snack(context, 'تعذر تسجيل التنفيذ: ${_err(e)}');
    } finally {
      observation.dispose();
      evidence.dispose();
      environment.dispose();
      error.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plans = [
      for (final p in _readOrNull(widget.store, LabPlans.key) ?? const [])
        if (p['archived'] != true) p
    ];
    final attempts = _readOrNull(widget.store, LabWorkflow.attemptsKey) ??
        const <Map<String, dynamic>>[];
    final plan = plans.where((p) => p['id'] == selectedPlan).firstOrNull;
    final sampleDone = _sampleDone();
    final sampleNext = LabWorkflow.nextStep(labSampleSteps, sampleDone);
    return HorizonListView.children(
        padding: const EdgeInsets.all(16),
        children: [
          Text('خطط التدريب', style: theme.textTheme.titleLarge),
          const Text(
              'كل خطة مرتبطة بدرس من المنهج ومهارة مستهدفة، ولكل خطوة مدخلات ومشاهدة متوقعة ومعيار نجاح. '
              'كل تنفيذ يُحفظ في سجل المحاولات ومعه الدرس والمهارة.'),
          const SizedBox(height: 8),
          FilledButton.icon(
              onPressed: () => _editPlan(),
              icon: const Icon(Icons.add),
              label: const Text('خطة تدريب جديدة')),
          if (plans.isEmpty) const HorizonInlineEmpty('لا توجد خطط تدريب بعد.'),
          for (final p in plans)
            HorizonListRow(
                selected: p['id'] == selectedPlan,
                leading: const Icon(Icons.playlist_add_check),
                title: Text(p['title'].toString()),
                subtitle: Text(
                    'الدرس: ${p['lessonTitle']} • المهارة: ${p['skillTitle']} • '
                    'أنجز ${LabPlans.passedSteps(p, attempts).length} من ${LabPlans.steps(p).length}'),
                onTap: () => setState(() => selectedPlan = p['id'] as String),
                trailing: IconButton(
                    tooltip: 'تعديل الخطة',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _editPlan(p))),
          if (plan != null) ...[
            const Divider(height: 24),
            Text(plan['title'].toString(), style: theme.textTheme.titleMedium),
            if ((plan['objective'] ?? '').toString().isNotEmpty)
              Text('الهدف: ${plan['objective']}'),
            Text(LabPlans.nextStep(plan, attempts) == null
                ? 'نجحت كل الخطوات.'
                : 'الخطوة التالية: ${LabPlans.nextStep(plan, attempts)!['title']}'),
            for (final step in LabPlans.steps(plan))
              Builder(builder: (context) {
                final runs = [
                  for (final a in LabPlans.attemptsOf(plan, attempts))
                    if (a['stepId'] == step['id']) a
                ];
                final passed = runs.any((a) => a['outcome'] == 'passed');
                final lastFailed = runs.lastWhere(
                    (a) => a['outcome'] == 'failed',
                    orElse: () => const {});
                return HorizonListRow(
                    leading: Icon(passed
                        ? Icons.check_circle_outline
                        : Icons.radio_button_unchecked),
                    title: Text(step['title'].toString()),
                    subtitle: Text([
                      if ((step['input'] ?? '').toString().isNotEmpty)
                        'المدخلات: ${step['input']}',
                      if ((step['expected'] ?? '').toString().isNotEmpty)
                        'المتوقع: ${step['expected']}',
                      'المعيار: ${step['criterion']}',
                      'التنفيذات: ${runs.length}',
                    ].join('\n')),
                    isThreeLine: true,
                    // A Row, not a flow: a trailing flow takes the whole
                    // tile width and breaks the ListTile layout.
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (lastFailed.isNotEmpty && !passed)
                        IconButton(
                            tooltip: 'إعادة التجربة',
                            icon: const Icon(Icons.replay),
                            onPressed: () => _execute(plan, step,
                                retryOf: lastFailed['id'] as String)),
                      IconButton(
                          tooltip: 'تسجيل تنفيذ',
                          icon: const Icon(Icons.play_arrow_rounded),
                          onPressed: () => _execute(plan, step)),
                    ]));
              }),
          ],
          const Divider(height: 28),
          Text('خطة نموذجية للتجربة', style: theme.textTheme.titleMedium),
          const Text(
              'بيانات تجريبية: هذه الخطوات عينة لتجربة الشاشة، غير مرتبطة بدرس.'),
          Text(sampleNext == null
              ? 'أكملت كل الخطوات.'
              : 'الخطوة التالية: ${sampleNext['title']}'),
          for (final step in labSampleSteps)
            CheckboxListTile(
              value: sampleDone.contains(step['id']),
              title: Text(step['title'] as String),
              onChanged: (value) =>
                  _toggleSample(step['id'] as String, value ?? false),
            ),
        ]);
  }
}

const _outcomes = <String, String>{
  'passed': 'نجحت',
  'failed': 'فشلت',
  'skipped': 'تُخطيت',
};

// ---------------------------------------------------------------------------
// Challenges and submissions — section_05_item_04 and _06

class LabChallengesTab extends StatefulWidget {
  const LabChallengesTab({super.key, required this.store});
  final LocalStore store;
  @override
  State<LabChallengesTab> createState() => _LabChallengesTabState();
}

class _LabChallengesTabState extends State<LabChallengesTab> {
  String? selected;
  String level = 'all';
  String query = '';
  int revealed = 0;
  final checks = <int>{};
  final search = TextEditingController();
  final answer = TextEditingController();
  String? attachmentName;
  Uint8List? attachmentBytes;

  @override
  void dispose() {
    search.dispose();
    answer.dispose();
    super.dispose();
  }

  LabChallenge? _find(String? id) =>
      labAllChallenges(widget.store).where((c) => c.id == id).firstOrNull;

  void _select(String id) {
    final rows = _readOrNull(widget.store, LabChallenges.progressKey) ??
        const <Map<String, dynamic>>[];
    final saved = LabChallenges.progressFor(rows, id);
    setState(() {
      selected = id;
      revealed = (saved?['revealed'] as int?) ?? 0;
      checks
        ..clear()
        ..addAll(saved == null
            ? const <int>[]
            : (saved['checked'] as List).cast<int>());
    });
  }

  Future<void> _persist() async {
    final current = _find(selected);
    if (current == null) return;
    final rows = _readOrNull(widget.store, LabChallenges.progressKey);
    if (rows == null) return _snack(context, _readError);
    try {
      final row = LabChallenges.progressRow(
          challenge: current,
          checked: checks,
          revealed: revealed,
          at: DateTime.now());
      await widget.store.writeRecords(
          LabChallenges.progressKey, LabChallenges.saveProgress(rows, row));
    } catch (error) {
      if (mounted) _snack(context, 'تعذر حفظ التقدم: ${describeError(error)}');
    }
  }

  Future<void> _pickAttachment() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: LabSubmissions.attachmentExtensions.toList(),
          withData: false,
          withReadStream: true);
      final file = picked?.files.firstOrNull;
      if (file == null || !mounted) return;
      if (file.size < 1 ||
          file.size > LabSubmissions.maxAttachmentBytes ||
          file.readStream == null) {
        _snack(context, 'الملف فارغ أو أكبر من 512 كيلوبايت.');
        return;
      }
      final bytes = await readBoundedFile(file.readStream!,
          size: file.size,
          maxBytes: LabSubmissions.maxAttachmentBytes,
          active: () => mounted);
      if (mounted) {
        setState(() {
          attachmentName = file.name;
          attachmentBytes = bytes;
        });
      }
    } catch (e) {
      if (mounted) _snack(context, 'تعذر قراءة الملف: ${describeError(e)}');
    }
  }

  Future<void> _submit() async {
    final existing = _readOrNull(widget.store, LabWorkflow.submissionsKey);
    if (existing == null) return _snack(context, _readError);
    if (selected == null) return _snack(context, 'اختر تحدياً أولاً.');
    try {
      final now = DateTime.now();
      final row = LabSubmissions.create(
          id: 'sub_${now.microsecondsSinceEpoch}',
          challengeId: selected!,
          text: answer.text,
          at: now,
          existing: existing,
          attachmentName: attachmentName,
          attachmentBytes: attachmentBytes);
      final next = LabWorkflow.addSubmission(existing, row);
      await widget.store.writeRecords(LabWorkflow.submissionsKey, next);
      answer.clear();
      if (mounted) {
        setState(() {
          attachmentName = null;
          attachmentBytes = null;
        });
        _snack(context,
            'أُرسل الحل (النسخة ${row['version']}) وهو بانتظار مراجعة المعلم.');
      }
    } catch (error) {
      if (mounted) _snack(context, 'تعذر الإرسال: ${_err(error)}');
    }
  }

  Future<void> _editChallenge() async {
    final title = TextEditingController();
    final scenario = TextEditingController();
    final hints = TextEditingController();
    final tests = TextEditingController();
    final rubric = TextEditingController();
    var lvl = 'beginner';
    var minutes = 30;
    final lessons = _curriculumOptions(widget.store, 'lesson');
    final skills = _curriculumOptions(widget.store, 'skill');
    var lessonId = '';
    var skillId = '';
    String? problem;
    try {
      final created = await horizonShowDialog<LabChallenge>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, scenario, hints, tests, rubric],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: const Text('تحدٍّ جديد'),
                        content: SizedBox(
                            width: 620,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  TextField(
                                      controller: title,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(160)
                                      ],
                                      decoration: const InputDecoration(
                                          labelText: 'عنوان التحدي *')),
                                  TextField(
                                      controller: scenario,
                                      maxLines: 3,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      decoration: const InputDecoration(
                                          labelText: 'السيناريو *')),
                                  const SizedBox(height: 8),
                                  AcademySelectField<String>(
                                      label: 'المستوى',
                                      icon: Icons.stairs_outlined,
                                      value: lvl,
                                      options: LabChallenges.levels,
                                      onChanged: (v) =>
                                          update(() => lvl = v ?? lvl)),
                                  const SizedBox(height: 8),
                                  AcademySelectField<int>(
                                      label: 'الوقت المقترح',
                                      icon: Icons.timer_outlined,
                                      value: minutes,
                                      options: {
                                        for (final m in const [
                                          10,
                                          15,
                                          20,
                                          30,
                                          45,
                                          60,
                                          90,
                                          120
                                        ])
                                          m: '$m دقيقة'
                                      },
                                      onChanged: (v) =>
                                          update(() => minutes = v ?? minutes)),
                                  const SizedBox(height: 8),
                                  AcademySelectField<String>(
                                      label: 'الدرس المرتبط',
                                      icon: Icons.menu_book_outlined,
                                      value: lessonId,
                                      options: {'': 'بلا درس', ...lessons},
                                      onChanged: (v) =>
                                          update(() => lessonId = v ?? '')),
                                  const SizedBox(height: 8),
                                  AcademySelectField<String>(
                                      label: 'المهارة المستهدفة',
                                      icon: Icons.workspace_premium_outlined,
                                      value: skillId,
                                      options: {'': 'بلا مهارة', ...skills},
                                      onChanged: (v) =>
                                          update(() => skillId = v ?? '')),
                                  for (final (c, label, helper) in [
                                    (
                                      hints,
                                      'التلميحات',
                                      'سطر لكل تلميح (حتى 5)'
                                    ),
                                    (
                                      tests,
                                      'اختبارات القبول *',
                                      'سطر لكل اختبار (حتى 10)'
                                    ),
                                    (
                                      rubric,
                                      'معايير التقييم',
                                      'سطر لكل معيار: المعيار | النقاط. فارغ: من اختبارات القبول'
                                    ),
                                  ])
                                    TextField(
                                        controller: c,
                                        minLines: 2,
                                        maxLines: 6,
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(4000)
                                        ],
                                        decoration: InputDecoration(
                                            labelText: label,
                                            helperText: helper)),
                                  if (problem != null)
                                    Text(problem!,
                                        style: TextStyle(
                                            color: Theme.of(ctx)
                                                .colorScheme
                                                .error)),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                List<String> lines(String t) => [
                                      for (final l in t.split('\n'))
                                        if (l.trim().isNotEmpty) l.trim()
                                    ];
                                final c = LabChallenge(
                                    id:
                                        'ch_${DateTime.now().microsecondsSinceEpoch}',
                                    title: title.text.trim(),
                                    scenario: scenario.text.trim(),
                                    level: lvl,
                                    hints: lines(hints.text),
                                    timeLimitMinutes: minutes,
                                    acceptanceTests: lines(tests.text),
                                    lessonId: lessonId,
                                    skillId: skillId,
                                    rubric: LabChallengeStore.parseRubric(
                                        rubric.text),
                                    sample: false);
                                final issues = LabChallengeStore.validate(c);
                                if (issues.isNotEmpty) {
                                  update(() => problem = issues.first);
                                  return;
                                }
                                Navigator.pop(ctx, c);
                              },
                              child: const Text('حفظ التحدي')),
                        ],
                      ))));
      if (created == null || !mounted) return;
      final rows = _readOrNull(widget.store, LabChallengeStore.key);
      if (rows == null) return _snack(context, _readError);
      await widget.store.writeRecords(LabChallengeStore.key, [
        ...rows,
        LabChallengeStore.toRow(created, now: DateTime.now()),
      ]);
      if (mounted) _select(created.id);
    } catch (e) {
      if (mounted) _snack(context, 'تعذر حفظ التحدي: ${_err(e)}');
    } finally {
      for (final c in [title, scenario, hints, tests, rubric]) {
        c.dispose();
      }
    }
  }

  List<Widget> _detail(LabChallenge current, List<Map<String, dynamic>> mine) {
    final hint = LabChallenges.hintAt(current, revealed);
    final explain = LabChallenges.explain(current, checks);
    final latest = LabSubmissions.latestFor(mine, current.id);
    final blocked = LabSubmissions.submitBlocked(mine, current.id);
    return [
      const Divider(),
      Text('السيناريو: ${current.scenario}'),
      Text(
          'الوقت المقترح: ${current.timeLimitMinutes} دقيقة (إرشادي ولا يُفرض).'),
      for (var i = 0; i < revealed; i++)
        Text('تلميح ${i + 1}: ${current.hints[i]}'),
      OutlinedButton(
        onPressed: hint == null
            ? null
            : () {
                setState(() => revealed++);
                _persist();
              },
        child: Text(hint == null
            ? 'لا تلميحات إضافية'
            : 'أظهر التلميح ${revealed + 1} من ${current.hints.length}'),
      ),
      const Text('اختبارات القبول (ضع علامة على ما تحقق منه بنفسك):'),
      for (var i = 0; i < current.acceptanceTests.length; i++)
        CheckboxListTile(
          value: checks.contains(i),
          title: Text(current.acceptanceTests[i]),
          onChanged: (v) {
            setState(() {
              if (v == true) {
                checks.add(i);
              } else {
                checks.remove(i);
              }
            });
            _persist();
          },
        ),
      Text(explain.text),
      const SizedBox(height: 6),
      Text('معايير التقييم: ${[
        for (final c in LabRubric.criteriaFor(current))
          '${c['title']} (${c['points']})'
      ].join('، ')}'),
      if (latest != null) ...[
        const SizedBox(height: 6),
        HorizonNotice(
            icon: Icons.assignment_turned_in_outlined,
            title:
                'آخر تسليم: النسخة ${latest['version'] ?? 1} — ${labSubmissionState(latest['state']?.toString() ?? '')}',
            body: LabRubric.explainForStudent(latest).join('\n')),
      ],
      if (blocked != null) Text(blocked),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final mine = _readOrNull(widget.store, LabWorkflow.submissionsKey) ??
        const <Map<String, dynamic>>[];
    final all = labAllChallenges(widget.store);
    final visible = LabChallenges.filter(all,
        level: level == 'all' ? null : level, query: query);
    final current = _find(selected);
    final authored = all.where((c) => !c.sample).length;
    return HorizonListView.children(
        padding: const EdgeInsets.all(16),
        children: [
          Text(authored == 0
              ? 'بيانات تجريبية: التحديات هنا عينة لتجربة الشاشة.'
              : 'تحديات معدّة: $authored، والبقية عينات تجريبية موسومة.'),
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                  onPressed: _editChallenge,
                  icon: const Icon(Icons.add),
                  label: const Text('تحدٍّ جديد'))),
          TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            controller: search,
            onChanged: (v) => setState(() => query = v),
            decoration: const InputDecoration(
              labelText: 'ابحث في التحديات',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ChoiceChip(
              label: const Text('الكل'),
              selected: level == 'all',
              onSelected: (_) => setState(() => level = 'all'),
            ),
            for (final e in LabChallenges.levels.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: level == e.key,
                onSelected: (_) => setState(() => level = e.key),
              ),
          ]),
          Text('عدد النتائج: ${visible.length}'),
          if (visible.isEmpty)
            const HorizonInlineEmpty(
                'لا توجد تحديات تطابق البحث أو المستوى. جرّب كلمة أخرى أو اختر «الكل».'),
          RadioGroup<String>(
            groupValue: selected,
            onChanged: (value) {
              if (value != null) _select(value);
            },
            child: Column(children: [
              for (final c in visible)
                RadioListTile<String>(
                  value: c.id,
                  title: Text(c.title),
                  subtitle: Text(
                      '${LabChallenges.levels[c.level]} · ${c.timeLimitMinutes} دقيقة مقترحة'
                      '${c.sample ? ' · عينة' : ''}'),
                ),
            ]),
          ),
          if (current != null) ..._detail(current, mine),
          const Divider(),
          TextField(
            controller: answer,
            maxLines: null,
            minLines: 4,
            maxLength: LabWorkflow.maxSubmissionChars,
            decoration: const InputDecoration(
                labelText: 'حلك', border: OutlineInputBorder()),
          ),
          HorizonFlow(spacing: 8, runSpacing: 6, children: [
            OutlinedButton.icon(
                onPressed: _pickAttachment,
                icon: const Icon(Icons.attach_file),
                label: Text(attachmentName == null
                    ? 'إرفاق ملف (حتى 512 ك.ب)'
                    : 'المرفق: $attachmentName')),
            if (attachmentName != null)
              TextButton(
                  onPressed: () => setState(() {
                        attachmentName = null;
                        attachmentBytes = null;
                      }),
                  child: const Text('إزالة المرفق')),
          ]),
          const SizedBox(height: 8),
          FilledButton(
              onPressed: _submit, child: const Text('إرسال الحل للمراجعة')),
          const Divider(),
          Text('حلولي (${mine.length}):'),
          for (final row in mine.reversed)
            HorizonListRow(
                leading: Icon(LabSubmissions.verify(row)
                    ? Icons.verified_user_outlined
                    : Icons.gpp_maybe_outlined),
                title: Text(
                    '${_find(row['challengeId']?.toString())?.title ?? row['challengeId']} · النسخة ${row['version'] ?? 1}'),
                subtitle: Text(
                    '${labSubmissionState(row['state']?.toString() ?? '')} • '
                    '${row['sha256'] == null ? 'تسليم قديم بلا بصمة' : LabSubmissions.verify(row) ? 'البصمة سليمة' : 'البصمة لا تطابق المحتوى'}'),
                trailing: row['sha256'] == null
                    ? null
                    : IconButton(
                        tooltip: 'نسخ إيصال التسليم',
                        icon: const Icon(Icons.receipt_long_outlined),
                        onPressed: () async {
                          await Clipboard.setData(
                              ClipboardData(text: LabSubmissions.receipt(row)));
                          if (context.mounted) {
                            _snack(context,
                                'نُسخ الإيصال: يثبت وقت التسليم وبصمته دون نص الحل.');
                          }
                        })),
        ]);
  }
}

String labSubmissionState(String state) => switch (state) {
      'pending_review' => 'بانتظار مراجعة المعلم',
      'approved' => 'موافق عليه من المعلم',
      'needs_revision' => 'يحتاج تعديلاً',
      _ => state,
    };

// ---------------------------------------------------------------------------
// Review with a rubric — section_05_item_07

class LabReviewTab extends StatefulWidget {
  const LabReviewTab({super.key, required this.store});
  final LocalStore store;
  @override
  State<LabReviewTab> createState() => _LabReviewTabState();
}

class _LabReviewTabState extends State<LabReviewTab> {
  final reviewer = TextEditingController();
  bool showReviewed = false;

  @override
  void dispose() {
    reviewer.dispose();
    super.dispose();
  }

  Future<void> _evaluate(Map<String, dynamic> row,
      {bool correction = false}) async {
    if (reviewer.text.trim().isEmpty) {
      _snack(context, 'اكتب اسم المقيّم أولًا.');
      return;
    }
    final challenge = labAllChallenges(widget.store)
        .where((c) => c.id == row['challengeId'])
        .firstOrNull;
    final criteria = LabRubric.criteriaFor(challenge);
    final points = {
      for (final c in criteria) c['id'] as String: c['points'] as int
    };
    final reasons = {
      for (final c in criteria) c['id'] as String: TextEditingController()
    };
    final steps = TextEditingController();
    final why = TextEditingController();
    var decision = 'approved';
    String? problem;
    try {
      final evaluation = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [...reasons.values, steps, why],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title:
                            Text(correction ? 'تصحيح التقييم' : 'تقييم الحل'),
                        content: SizedBox(
                            width: 640,
                            child: SingleChildScrollView(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  const Text(
                                      'الدرجات يضعها المقيّم لكل معيار؛ النظام يجمعها فقط. اذكر سبب كل نقص.'),
                                  for (final c in criteria) ...[
                                    const SizedBox(height: 8),
                                    AcademySelectField<int>(
                                        label:
                                            '${c['title']} (من ${c['points']})',
                                        icon: Icons.grading_outlined,
                                        value: points[c['id']]!,
                                        options: {
                                          for (var i = c['points'] as int;
                                              i >= 0;
                                              i--)
                                            i: '$i'
                                        },
                                        onChanged: (v) => update(() =>
                                            points[c['id'] as String] =
                                                v ?? 0)),
                                    if (points[c['id']]! < (c['points'] as int))
                                      TextField(
                                          controller: reasons[c['id']],
                                          // A written reason, often a full
                                          // sentence: room for a few lines.
                                          minLines: 1,
                                          maxLines: 3,
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.long)
                                          ],
                                          decoration: const InputDecoration(
                                              labelText: 'سبب نقص الدرجة *')),
                                  ],
                                  const SizedBox(height: 8),
                                  TextField(
                                      controller: steps,
                                      minLines: 2,
                                      maxLines: 6,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(4000)
                                      ],
                                      decoration: const InputDecoration(
                                          labelText:
                                              'خطوات التحسين (سطر لكل خطوة)')),
                                  const SizedBox(height: 8),
                                  AcademySelectField<String>(
                                      label: 'القرار',
                                      icon: Icons.gavel_outlined,
                                      value: decision,
                                      options: const {
                                        'approved': 'اعتماد',
                                        'needs_revision': 'طلب تعديل',
                                      },
                                      onChanged: (v) => update(
                                          () => decision = v ?? decision)),
                                  if (correction)
                                    TextField(
                                        controller: why,
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.long)
                                        ],
                                        decoration: const InputDecoration(
                                            labelText: 'سبب التصحيح *')),
                                  if (problem != null)
                                    Text(problem!,
                                        style: TextStyle(
                                            color: Theme.of(ctx)
                                                .colorScheme
                                                .error)),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                try {
                                  if (correction && why.text.trim().isEmpty) {
                                    throw const FormatException(
                                        'اكتب سبب التصحيح');
                                  }
                                  Navigator.pop(
                                      ctx,
                                      LabRubric.evaluate(
                                          criteria: criteria,
                                          scores: {
                                            for (final c in criteria)
                                              c['id'] as String: (
                                                points: points[c['id']]!,
                                                reason: reasons[c['id']]!.text
                                              )
                                          },
                                          improvementSteps:
                                              steps.text.split('\n'),
                                          reviewerId: reviewer.text,
                                          decision: decision,
                                          at: DateTime.now(),
                                          correctionReason: why.text));
                                } on FormatException catch (e) {
                                  update(() => problem = e.message);
                                }
                              },
                              child: const Text('حفظ التقييم')),
                        ],
                      ))));
      if (evaluation == null || !mounted) return;
      final rows = _readOrNull(widget.store, LabWorkflow.submissionsKey);
      if (rows == null) return _snack(context, _readError);
      final updated = LabRubric.apply(row, evaluation);
      await widget.store.writeRecords(LabWorkflow.submissionsKey,
          [for (final r in rows) r['id'] == row['id'] ? updated : r]);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) _snack(context, 'تعذر حفظ التقييم: ${_err(e)}');
    } finally {
      for (final c in [...reasons.values, steps, why]) {
        c.dispose();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _readOrNull(widget.store, LabWorkflow.submissionsKey);
    final pending = [
      for (final r in rows ?? const <Map<String, dynamic>>[])
        if (r['state'] == 'pending_review') r
    ];
    final reviewed = [
      for (final r in rows ?? const <Map<String, dynamic>>[])
        if (r['state'] != 'pending_review') r
    ];
    return HorizonListView
        .children(padding: const EdgeInsets.all(16), children: [
      TextField(
          inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
          controller: reviewer,
          decoration:
              const InputDecoration(labelText: 'معرّف المراجع (المعلم)')),
      const SizedBox(height: 8),
      if (rows == null) const Text(_readError),
      if (rows != null && pending.isEmpty)
        const HorizonInlineEmpty('لا توجد حلول بانتظار المراجعة.'),
      for (final row in pending)
        HorizonPanel(
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'النسخة ${row['version'] ?? 1} · ${row['submittedAt']}',
                        style: Theme.of(context).textTheme.labelLarge),
                    Text(row['text']?.toString() ?? ''),
                    if (row['attachment'] is Map)
                      Text('مرفق: ${(row['attachment'] as Map)['fileName']} '
                          '(${(row['attachment'] as Map)['bytes']} بايت)'),
                    HorizonInfoChip(
                        label: Text(row['sha256'] == null
                            ? 'تسليم قديم بلا بصمة'
                            : LabSubmissions.verify(row)
                                ? 'بصمة المحتوى سليمة'
                                : 'البصمة لا تطابق المحتوى')),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                        onPressed: () => _evaluate(row),
                        icon: const Icon(Icons.grading_outlined),
                        label: const Text('تقييم بالمعايير')),
                  ]),
            )),
      if (reviewed.isNotEmpty) ...[
        const Divider(height: 24),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('الحلول المقيّمة (${reviewed.length})'),
            value: showReviewed,
            onChanged: (v) => setState(() => showReviewed = v)),
        if (showReviewed)
          for (final row in reviewed)
            HorizonListRow(
                title: Text(
                    '${row['challengeId']} · النسخة ${row['version'] ?? 1} · '
                    '${labSubmissionState(row['state']?.toString() ?? '')}'),
                subtitle: Text(LabRubric.explainForStudent(row).join('\n')),
                isThreeLine: true,
                trailing: LabRubric.latest(row) == null
                    ? null
                    : IconButton(
                        tooltip: 'تصحيح التقييم',
                        icon: const Icon(Icons.edit_note_outlined),
                        onPressed: () => _evaluate(row, correction: true))),
      ],
    ]);
  }
}

// ---------------------------------------------------------------------------
// Attempt log — section_05_item_08

class LabAttemptsTab extends StatefulWidget {
  const LabAttemptsTab({super.key, required this.store});
  final LocalStore store;
  @override
  State<LabAttemptsTab> createState() => _LabAttemptsTabState();
}

class _LabAttemptsTabState extends State<LabAttemptsTab> {
  String step = labSampleSteps.first['id'] as String;
  String outcome = 'passed';
  String filter = 'all';

  Future<void> _record() async {
    final rows = _readOrNull(widget.store, LabWorkflow.attemptsKey);
    if (rows == null) return _snack(context, _readError);
    try {
      final now = DateTime.now();
      final next = LabWorkflow.recordAttempt(rows, {
        'id': 'att_${now.microsecondsSinceEpoch}',
        'labId': 'lab05',
        'stepId': step,
        'outcome': outcome,
        'at': now.toIso8601String(),
      });
      await widget.store.writeRecords(LabWorkflow.attemptsKey, next);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) _snack(context, 'تعذر التسجيل: ${_err(error)}');
    }
  }

  Future<void> _retry(Map<String, dynamic> failed) async {
    final observation = TextEditingController();
    final error = TextEditingController();
    var result = 'passed';
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [observation, error],
            child: StatefulBuilder(
                builder: (ctx, update) => AlertDialog(
                      title: const Text('إعادة التجربة'),
                      content:
                          Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(
                            'تُسجل محاولة جديدة مرتبطة بالمحاولة الفاشلة ${failed['id']}؛ '
                            'وتبقى المحاولة الفاشلة في السجل.'),
                        AcademySelectField<String>(
                            label: 'النتيجة',
                            icon: Icons.fact_check_outlined,
                            value: result,
                            options: _outcomes,
                            onChanged: (v) =>
                                update(() => result = v ?? result)),
                        TextField(
                            controller: observation,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(
                                  LabWorkflow.maxAttemptText)
                            ],
                            decoration: const InputDecoration(
                                labelText: 'ما الذي تغيّر وما شاهدته')),
                        TextField(
                            controller: error,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(
                                  LabWorkflow.maxAttemptText)
                            ],
                            decoration: const InputDecoration(
                                labelText: 'الخطأ إن وجد')),
                      ]),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('إلغاء')),
                        FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('تسجيل')),
                      ],
                    ))));
    final observed = observation.text.trim();
    final errorText = error.text.trim();
    observation.dispose();
    error.dispose();
    if (confirmed != true || !mounted) return;
    final rows = _readOrNull(widget.store, LabWorkflow.attemptsKey);
    if (rows == null) return _snack(context, _readError);
    try {
      final now = DateTime.now();
      final next = LabWorkflow.recordAttempt(rows, {
        for (final f in const [
          'labId',
          'stepId',
          'planId',
          'lessonId',
          'skillId',
          'challengeId'
        ])
          if (failed[f] != null) f: failed[f],
        'id': 'att_${now.microsecondsSinceEpoch}',
        'outcome': result,
        if (observed.isNotEmpty) 'observation': observed,
        if (errorText.isNotEmpty) 'error': errorText,
        'at': now.toIso8601String(),
        'retryOf': failed['id'],
      });
      await widget.store.writeRecords(LabWorkflow.attemptsKey, next);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) _snack(context, 'تعذر التسجيل: ${_err(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _readOrNull(widget.store, LabWorkflow.attemptsKey);
    final shown = [
      for (final r in (rows ?? const <Map<String, dynamic>>[]).reversed)
        if (filter == 'all' || r['outcome'] == filter) r
    ];
    final open = rows == null ? const [] : LabWorkflow.openFailures(rows);
    return HorizonListView
        .children(padding: const EdgeInsets.all(16), children: [
      LayoutBuilder(builder: (context, constraints) {
        final fields = <Widget>[
          AcademySelectField<String>(
              label: 'الخطوة التدريبية',
              icon: Icons.route_rounded,
              value: step,
              options: {
                for (final s in labSampleSteps)
                  s['id'] as String: s['title'] as String
              },
              onChanged: (value) => setState(() => step = value ?? step)),
          AcademySelectField<String>(
              label: 'نتيجة المحاولة',
              icon: Icons.fact_check_outlined,
              value: outcome,
              options: {for (final o in LabWorkflow.attemptOutcomes) o: o},
              onChanged: (value) => setState(() => outcome = value ?? outcome)),
        ];
        return constraints.maxWidth < 540
            ? Column(
                children: [fields[0], const SizedBox(height: 10), fields[1]])
            : Row(children: [
                Expanded(child: fields[0]),
                const SizedBox(width: 12),
                Expanded(child: fields[1])
              ]);
      }),
      FilledButton(
          onPressed: rows == null ? null : _record,
          child: const Text('تسجيل محاولة')),
      const Text(
          'تنفيذات خطط التدريب تُسجل من تبويب «التدريب» مع الدرس والمهارة. '
          'المحاولات الفاشلة لا تُحذف تلقائيًا أبدًا، والمكرر يُرفض.'),
      if (rows != null && rows.isNotEmpty)
        HorizonFlow(spacing: 8, runSpacing: 6, children: [
          for (final e in {
            'all': 'الكل (${rows.length})',
            'failed':
                'فاشلة (${rows.where((r) => r['outcome'] == 'failed').length})',
            'passed': 'ناجحة',
            'skipped': 'متخطاة',
          }.entries)
            ChoiceChip(
                label: Text(e.value),
                selected: filter == e.key,
                onSelected: (_) => setState(() => filter = e.key)),
          OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                    ClipboardData(text: LabWorkflow.exportCsv(rows)));
                if (context.mounted) _snack(context, 'نُسخ السجل بصيغة CSV.');
              },
              icon: const Icon(Icons.copy_all_outlined),
              label: const Text('نسخ السجل CSV')),
        ]),
      if (open.isNotEmpty)
        Text('محاولات فاشلة بلا إعادة تجربة: ${open.length}'),
      if (rows == null) const Text(_readError),
      if (rows != null && rows.isEmpty)
        const HorizonInlineEmpty('لا توجد محاولات مسجلة بعد.'),
      for (final row in shown)
        HorizonListRow(
            leading: Icon(row['outcome'] == 'failed'
                ? Icons.error_outline
                : row['outcome'] == 'passed'
                    ? Icons.check_circle_outline
                    : Icons.skip_next_outlined),
            title: Text('${row['stepId']} — ${row['outcome']}'),
            subtitle: Text([
              row['at']?.toString() ?? '',
              if (row['lessonId'] != null) 'الدرس: ${row['lessonId']}',
              if (row['skillId'] != null) 'المهارة: ${row['skillId']}',
              if (row['environment'] != null) 'البيئة: ${row['environment']}',
              if (row['observation'] != null) 'المشاهدة: ${row['observation']}',
              if (row['error'] != null) 'الخطأ: ${row['error']}',
              if (row['retryOf'] != null) 'إعادة لمحاولة: ${row['retryOf']}',
            ].join('\n')),
            trailing: open.contains(row)
                ? IconButton(
                    tooltip: 'إعادة التجربة',
                    icon: const Icon(Icons.replay),
                    onPressed: () => _retry(row))
                : null),
    ]);
  }
}
