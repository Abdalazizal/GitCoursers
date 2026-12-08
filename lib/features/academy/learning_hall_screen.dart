import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/audio_listening.dart';
import '../../core/academy/curriculum_learning_path.dart';
import '../../core/academy/learning_hall_overview.dart';
import '../../core/academy/learning_hall_video_observation.dart';
import '../../core/academy/learning_hall_pdf_notes.dart';
import '../../core/academy/lesson_attachments.dart';
import '../../core/academy/lesson_reading.dart';
import '../../core/academy/offline_study_packs.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/storage/local_store.dart';
import '../library/local_files_screen.dart';
import '../workspace/media_studio.dart';
import 'audio_lesson_screen.dart';
import 'curriculum_learning_path_screen.dart';
import 'lesson_presentation_screen.dart';
import 'lesson_reading_screen.dart';
import 'learning_hall_pdf_reader_screen.dart';
import 'learning_hall_privacy_screen.dart';
import 'learning_hall_control_center_screen.dart';
import 'learning_hall_study_guide_screen.dart';
import 'media_viewing_history_screen.dart';
import 'offline_study_screen.dart';

/// Institutional-style entry point for all eight learning hall modules.
///
/// Summaries are LOCAL learner observations. Server authorization remains
/// the responsibility of the verified Cloud Functions for enrolled students.
class LearningHallScreen extends StatefulWidget {
  const LearningHallScreen({super.key, required this.store});
  final LocalStore store;

  @override
  State<LearningHallScreen> createState() => _LearningHallScreenState();
}

class _LearningHallScreenState extends State<LearningHallScreen> {
  bool _staffControls = false;
  @override
  void initState() {
    super.initState();
    _checkStaffRole();
  }

