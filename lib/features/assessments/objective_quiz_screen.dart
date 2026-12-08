import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:math';

import 'academy_exam_desk_screen.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../app/widgets/dashboard_visual_scope.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/premium_analytics.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/assessments/quiz_practice.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/storage/local_store.dart';
import '../../core/storage/extended_backup_validation.dart';
import 'track_picker.dart';

import '../../core/errors/academy_error_text.dart';

/// Genuine auto-graded local multiple-choice tests. The older self-reported
/// recall assessment remains available separately and is never mixed here.
class ObjectiveQuizScreen extends StatefulWidget {
  const ObjectiveQuizScreen(
      {super.key,
      required this.store,
      this.startWithBank = false,
      this.initialSkillId,
      this.practice,
      this.random});
  final LocalStore store;
  final bool startWithBank;
  final String? initialSkillId;

  /// Opens a practice mode (random, by difficulty, mistakes, retry) on top of
  /// the same bank, grading and attempt log.
  final QuizPracticeMode? practice;

  /// Test seam for random selection.
  final Random? random;
  @override
  State<ObjectiveQuizScreen> createState() => _ObjectiveQuizScreenState();
}

class _ObjectiveQuizScreenState extends State<ObjectiveQuizScreen> {
  late List<Map<String, dynamic>> bank;
  late List<Map<String, dynamic>> attempts;
  String? _questionsRaw;
  String? _attemptsRaw;
  String? _curriculumRaw;
  List<Map<String, dynamic>> trackNodes = [];
  String trackId = '';
  late bool showBank = widget.startWithBank;
  bool takingQuiz = false;
  bool saving = false;
  String? loadError;
  int position = 0;
  List<Map<String, dynamic>> quiz = [];
  List<int?> selections = [];
  Map<String, dynamic>? result;
  // Practice settings and the mode of the running attempt.
  int _randomCount = 10;
  String? _subject;
  int? _level;
  String? _runningMode;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    try {
      _questionsRaw = widget.store.read(ObjectiveQuiz.questionsKey);
      _attemptsRaw = widget.store.read(ObjectiveQuiz.attemptsKey);
      _curriculumRaw = widget.store.read(AcademyCurriculum.nodesKey);
      bank = widget.store.readRecords(ObjectiveQuiz.questionsKey);
      attempts = widget.store.readRecords(ObjectiveQuiz.attemptsKey);
      ExtendedBackupValidation.validate(ObjectiveQuiz.questionsKey, bank);
      ExtendedBackupValidation.validate(ObjectiveQuiz.attemptsKey, attempts);
      loadError = null;
    } catch (_) {
      bank = [];
      attempts = [];
      loadError =
          'بيانات بنك الأسئلة أو سجل النتائج غير قابلة للقراءة. لن نكتب فوقها.';
    }
    // Without a readable graph the track picker shows only "بلا مسار"; the quiz itself still works.
    try {
      trackNodes = widget.store.readRecords(LearningGraph.key);
    } catch (_) {
      trackNodes = [];
    }
  }

  Future<void> _saveBank(List<Map<String, dynamic>> next) async {
    if (saving || loadError != null) return;
    setState(() => saving = true);
    try {
      await widget.store.writeRecordsBatch({ObjectiveQuiz.questionsKey: next},
          expectedRaw: {ObjectiveQuiz.questionsKey: _questionsRaw});
      if (mounted) {
        setState(() {
          bank = next;
          _questionsRaw = widget.store.read(ObjectiveQuiz.questionsKey);
        });
      }
    } catch (e) {
      if (mounted) _message('تعذر حفظ السؤال: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void _message(String value) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(value)));

  Future<void> _editQuestion([Map<String, dynamic>? original]) async {
    final prompt =
        TextEditingController(text: original?['prompt']?.toString() ?? '');
    final subject =
        TextEditingController(text: original?['subject']?.toString() ?? '');
    final explanation =
        TextEditingController(text: original?['explanation']?.toString() ?? '');
    final oldOptions = original?['options'] as List? ?? const [];
    final options = List.generate(
        4,
        (i) => TextEditingController(
            text: i < oldOptions.length ? oldOptions[i].toString() : ''));
    var correctIndex =
        original?['correctIndex'] is int ? original!['correctIndex'] as int : 0;
    var difficulty =
        original == null ? 0 : QuizPractice.difficultyOf(original) ?? 0;
    String? validation;
    // Only currently published and visible skills can be linked to new
    // questions. Existing questions remain usable as unlinked quizzes.
    final skillNodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
    final activeSkills = skillNodes
        .where((node) =>
            node['type'] == 'skill' &&
            AcademyCurriculum.isVisible(node['id'].toString(), skillNodes))
        .toList();
    String selectedSkill = original?['skillId']?.toString() ?? '';
    final oldLinkUnavailable = selectedSkill.isNotEmpty &&
        !activeSkills.any((node) => node['id'] == selectedSkill);
    try {
      final proposed = await horizonShowDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => DiscardChangesGuard(
            controllers: [prompt, subject, explanation],
            child: StatefulBuilder(
                builder: (dialogContext, update) => AlertDialog(
                      title: Text(original == null
                          ? 'إنشاء سؤال موضوعي'
                          : 'تعديل السؤال'),
                      content: SizedBox(
                          width: 540,
                          child: SingleChildScrollView(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.long)
                                    ],
                                    controller: prompt,
                                    maxLines: 2,
                                    decoration: const InputDecoration(
                                        labelText: 'نص السؤال *')),
                                const SizedBox(height: 8),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: subject,
                                    decoration: const InputDecoration(
                                        labelText: 'المادة أو المجال')),
                                const SizedBox(height: 8),
                                AcademySelectField<String>(
                                  label: 'مهارة المنهج المرتبطة (اختياري)',
                                  icon: Icons.school_outlined,
                                  helperText:
                                      'تُستخدم نتائج أسئلة المهارة لفتح التدريب المحلي فقط',
                                  value: selectedSkill,
                                  options: {
                                    '': 'سؤال عام — دون مهارة مرتبطة',
                                    if (oldLinkUnavailable)
                                      selectedSkill:
                                          'ارتباط قديم غير متاح: $selectedSkill',
                                    for (final skill in activeSkills)
                                      skill['id'].toString():
                                          skill['title'].toString(),
                                  },
                                  onChanged: (value) =>
                                      update(() => selectedSkill = value ?? ''),
                                ),
                                const SizedBox(height: 8),
                                for (var i = 0; i < 4; i++)
                                  Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 4),
                                      child: TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: options[i],
                                          decoration: InputDecoration(
                                              labelText: 'الاختيار ${i + 1} *',
                                              prefixIcon: i == correctIndex
                                                  ? const Icon(Icons
                                                      .check_circle_outline)
                                                  : const Icon(
                                                      Icons.circle_outlined)))),
                                AcademySelectField<int>(
                                    label: 'رقم الإجابة الصحيحة',
                                    icon: Icons.verified_outlined,
                                    value: correctIndex,
                                    options: {
                                      for (var i = 0; i < 4; i++)
                                        i: 'الاختيار ${i + 1}'
                                    },
                                    onChanged: (v) =>
                                        update(() => correctIndex = v ?? 0)),
                                AcademySelectField<int>(
                                    label: 'مستوى الصعوبة',
                                    icon: Icons.signal_cellular_alt_outlined,
                                    value: difficulty,
                                    options: {
                                      0: 'غير محدد',
                                      for (final e
                                          in QuizPractice.levels.entries)
                                        e.key: e.value
                                    },
                                    onChanged: (v) =>
                                        update(() => difficulty = v ?? 0)),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.long)
                                    ],
                                    controller: explanation,
                                    maxLines: 2,
                                    decoration: const InputDecoration(
                                        labelText: 'تفسير الإجابة (اختياري)')),
                                if (validation != null)
                                  Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: Text(validation!,
                                          style: TextStyle(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .error))),
                              ]))),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            child: const Text('إلغاء')),
                        FilledButton(
                            onPressed: () {
                              final candidate = <String, dynamic>{
                                'id': original?['id'] ??
                                    'q_${DateTime.now().microsecondsSinceEpoch}',
                                'prompt': prompt.text.trim(),
                                'subject': subject.text.trim(),
                                'skillId': selectedSkill,
                                'options':
                                    options.map((o) => o.text.trim()).toList(),
                                'correctIndex': correctIndex,
                                'explanation': explanation.text.trim(),
                                if (difficulty != 0) 'difficulty': difficulty,
                                'archived': original?['archived'] == true,
                                'updatedAt': DateTime.now().toIso8601String(),
                              };
                              final issue = ObjectiveQuiz.validate(candidate);
                              if (issue != null) {
                                update(() => validation = issue);
                                return;
                              }
                              Navigator.pop(dialogContext, candidate);
                            },
                            child: const Text('حفظ السؤال')),
                      ],
                    ))),
      );
      if (proposed == null || !mounted) return;
      final next = bank.map((e) => Map<String, dynamic>.from(e)).toList();
      final index = next.indexWhere((e) => e['id'] == proposed['id']);
      if (index < 0) {
        next.insert(0, proposed);
      } else {
        next[index] = proposed;
      }
      await _saveBank(next);
    } finally {
      prompt.dispose();
      subject.dispose();
      explanation.dispose();
      for (final controller in options) {
        controller.dispose();
      }
    }
  }

  Future<void> _archive(Map<String, dynamic> question) async {
    final archived = question['archived'] == true;
    final approved = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(archived ? 'استعادة السؤال؟' : 'أرشفة السؤال؟'),
                content: const Text(
                    'سيُحتفظ بالسؤال في الجهاز ولن تُحذف نتائج المحاولات السابقة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(archived ? 'استعادة' : 'أرشفة'))
                ]));
    if (approved != true || !mounted) return;
    await _saveBank([
      for (final q in bank)
        q['id'] == question['id']
            ? {
                ...q,
                'archived': !archived,
                'updatedAt': DateTime.now().toIso8601String()
              }
            : q
    ]);
  }

  /// Starts an attempt. Without arguments it is the full test; practice
  /// modes narrow the same validated pool (ids, subject, level, random count).
  void _start(
      {Set<String>? onlyIds,
      String? subject,
      int? level,
      int? randomCount,
      String? mode}) {
    try {
      final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final problems = AcademyCurriculum.validateNodes(nodes);
      if (problems.isNotEmpty) throw FormatException(problems.first);
      final byId = {for (final n in nodes) n['id'].toString(): n};
      final valid = <Map<String, dynamic>>[];
      final ids = <String>{};
      for (final question in bank) {
        if (widget.initialSkillId != null &&
            question['skillId'] != widget.initialSkillId) {
          continue;
        }
        if (question['archived'] == true ||
            ObjectiveQuiz.validate(question) != null) {
          continue;
        }
        if (onlyIds != null && !onlyIds.contains(question['id'])) continue;
        if (QuizPractice.filter([question], subject: subject, difficulty: level)
            .isEmpty) {
          continue;
        }
        if (!ids.add(question['id'].toString())) {
          throw const FormatException('بنك الأسئلة يحتوي معرّفات متكررة');
        }
        if (valid.length >= 2000) {
          throw const FormatException('أقصى عدد أسئلة في المحاولة 2000');
        }
        final copy = Map<String, dynamic>.from(question);
        final skillId = copy['skillId']?.toString() ?? '';
        if (skillId.isNotEmpty) {
          final skill = byId[skillId];
          if (skill == null ||
              skill['type'] != 'skill' ||
              !AcademyCurriculum.isVisible(skillId, nodes)) {
            throw StateError(
                'السؤال المرتبط بمهارة غير منشورة: ${question['id']}');
          }
          if (DateTime.tryParse(copy['updatedAt']?.toString() ?? '') == null ||
              DateTime.tryParse(skill['updatedAt']?.toString() ?? '') == null) {
            throw StateError('حدّث السؤال المرتبط بمهارة قبل الاختبار');
          }
          copy['skillVersion'] = skill['updatedAt'];
        }
        valid.add(copy);
      }
      if (valid.isEmpty) {
        _message(mode == null
            ? 'أضف سؤالاً صالحاً أولاً إلى بنك الأسئلة'
            : 'لا توجد أسئلة نشطة مطابقة لهذا التدريب');
        return;
      }
      final picked = randomCount == null
          ? valid
          : QuizPractice.pickRandom(valid,
              count: randomCount, random: widget.random ?? Random());
      if (widget.initialSkillId != null && valid.length < 3) {
        _message('الاختبار المخصص يحتاج ثلاثة أسئلة مرتبطة بالمهارة على الأقل');
        return;
      }
      _curriculumRaw = widget.store.read(AcademyCurriculum.nodesKey);
      setState(() {
        quiz = picked;
        _runningMode = mode;
        selections = List<int?>.filled(picked.length, null);
        position = 0;
        result = null;
        takingQuiz = true;
      });
    } catch (e) {
      _message('تعذر بدء الاختبار دون تغيير البيانات: ${describeError(e)}');
    }
  }

  Future<void> _finish() async {
    if (saving || selections.any((e) => e == null)) {
      _message('أجب عن جميع الأسئلة قبل اعتماد النتيجة');
      return;
    }
    final attempt = ObjectiveQuiz.grade(
        questions: quiz,
        answers: selections.cast<int>(),
        completedAt: DateTime.now(),
        trackId: trackId);
    if (_runningMode != null) attempt['practice'] = _runningMode;
    setState(() => saving = true);
    try {
      await widget.store.writeRecordsBatch({
        ObjectiveQuiz.attemptsKey: [attempt, ...attempts]
      }, expectedRaw: {
        ObjectiveQuiz.attemptsKey: _attemptsRaw,
        ObjectiveQuiz.questionsKey: _questionsRaw,
        AcademyCurriculum.nodesKey: _curriculumRaw,
      });
      if (mounted) {
        setState(() {
          attempts = [attempt, ...attempts];
          _attemptsRaw = widget.store.read(ObjectiveQuiz.attemptsKey);
          result = attempt;
          takingQuiz = false;
        });
      }
    } catch (e) {
      if (mounted) {
        _message('لم تُحفظ النتيجة، حاول مجدداً: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String? get _practiceTitle => switch (widget.practice) {
        QuizPracticeMode.random => 'الأسئلة العشوائية',
        QuizPracticeMode.difficulty => 'مستويات الصعوبة',
        QuizPracticeMode.mistakes => 'تحليل الأخطاء',
        QuizPracticeMode.retry => 'إعادة المحاولة',
        null => null,
      };

  Widget _tallyRow(String label, PracticeTally t, IconData icon) =>
      HorizonListRow(
          leading: Icon(icon),
          title: Text(label),
          subtitle: Text('صحيح ${t.correct} من ${t.answered} • خطأ ${t.wrong}'),
          trailing: Text(t.percent == null ? '—' : '${t.percent}٪'));

  List<Widget> _practicePanel(ThemeData theme) {
    final pool = QuizPractice.active(bank);
    switch (widget.practice!) {
      case QuizPracticeMode.random:
        final subjects = QuizPractice.subjects(bank);
        final matching =
            QuizPractice.filter(pool, subject: _subject, difficulty: _level)
                .length;
        return [
          Text('اختبار عشوائي من بنك الأسئلة',
              style: theme.textTheme.titleLarge),
          const Text(
              'تُسحب الأسئلة عشوائيًا وبترتيب عشوائي من الأسئلة النشطة، وتُصحَّح وتُحفظ كأي محاولة.'),
          const SizedBox(height: 8),
          AcademySelectField<int>(
              label: 'عدد الأسئلة',
              icon: Icons.format_list_numbered,
              value: _randomCount,
              options: const {5: '5', 10: '10', 20: '20', 50: '50'},
              onChanged: (v) => setState(() => _randomCount = v ?? 10)),
          AcademySelectField<String>(
              label: 'المادة',
              icon: Icons.category_outlined,
              value: _subject ?? '',
              options: {'': 'كل المواد', for (final s in subjects) s: s},
              onChanged: (v) =>
                  setState(() => _subject = (v ?? '').isEmpty ? null : v)),
          AcademySelectField<int>(
              label: 'مستوى الصعوبة',
              icon: Icons.signal_cellular_alt_outlined,
              value: _level ?? -1,
              options: {
                -1: 'كل المستويات',
                0: 'غير محدد',
                for (final e in QuizPractice.levels.entries) e.key: e.value
              },
              onChanged: (v) =>
                  setState(() => _level = v == null || v < 0 ? null : v)),
          const SizedBox(height: 8),
          FilledButton.icon(
              onPressed: matching == 0
                  ? null
                  : () => _start(
                      subject: _subject,
                      level: _level,
                      randomCount: _randomCount,
                      mode: 'random'),
              icon: const Icon(Icons.shuffle),
              label: Text(
                  'ابدأ اختبارًا عشوائيًا (${matching < _randomCount ? matching : _randomCount} من $matching)')),
          const Divider(height: 28),
        ];
      case QuizPracticeMode.difficulty:
        final counts = QuizPractice.levelCounts(bank);
        final report = QuizPractice.analyse(attempts, bank);
        return [
          Text('التدريب حسب مستوى الصعوبة', style: theme.textTheme.titleLarge),
          const Text(
              'يُحدَّد مستوى كل سؤال من محرر بنك الأسئلة. الدقة محسوبة من المحاولات المحفوظة.'),
          const SizedBox(height: 8),
          for (final level in [
            QuizPractice.easy,
            QuizPractice.medium,
            QuizPractice.hard,
            0
          ])
            HorizonListRow(
                leading: const Icon(Icons.signal_cellular_alt_outlined),
                title: Text(
                    '${QuizPractice.levelLabel(level)} — ${counts[level]} سؤال نشط'),
                subtitle: Text(report.byDifficulty[level] == null
                    ? 'لا توجد إجابات مسجلة بعد'
                    : 'الدقة ${report.byDifficulty[level]!.percent}٪ في ${report.byDifficulty[level]!.answered} إجابة'),
                trailing: FilledButton.tonal(
                    onPressed: counts[level] == 0
                        ? null
                        : () => _start(level: level, mode: 'difficulty'),
                    child: const Text('ابدأ'))),
          const Divider(height: 28),
        ];
      case QuizPracticeMode.mistakes:
        final report = QuizPractice.analyse(attempts, bank);
        final again =
            QuizPractice.retrySet(attempts, bank, RetryScope.stillWrong);
        return [
          Text('تحليل الأخطاء', style: theme.textTheme.titleLarge),
          HorizonFlow(spacing: 8, runSpacing: 6, children: [
            HorizonInfoChip(
                label: Text('محاولات محللة: ${report.attemptsAnalysed}')),
            HorizonInfoChip(
                label: Text('أسئلة أُخطئ فيها: ${report.questions.length}')),
            HorizonInfoChip(label: Text('ما زالت خاطئة: ${again.length}')),
          ]),
          if (report.legacyAttempts > 0)
            Text(
                '${report.legacyAttempts} محاولة قديمة بلا دليل لكل سؤال: احتُسبت أخطاؤها فقط.'),
          const SizedBox(height: 8),
          FilledButton.icon(
              onPressed: again.isEmpty
                  ? null
                  : () => _start(onlyIds: again, mode: 'retry'),
              icon: const Icon(Icons.replay),
              label: Text(
                  'تدرّب على الأسئلة التي ما زالت خاطئة (${again.length})')),
          if (report.attemptsAnalysed == 0)
            const HorizonListRow(
                title: Text('لا توجد محاولات بعد'),
                subtitle: Text('أدِّ اختبارًا أولًا ليظهر تحليل أخطائك هنا.')),
          if (report.bySubject.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('الدقة حسب المادة', style: theme.textTheme.titleMedium),
            for (final e in report.bySubject.entries.toList()
              ..sort((a, b) =>
                  (a.value.percent ?? 0).compareTo(b.value.percent ?? 0)))
              _tallyRow(e.key, e.value, Icons.category_outlined),
          ],
          if (report.byDifficulty.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('الدقة حسب الصعوبة', style: theme.textTheme.titleMedium),
            for (final e
                in report.byDifficulty.entries.toList()
                  ..sort((a, b) => a.key.compareTo(b.key)))
              _tallyRow(QuizPractice.levelLabel(e.key), e.value,
                  Icons.signal_cellular_alt_outlined),
          ],
          if (report.questions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('الأسئلة الأكثر خطأ', style: theme.textTheme.titleMedium),
            for (final h in report.questions.take(30))
              HorizonListRow(
                  leading: Icon(h.lastCorrect == false
                      ? Icons.error_outline
                      : Icons.check_circle_outline),
                  title: Text(h.prompt.isEmpty ? h.questionId : h.prompt),
                  subtitle: Text([
                    'أخطأت ${h.tally.wrong} من ${h.tally.answered}',
                    if (h.subject.isNotEmpty) h.subject,
                    h.lastCorrect == false
                        ? 'آخر إجابة خاطئة'
                        : 'صُحّحت لاحقًا',
                    if (h.correctAnswer.isNotEmpty)
                      'الصحيح: ${h.correctAnswer}',
                  ].join(' • '))),
          ],
          const Divider(height: 28),
        ];
      case QuizPracticeMode.retry:
        final last =
            QuizPractice.retrySet(attempts, bank, RetryScope.lastAttempt);
        final still =
            QuizPractice.retrySet(attempts, bank, RetryScope.stillWrong);
        return [
          Text('إعادة المحاولة', style: theme.textTheme.titleLarge),
          const Text(
              'أعد الأسئلة التي أخطأت فيها. كل إعادة محاولة جديدة تُصحَّح وتُحفظ ولا تُعدّل المحاولات السابقة.'),
          const SizedBox(height: 8),
          HorizonListRow(
              leading: const Icon(Icons.history),
              title: Text('أخطاء آخر محاولة (${last.length})'),
              trailing: FilledButton.tonal(
                  onPressed: last.isEmpty
                      ? null
                      : () => _start(onlyIds: last, mode: 'retry_last'),
                  child: const Text('ابدأ'))),
          HorizonListRow(
              leading: const Icon(Icons.replay),
              title: Text('كل ما زالت آخر إجابة عنه خاطئة (${still.length})'),
              trailing: FilledButton.tonal(
                  onPressed: still.isEmpty
                      ? null
                      : () => _start(onlyIds: still, mode: 'retry'),
                  child: const Text('ابدأ'))),
          if (last.isEmpty && still.isEmpty)
            const HorizonListRow(
                title: Text('لا توجد أسئلة لإعادتها'),
                subtitle: Text(
                    'تظهر هنا الأسئلة التي أخطأت فيها في المحاولات المحفوظة.')),
          const Divider(height: 28),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = bank
        .where((q) =>
            q['archived'] != true &&
            (widget.initialSkillId == null ||
                q['skillId'] == widget.initialSkillId))
        .length;
    return Scaffold(
      appBar: AcademyAppBar(
          title: Text(_practiceTitle ?? 'الاختبارات الموضوعية'),
          bottom: const HorizonAppBarAccent(),
          actions: [
            IconButton(
                tooltip: 'بنك الأسئلة',
                icon: const Icon(Icons.list_alt_outlined),
                onPressed: () => setState(() {
                      showBank = true;
                      takingQuiz = false;
                      result = null;
                    })),
            IconButton(
                tooltip: 'الاختبارات والنتائج',
                icon: const Icon(Icons.quiz_outlined),
                onPressed: () => setState(() {
                      showBank = false;
                      takingQuiz = false;
                      result = null;
                    })),
          ]),
      floatingActionButton: autoHideFab(showBank && loadError == null
          ? FloatingActionButton.extended(
              onPressed: saving ? null : () => _editQuestion(),
              icon: const Icon(Icons.add),
              label: const Text('سؤال جديد'))
          : null),
      body: HorizonListView
          .children(padding: const EdgeInsets.all(18), children: [
        const HorizonHero(
            title: 'الاختبارات الموضوعية',
            subtitle: 'تقييم حقيقي بتصحيح آلي',
            icon: Icons.quiz_rounded),
        ListTile(
            leading: const Icon(Icons.assignment_outlined),
            title: const Text('الاختبارات المؤسسية'),
            subtitle: const Text(
                'أداء الاختبار ومتابعة التصحيح والنتائج الرسمية والاعتراضات'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const AcademyExamDeskScreen()))),
        const SizedBox(height: 14),
        if (loadError == null) ...[
          DashboardVisualScope(
              store: widget.store,
              scope: 'quiz',
              title: 'عرض لوحة الاختبارات',
              builder: (context, options) => options.showCharts
                  ? PremiumQuizAnalytics(
                      questionCount: active,
                      attempts: attempts,
                      recent: options.recent,
                      compact: options.compact,
                      onAttemptSelected: (attempt) => setState(() {
                            showBank = false;
                            takingQuiz = false;
                            result = attempt;
                          }))
                  : const Padding(
                      padding: EdgeInsets.all(10),
                      child: Text(
                          'المخططات مخفية حسب إعداد العرض؛ النتائج محفوظة.'))),
          const SizedBox(height: 14),
        ],
        HorizonPanel(
            padding: EdgeInsets.zero,
            variant: HorizonPanelVariant.filled,
            child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                          'اختبار اختيار من متعدد؛ النتيجة مبنية على الإجابات الصحيحة المحددة من منشئ السؤال، وليست تقييماً ذاتياً.'),
                      const SizedBox(height: 5),
                      const Text(
                          'يمكن ربط السؤال بمهارة منشورة. اجتياز 3 أسئلة فريدة على الأقل بنسبة 80٪ في محاولة واحدة '
                          'يستوفي شرط التدريب المحلي المرتبط بالمهارة، ولا يمنح شهادة أو صلاحية مؤسسية.'),
                      const SizedBox(height: 8),
                      HorizonFlow(spacing: 8, children: [
                        HorizonInfoChip(label: Text('الأسئلة النشطة: $active')),
                        HorizonInfoChip(
                            label:
                                Text('المحاولات المحفوظة: ${attempts.length}')),
                      ]),
                    ]))),
        if (loadError != null)
          HorizonPanel(
              padding: EdgeInsets.zero,
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(loadError!,
                      style: TextStyle(color: theme.colorScheme.error)))),
        if (loadError == null && showBank) ...[
          Text('بنك الأسئلة القابل للإدارة', style: theme.textTheme.titleLarge),
          if (bank.isEmpty)
            const HorizonListRow(
                title: Text('لا توجد أسئلة بعد'),
                subtitle:
                    Text('اضغط «سؤال جديد» وأدخل أربعة خيارات وإجابة صحيحة.')),
          for (final q in bank)
            HorizonListRow(
                leading: Icon(q['archived'] == true
                    ? Icons.inventory_2_outlined
                    : Icons.quiz_outlined),
                title: Text(q['prompt']?.toString() ?? 'سؤال'),
                subtitle: Text(
                    '${q['subject'] ?? 'غير مصنف'} • ${q['archived'] == true ? 'مؤرشف' : 'نشط'}'
                    '${(q['skillId']?.toString() ?? '').isNotEmpty ? ' • مرتبط بمهارة' : ''}'),
                onTap: saving ? null : () => _editQuestion(q),
                trailing: IconButton(
                    tooltip: q['archived'] == true ? 'استعادة' : 'أرشفة',
                    icon: Icon(q['archived'] == true
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined),
                    onPressed: saving ? null : () => _archive(q))),
        ],
        if (loadError == null &&
            !showBank &&
            !takingQuiz &&
            result == null) ...[
          const SizedBox(height: 12),
          if (widget.practice != null) ..._practicePanel(theme),
          if (widget.initialSkillId != null)
            HorizonPanel(
                padding: EdgeInsets.zero,
                variant: HorizonPanelVariant.outlined,
                child: HorizonListRow(
                    leading: const Icon(Icons.workspace_premium_outlined),
                    title: const Text('تقييم مهارة مرتبطة بالمنهج'),
                    subtitle: Text('الأسئلة النشطة لهذه المهارة: $active. '
                        'يلزم ثلاثة أسئلة مميزة على الأقل، و80٪ من الإجابات الصحيحة في محاولة واحدة.'))),
          TrackPicker(
              nodes: trackNodes,
              value: trackId,
              onChanged: (v) => setState(() => trackId = v)),
          const SizedBox(height: 10),
          FilledButton.icon(
              onPressed:
                  active == 0 || (widget.initialSkillId != null && active < 3)
                      ? null
                      : _start,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('بدء اختبار جديد')),
          if (active == 0)
            const HorizonListRow(
                title: Text('لا توجد أسئلة نشطة'),
                subtitle: Text('أنشئ أسئلة من تبويب بنك الأسئلة أولاً.')),
          Text('المحاولات السابقة', style: theme.textTheme.titleLarge),
          for (final item in attempts.take(40))
            HorizonListRow(
                leading: const Icon(Icons.fact_check_outlined),
                title: Text(
                    '${item['percent']}٪ — ${item['correct']}/${item['total']}'),
                subtitle: Text(item['completedAt']?.toString() ?? ''),
                onTap: () => setState(() => result = item)),
        ],
        if (takingQuiz) ...[
          const SizedBox(height: 10),
          LinearProgressIndicator(value: (position + 1) / quiz.length),
          const SizedBox(height: 12),
          Text('السؤال ${position + 1} من ${quiz.length}',
              style: theme.textTheme.titleLarge),
          Text(quiz[position]['prompt'].toString(),
              style: theme.textTheme.headlineSmall),
          const SizedBox(height: 10),
          for (var i = 0; i < 4; i++)
            HorizonListRow(
                title: Text((quiz[position]['options'] as List)[i].toString()),
                leading: Icon(selections[position] == i
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked),
                onTap: () => setState(() => selections[position] = i)),
          const SizedBox(height: 12),
          HorizonFlow(spacing: 12, children: [
            OutlinedButton(
                onPressed:
                    position == 0 ? null : () => setState(() => position--),
                child: const Text('السابق')),
            if (position < quiz.length - 1)
              FilledButton(
                  onPressed: selections[position] == null
                      ? null
                      : () => setState(() => position++),
                  child: const Text('التالي')),
            if (position == quiz.length - 1)
              FilledButton(
                  onPressed: saving ? null : _finish,
                  child: const Text('تصحيح وحفظ النتيجة')),
            TextButton(
                onPressed: () => setState(() => takingQuiz = false),
                child: const Text('إلغاء المحاولة دون حفظ')),
          ]),
        ],
        if (result != null && !showBank) ...[
          Text('نتيجة الاختبار المصحّح', style: theme.textTheme.headlineSmall),
          Text(
              '${result!['percent']}٪ — ${result!['correct']} من ${result!['total']}'),
          const SizedBox(height: 8),
          for (final miss in (result!['missed'] as List))
            HorizonListRow(
                leading: const Icon(Icons.info_outline),
                title: Text((miss as Map)['question'].toString()),
                subtitle: Text(
                    'الصحيح: ${miss['correctAnswer']}\n${miss['explanation'] ?? ''}')),
          const SizedBox(height: 12),
          FilledButton(
              onPressed: () => setState(() => result = null),
              child: const Text('العودة إلى سجل الاختبارات')),
        ],
      ]),
    );
  }
}
