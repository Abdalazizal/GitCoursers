import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/learning/assessment_engine.dart';
import '../../core/storage/local_store.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/learning/learning_graph.dart';
import '../assessments/track_picker.dart';

class AssessmentScreen extends StatefulWidget {
  const AssessmentScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<AssessmentScreen> createState() => _AssessmentScreenState();
}

class _AssessmentScreenState extends State<AssessmentScreen> {
  late final List<Map<String, dynamic>> questions;
  late final List<Map<String, dynamic>> history;
  List<Map<String, dynamic>> trackNodes = [];
  String trackId = '';
  int position = 0;
  bool revealed = false;
  bool finished = false;
  bool saving = false;
  final List<bool> answers = [];
  Map<String, dynamic>? latest;
  String? error;

  @override
  void initState() {
    super.initState();
    try {
      questions = widget.store
          .readRecords('stage3_questions')
          .where((q) =>
              (q['field0']?.toString().trim().isNotEmpty ?? false) &&
              (q['field1']?.toString().trim().isNotEmpty ?? false))
          .toList();
      history = widget.store.readRecords(AssessmentEngine.historyKey);
    } catch (_) {
      questions = [];
      history = [];
      error = 'تعذرت قراءة بيانات التقييم. لن تُستبدل البيانات القديمة.';
    }
    // Without a readable graph the track picker shows only "بلا مسار"; the assessment itself still works.
    try {
      trackNodes = widget.store.readRecords(LearningGraph.key);
    } catch (_) {
      trackNodes = [];
    }
  }

  Future<void> _answer(bool recalled) async {
    if (saving) return;
    answers.add(recalled);
    if (answers.length < questions.length) {
      setState(() {
        position++;
        revealed = false;
      });
      return;
    }
    final result = AssessmentEngine.result(
        questions: questions,
        recalled: answers,
        completedAt: DateTime.now(),
        trackId: trackId);
    setState(() {
      saving = true;
    });
    try {
      await widget.store
          .writeRecords(AssessmentEngine.historyKey, [result, ...history]);
      if (!mounted) return;
      setState(() {
        latest = result;
        history.insert(0, result);
        finished = true;
        saving = false;
      });
    } catch (_) {
      answers.removeLast();
      if (!mounted) return;
      setState(() {
        saving = false;
        error = 'تعذر حفظ النتيجة؛ حاول مجدداً.';
      });
    }
  }