  Future<void> _checkStaffRole() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) return;
      final claims = (await user.getIdTokenResult()).claims;
      if (mounted && ['admin', 'teacher'].contains(claims?['role'])) {
        setState(() => _staffControls = true);
      }
    } catch (_) {/* Never assume staff access from a failed lookup. */}
  }

  String _query = '';
  String _filter = 'all';
  int? _lastRevision;
  LearningHallSnapshot? _cachedSnapshot;

  // Parsing and validating multi-megabyte offline packs on every search
  // keystroke is expensive. Rebuild only after committed local data changes.
  LearningHallSnapshot _snapshot(int revision) {
    if (_lastRevision == revision && _cachedSnapshot != null) {
      return _cachedSnapshot!;
    }
    final next = LearningHallOverview.build(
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
    _lastRevision = revision;
    _cachedSnapshot = next;
    return next;
  }

  void _open(Widget page) {
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(
          title: const Text('قاعة التعلم الذكية'),
          actions: [
            IconButton(
                tooltip: 'المسار التعليمي والمتطلبات',
                icon: const Icon(Icons.alt_route_rounded),
                onPressed: () =>
                    _open(CurriculumLearningPathScreen(store: widget.store))),
            IconButton(
              tooltip: 'إعادة قراءة بيانات القاعة',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => setState(() {}),
            ),
          ],
        ),
        body: SafeArea(
            child: ValueListenableBuilder<int>(
          valueListenable: widget.store.revision,
          builder: (context, revision, _) {
            try {
              final snapshot = _snapshot(revision);
              final lessons = LearningHallOverview.filter(snapshot,
                  query: _query, status: _filter);
              return ListView(padding: const EdgeInsets.all(16), children: [
                HorizonPanel(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const HorizonSectionHeader(
                          title: 'مركز القيادة التعليمية',
                          subtitle:
                              'ابدأ الدرس، وواصل من موضعك، أو انتقل إلى الصوت والملفات والعروض والدراسة دون اتصال.',
                          icon: Icons.menu_book_rounded,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                            'الإحصاءات أدناه مستمدة من الجهاز، ولا تعتبر حضورًا رسميًا أو درجات أو إثبات إتقان. '
                            'المحتوى المؤسسي والفتح النهائي يخضعان للتحقق من الخادم.'),
                        const SizedBox(height: 12),
                        HorizonFlow(spacing: 8, runSpacing: 8, children: [
                          HorizonInfoChip(
                              avatar: const Icon(Icons.play_circle_outline,
                                  size: 18),
                              label: Text('قيد الدراسة: ${snapshot.active}')),
                          HorizonInfoChip(
                              avatar: const Icon(Icons.check_circle_outline,
                                  size: 18),
                              label: Text('مدروس محليًا: ${snapshot.studied}')),
                          HorizonInfoChip(
                              avatar: const Icon(Icons.lock_outline, size: 18),
                              label: Text('مقفل: ${snapshot.blocked}')),
                          HorizonInfoChip(
                              avatar: const Icon(Icons.sticky_note_2_outlined,
                                  size: 18),
                              label: Text('الملاحظات: ${snapshot.notes}')),
                          HorizonInfoChip(
                              avatar: const Icon(Icons.offline_pin_outlined,
                                  size: 18),
                              label: Text(
                                  'حزم دون اتصال: ${snapshot.offlinePacks}')),
                        ]),
                        if (snapshot.outdatedNotes > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                                'تنبيه: ${snapshot.outdatedNotes} ملاحظات تشير إلى إصدارات أقدم من مصدر الدرس؛ '
                                'تحقق من الاقتباس قبل الاعتماد عليه.',
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.error)),
                          ),
                      ],
                    )),
                const SizedBox(height: 14),
                Text('أدوات قاعة التعلم',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                HorizonFlow(spacing: 8, runSpacing: 8, children: [
                  _module(Icons.ondemand_video_outlined, 'استوديو الفيديو',
                      () => _open(MediaStudio(store: widget.store))),
                  _module(Icons.headphones_outlined, 'صوت الدرس',
                      () => _showAudioSelector(snapshot)),
                  _module(
                      Icons.picture_as_pdf_outlined,
                      'قارئ PDF وتعليقات',
                      () => _selectLesson(snapshot,
                          title: 'اختر درسًا لقراءة PDF',
                          onSelected: (item) => _open(
                              LearningHallPdfReaderScreen(
                                  store: widget.store,
                                  lessonId: item.id,
                                  lessonTitle: item.title)))),
                  _module(
                      Icons.slideshow_outlined,
                      'عروض الدروس',
                      () =>
                          _open(LessonPresentationScreen(store: widget.store))),
                  _module(Icons.attach_file_outlined, 'ملفات الدروس',
                      () => _open(LocalFilesScreen(store: widget.store))),
                  _module(
                      Icons.monitor_heart_outlined,
                      'تتبع المشاهدة',
                      () => _open(
                          MediaViewingHistoryScreen(store: widget.store))),
                  _module(Icons.edit_note_outlined, 'ملاحظات الدروس',
                      () => _showNoteSelector(snapshot)),
                  _module(Icons.offline_bolt_outlined, 'الدراسة دون اتصال',
                      () => _open(OfflineStudyScreen(store: widget.store))),
                  _module(
                      Icons.psychology_alt_outlined,
                      'مساري الذكي والبحث في المصادر',
                      () => _open(
                          LearningHallStudyGuideScreen(store: widget.store))),
                  _module(
                      Icons.admin_panel_settings_outlined,
                      'خصوصية سجل التعلم',
                      () => _open(
                          LearningHallPrivacyScreen(store: widget.store))),
                  if (_staffControls)
                    _module(Icons.tune_rounded, 'التحكم المؤسسي بالقاعة',
                        () => _open(const LearningHallControlCenterScreen())),
                ]),
                const SizedBox(height: 18),
                Text('دروس ومسارات التعلم',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    labelText: 'ابحث عن درس أو مخرج تعلم',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _choice('all', 'الكل'),
                        _choice('active', 'أواصل دراستها'),
                        _choice('ready', 'جاهزة'),
                        _choice('studied', 'مدروسة محليًا'),
                        _choice('blocked', 'تحتاج متطلبات'),
                      ],
                    )),
                const SizedBox(height: 10),
                if (lessons.isEmpty)
                  const HorizonEmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'لا توجد دروس مطابقة',
                    body:
                        'انشر محتوى الدروس في الأكاديمية أو غيّر البحث والتصفية. '
                        'لا تُنشأ بيانات دروس وهمية.',
                  ),
                for (final lesson in lessons)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _lessonCard(lesson),
                  ),
              ]);
            } catch (e) {
              return Center(
                  child: Padding(
                padding: const EdgeInsets.all(24),
                child: SelectableText(
                    'تعذر بناء لوحة التعلم من البيانات المحفوظة. '
                    'لم تتغير سجلاتك. تحقق من المصدر وأعد المحاولة.\n$e'),
              ));
            }
          },
        )),
      );

  Widget _choice(String key, String title) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: ChoiceChip(
          label: Text(title),
          selected: _filter == key,
          onSelected: (_) => setState(() => _filter = key),
        ),
      );

  Widget _module(IconData icon, String title, VoidCallback onPressed) =>
      SizedBox(
          width: 196,
          child: OutlinedButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 19),
            label: Text(title),
          ));

  Widget _lessonCard(LearningHallLesson item) {
    final blocked = item.status == CurriculumLearningPath.blocked;
    final status = switch (item.status) {
      CurriculumLearningPath.active => 'قيد الدراسة',
      CurriculumLearningPath.studied => 'مدروس محليًا',
      CurriculumLearningPath.ready => 'جاهز للدراسة',
      _ => 'يتطلب دروسًا أو مهارات سابقة',
    };
    return HorizonPanel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(
                  blocked
                      ? Icons.lock_clock_outlined
                      : Icons.auto_stories_outlined,
                  color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title,
                      style: Theme.of(context).textTheme.titleMedium),
                  Text(status, style: Theme.of(context).textTheme.bodySmall),
                ],
              )),
              if (!blocked)
                IconButton(
                    tooltip: 'فتح الدرس واستئناف الملاحظات',
                    onPressed: () => _open(LessonReadingScreen(
                        store: widget.store, lessonId: item.id)),
                    icon: const Icon(Icons.chevron_left_rounded)),
            ]),
            if (item.outcome.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(item.outcome,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            if (blocked)
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text('يلزم استيفاء: ${item.blockedBy.take(3).join('، ')}'
                    '${item.blockedBy.length > 3 ? '…' : ''}'),
              ),
            const SizedBox(height: 8),
            HorizonFlow(spacing: 7, runSpacing: 7, children: [
              if (item.readingParagraph > 0)
                HorizonInfoChip(
                    label: Text(
                        'القراءة: ${item.readingParagraph}/${item.readingParagraphs}')),
              if (item.noteCount > 0)
                HorizonInfoChip(label: Text('ملاحظات: ${item.noteCount}')),
              if (item.videoWatchedMs > 0)
                HorizonInfoChip(
                    label: Text('فيديو مرصود: ${_time(item.videoWatchedMs)}')),
              if (item.hasAudioHistory)
                const HorizonInfoChip(label: Text('سجل صوتي محلي')),
              if (item.pdfFileCount > 0)
                HorizonInfoChip(
                    label: Text(
                        'PDF: ${item.pdfFileCount} ملف • ${item.pdfNoteCount} ملاحظة')),
              if (item.localAttachmentCount > 0)
                HorizonInfoChip(
                    label: Text('مرفقات: ${item.localAttachmentCount}')),
            ]),
            const SizedBox(height: 8),
            HorizonFlow(spacing: 8, runSpacing: 8, children: [
              FilledButton.tonalIcon(
                onPressed: blocked
                    ? null
                    : () => _open(LessonReadingScreen(
                        store: widget.store, lessonId: item.id)),
                icon: const Icon(Icons.menu_book_outlined),
                label: Text(blocked
                    ? 'مقفل'
                    : item.readingParagraph > 0
                        ? 'استئناف القراءة'
                        : 'ابدأ القراءة'),
              ),
              OutlinedButton.icon(
                onPressed: blocked
                    ? null
                    : () => _open(LearningHallPdfReaderScreen(
                        store: widget.store,
                        lessonId: item.id,
                        lessonTitle: item.title)),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDF وملاحظات الصفحات'),
              ),
              OutlinedButton.icon(
                onPressed: blocked
                    ? null
                    : () => _open(AudioLessonScreen(
                        store: widget.store,
                        lessonId: item.id,
                        title: item.title)),
                icon: const Icon(Icons.headphones_outlined),
                label: const Text('الملف الصوتي'),
              ),
            ]),
          ],
        ));
  }

  String _time(int ms) {
    final seconds = ms ~/ 1000;
    return '${seconds ~/ 60} د ${seconds % 60} ث';
  }

  Future<void> _showAudioSelector(LearningHallSnapshot data) =>
      _selectLesson(data,
          title: 'اختر درسًا للاستماع',
          onSelected: (item) => _open(AudioLessonScreen(
              store: widget.store, lessonId: item.id, title: item.title)));

  Future<void> _showNoteSelector(LearningHallSnapshot data) => _selectLesson(
      data,
      title: 'اختر درسًا لمراجعة ملاحظاته',
      onSelected: (item) =>
          _open(LessonReadingScreen(store: widget.store, lessonId: item.id)));

  Future<void> _selectLesson(
    LearningHallSnapshot data, {
    required String title,
    required void Function(LearningHallLesson) onSelected,
  }) async {
    final available = LearningHallOverview.filter(data)
        .where((item) => item.status != CurriculumLearningPath.blocked)
        .toList();
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: HorizonInlineEmpty(
              'لا توجد دروس متاحة بعد التحقق من المتطلبات.')));
      return;
    }
    final chosen = await showDialog<LearningHallLesson>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(title),
              content: SizedBox(
                width: 500,
                height: 380,
                child: ListView.builder(
                  itemCount: available.length,
                  itemBuilder: (context, index) => ListTile(
                    title: Text(available[index].title),
                    subtitle: Text(available[index].noteCount > 0
                        ? '${available[index].noteCount} ملاحظة محفوظة'
                        : 'لا توجد ملاحظات'),
                    onTap: () => Navigator.pop(ctx, available[index]),
                  ),
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إغلاق'))
              ],
            ));
    if (!mounted || chosen == null) return;
    onSelected(chosen);
  }
}
