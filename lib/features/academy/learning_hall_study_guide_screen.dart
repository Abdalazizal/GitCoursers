import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import 'package:flutter/material.dart';

import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/audio_listening.dart';
import '../../core/academy/learning_hall_overview.dart';
import '../../core/academy/learning_hall_study_guide.dart';
import '../../core/academy/learning_hall_self_check.dart';
import '../../core/academy/learning_hall_video_observation.dart';
import '../../core/academy/learning_hall_pdf_notes.dart';
import '../../core/academy/lesson_attachments.dart';
import '../../core/academy/lesson_reading.dart';
import '../../core/academy/offline_study_packs.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/storage/local_store.dart';
import 'lesson_reading_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Local curriculum-backed planning + source search, not a cloud AI service.
/// No unofficial session records are ever promoted to official grades.
class LearningHallStudyGuideScreen extends StatefulWidget {
  const LearningHallStudyGuideScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<LearningHallStudyGuideScreen> createState() => _GuideState();
}

class _GuideState extends State<LearningHallStudyGuideScreen> {
  final _seconds = TextEditingController(text: '1800');
  final _query = TextEditingController();
  String _message = '';
  List<StudySuggestion> _plan = [];
  List<StudyExcerpt> _sources = [];
  @override
  void dispose() {
    _seconds.dispose();
    _query.dispose();
    super.dispose();
  }

  LearningHallSnapshot _build() => LearningHallOverview.build(
        nodes: widget.store.readRecords(AcademyCurriculum.nodesKey),
        links: widget.store.readRecords(AcademyCurriculum.linksKey),
        progress: widget.store.readRecords(LessonProgress.key),
        readings: widget.store.readRecords(LessonReading.key),
        videoObservations:
            widget.store.readRecords(LearningHallVideoObservation.key),
        audio: widget.store.readRecords(AudioListening.storageKey),
        attachments: widget.store.readRecords(LessonAttachments.key),
        offlinePacks: widget.store.readRecords(OfflineStudyPacks.key),
        pdfNotes: widget.store.readRecords(LearningHallPdfNotes.key),
        questions: widget.store.readRecords(ObjectiveQuiz.questionsKey),
        attempts: widget.store.readRecords(ObjectiveQuiz.attemptsKey),
      );
  Future<void> _rate(StudySuggestion item, String rating) async {
    try {
      final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final matching = nodes
          .where((n) => n['id'] == item.lessonId && n['type'] == 'lesson')
          .toList();
      if (matching.length != 1 || matching.first['status'] != 'published') {
        throw StateError('نسخة الدرس لم تعد منشورة');
      }
      final version = matching.first['updatedAt']?.toString() ?? '';
      final previous = widget.store.readRecords(LearningHallSelfCheck.key);
      final next = LearningHallSelfCheck.setRating(
          current: previous,
          lessonId: item.lessonId,
          sourceVersion: version,
          confidence: rating);
      await widget.store.writeRecords(LearningHallSelfCheck.key, next);
      if (mounted) {
        _calculate();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'حُفظ تقييمك الشخصي على الجهاز؛ ليس علامة أو إتقانًا رسميًا.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'تعذر حفظ التقييم: ${describeError(e)}');
      }
    }
  }

  void _calculate() {
    try {
      final seconds = int.parse(_seconds.text.trim());
      final own = widget.store.readRecords(LearningHallSelfCheck.key);
      final problems = LearningHallSelfCheck.validate(own);
      if (problems.isNotEmpty) throw FormatException(problems.first);
      final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final versions = {
        for (final n in nodes) n['id'].toString(): n['updatedAt']?.toString()
      };
      final ratings = <String, String>{
        for (final r in own)
          if (versions[r['id']] == r['sourceVersion'])
            r['id'] as String: r['confidence'] as String,
      };
      final plan = LearningHallStudyGuide.recommend(_build(),
          budgetSeconds: seconds, selfRatings: ratings);
      setState(() {
        _plan = plan;
        _message = plan.isEmpty
            ? 'لا توجد دروس متاحة محليًا؛ تحقق من المتطلبات.'
            : 'هذه خطة شخصية استرشادية وليست تكليفًا مؤسسيًا.';
      });
    } catch (e) {
      setState(() => _message = 'تعذر حساب الخطة: ${describeError(e)}');
    }
  }

  void _search() {
    try {
      final result = LearningHallStudyGuide.search(
          nodes: widget.store.readRecords(AcademyCurriculum.nodesKey),
          query: _query.text);
      setState(() {
        _sources = result;
        _message = result.isEmpty
            ? 'لم أجد نصًا مطابقًا في الدروس المحلية المنشورة.'
            : 'النتائج اقتباسات من المصدر المحلي وليست إجابة مولّدة أو شرحًا آليًا.';
      });
    } catch (e) {
      setState(() => _message = 'تعذر البحث: ${describeError(e)}');
    }
  }

  void _read(String id) => Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => LessonReadingScreen(store: widget.store, lessonId: id)));
  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(
            title: const Text('المسار المخصص والبحث في مصدر الدرس')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text(
              'خطة دراسة قابلة للتعديل بالثواني، تعتمد على الدروس المنشورة '
              'والتقدم المحفوظ محليًا. فتح الدروس المؤسسية النهائي يخضع للخادم.'),
          const SizedBox(height: 12),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: _seconds,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'ميزانية الدراسة بالثواني (1–86400)',
                  border: OutlineInputBorder())),
          const SizedBox(height: 8),
          FilledButton.icon(
              onPressed: _calculate,
              icon: const Icon(Icons.route_outlined),
              label: const Text('تكوين مساري الدراسي الآن')),
          if (_message.isNotEmpty)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_message)),
          for (final item in _plan)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(children: [
                      ListTile(
                          leading: const Icon(Icons.auto_stories),
                          title: Text(item.title),
                          subtitle:
                              Text('${item.seconds} ثانية • ${item.reason}'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => _read(item.lessonId)),
                      HorizonFlow(spacing: 6, runSpacing: 5, children: [
                        OutlinedButton(
                            onPressed: () => _rate(item, 'needs_review'),
                            child: const Text('أحتاج مراجعة')),
                        OutlinedButton(
                            onPressed: () => _rate(item, 'practicing'),
                            child: const Text('أتدرب الآن')),
                        OutlinedButton(
                            onPressed: () => _rate(item, 'confident'),
                            child: const Text('فهمت المخرج')),
                      ]),
                    ]))),
          const Divider(height: 36),
          Text('استرجاع الفقرات من مصادر الدروس',
              style: Theme.of(context).textTheme.titleMedium),
          const Text(
              'هذا بحث نصي موثّق بالدرس ورقم الفقرة، وليس مساعد ذكاء اصطناعي متصلًا بخدمة خارجية.'),
          const SizedBox(height: 8),
          TextField(
              controller: _query,
              maxLength: 180,
              decoration: const InputDecoration(
                  labelText: 'ابحث عن مصطلح أو سؤال دراسي',
                  border: OutlineInputBorder())),
          FilledButton.tonalIcon(
              onPressed: _search,
              icon: const Icon(Icons.manage_search),
              label: const Text('البحث في المحتوى المحلي')),
          for (final source in _sources)
            Card(
                child: ListTile(
                    title: Text(
                        '${source.lessonTitle} • الفقرة ${source.paragraph}'),
                    subtitle: SelectableText(source.quote),
                    trailing: const Icon(Icons.open_in_new),
                    onTap: () => _read(source.lessonId))),
        ]),
      );
}