  Widget _questionSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final item = questions[position];
    final explanation = item['field3']?.toString() ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
          borderRadius: AcademyDesignMetrics.scaled(context, 8),
          child: LinearProgressIndicator(
              value: (position + 1) / questions.length, minHeight: 8)),
      const SizedBox(height: 12),
      HorizonPanel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('السؤال ${position + 1} من ${questions.length}',
            style: theme.textTheme.labelLarge
                ?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(item['field0'].toString(),
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700, height: 1.5)),
      ])),
      const SizedBox(height: 14),
      if (!revealed)
        FilledButton.icon(
            onPressed: () => setState(() => revealed = true),
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('اكشف الإجابة بعد محاولة التذكر')),
      if (revealed) ...[
        HorizonPanel(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.menu_book_outlined, color: scheme.primary, size: 20),
            const SizedBox(width: 8),
            Text('الإجابة المرجعية',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800))
          ]),
          const SizedBox(height: 8),
          SelectableText(item['field1'].toString(),
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.6)),
          if (explanation.isNotEmpty) ...[
            const Divider(height: 24),
            Text('التفسير: $explanation', style: theme.textTheme.bodyMedium),
          ],
        ])),
        const SizedBox(height: 10),
        Text('قيّم تذكرك بنفسك؛ لا يتم التحقق من صحة إجابتك آلياً.',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        HorizonFlow(spacing: 10, runSpacing: 8, children: [
          OutlinedButton.icon(
              onPressed: saving ? null : () => _answer(false),
              icon: const Icon(Icons.replay_outlined),
              label: const Text('أحتاج إلى مراجعة')),
          FilledButton.icon(
              onPressed: saving ? null : () => _answer(true),
              icon: const Icon(Icons.check_rounded),
              label: const Text('تذكرت الإجابة')),
        ]),
      ],
    ]);
  }

  Widget _resultSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final result = latest!;
    final subjects = AssessmentEngine.reviewSubjects(result);
    final missed = (result['missed'] as List).cast<Map>();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const HorizonSectionHeader(
          title: 'نتيجة التقييم',
          icon: Icons.insights_outlined,
          subtitle: 'تقييم ذاتي من إجاباتك، وليس تصحيحاً آلياً'),
      Row(children: [
        Expanded(
            child: HorizonStatTile(
                label: 'النسبة',
                value: '${result['percent']}٪',
                icon: Icons.percent_rounded)),
        const SizedBox(width: 12),
        Expanded(
            child: HorizonStatTile(
                label: 'تذكّرت',
                value: '${result['correct']} / ${result['total']}',
                icon: Icons.task_alt_rounded)),
      ]),
      const SizedBox(height: 12),
      HorizonPanel(
          child: Row(children: [
        Icon(Icons.flag_outlined, color: scheme.tertiary),
        const SizedBox(width: 10),
        Expanded(
            child: Text(
                'مواد تحتاج مراجعة: ${subjects.isEmpty ? 'لا توجد' : subjects.join('، ')}',
                style: theme.textTheme.bodyMedium)),
      ])),
      const HorizonSectionHeader(
          title: 'الأسئلة التي تحتاج مراجعة', icon: Icons.replay_outlined),
      if (missed.isEmpty)
        const HorizonEmptyState(
            icon: Icons.celebration_outlined,
            title: 'لا توجد أسئلة تحتاج مراجعة'),
      for (final item in missed)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(item['question']?.toString() ?? '',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('المادة: ${item['subject']}',
                      style: theme.textTheme.bodySmall),
                  Text('الإجابة: ${item['answer']}',
                      style: theme.textTheme.bodySmall),
                ]))),
      const SizedBox(height: 8),
      FilledButton.tonalIcon(
          onPressed: () => setState(() {
                position = 0;
                answers.clear();
                revealed = false;
                finished = false;
                latest = null;
                error = null;
              }),
          icon: const Icon(Icons.restart_alt_rounded),
          label: const Text('إعادة التقييم')),
    ]);
  }

  Widget _historySection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      HorizonSectionHeader(
          title: 'سجل التقييمات المحفوظة',
          icon: Icons.history_rounded,
          subtitle: 'عدد المحاولات: ${history.length}'),
      if (history.isEmpty)
        const HorizonEmptyState(
            icon: Icons.history_toggle_off_outlined,
            title: 'لا توجد تقييمات محفوظة بعد'),
      for (final item in history.take(30))
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: HorizonPanel(
                onTap: () => setState(() {
                      latest = item;
                      finished = true;
                    }),
                child: Row(children: [
                  Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: .12),
                          borderRadius:
                              AcademyDesignMetrics.scaled(context, 14)),
                      child: Text('${item['percent']}٪',
                          style: theme.textTheme.labelLarge?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w800))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('${item['correct']} من ${item['total']} تذكّرت',
                            style: theme.textTheme.titleSmall),
                        Text(item['completedAt']?.toString() ?? '',
                            style: theme.textTheme.bodySmall),
                      ])),
                  Icon(Icons.chevron_left_rounded,
                      color: scheme.onSurfaceVariant),
                ]))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('التقييم وخطة المراجعة'),
            bottom: const HorizonAppBarAccent()),
        body: HorizonListView.children(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            children: [
              const HorizonHero(
                  title: 'التقييم الذاتي',
                  subtitle:
                      'تذكّر الإجابة أولاً، ثم قارنها بالمرجع. النتيجة تقييم ذاتي.',
                  icon: Icons.psychology_alt_outlined),
              const SizedBox(height: 16),
              if (error != null)
                HorizonPanel(
                    child: Row(children: [
                  Icon(Icons.error_outline,
                      color: Theme.of(context).colorScheme.error),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))),
                ])),
              if (questions.isEmpty)
                const HorizonEmptyState(
                    icon: Icons.quiz_outlined,
                    title: 'لا توجد أسئلة مكتملة في بنك الأسئلة',
                    body: 'أضف سؤالاً وإجابة صحيحة أولاً.'),
              if (questions.isNotEmpty && !finished) ...[
                TrackPicker(
                    nodes: trackNodes,
                    value: trackId,
                    onChanged: (v) => setState(() => trackId = v)),
                const SizedBox(height: 12),
                _questionSection(context),
              ],
              if (finished && latest != null) _resultSection(context),
              const SizedBox(height: 24),
              _historySection(context),
            ]));
  }
}
