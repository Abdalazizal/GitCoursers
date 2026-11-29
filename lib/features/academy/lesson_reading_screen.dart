import 'widgets/academy_snow_scope.dart';
import '../../core/home/home_progress_coordinator.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_lessons.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/lesson_reading.dart';
import '../../core/academy/lesson_summary_bridge.dart';
import 'lesson_attachments_screen.dart';
import 'audio_lesson_screen.dart';
import 'lesson_video_panel.dart';
import 'curriculum_learning_path_screen.dart';
import '../../core/knowledge/knowledge_studio.dart';
import '../knowledge/knowledge_studio_screen.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/academy/curriculum_skill_evidence.dart';
import '../../core/storage/local_store.dart';

class LessonReadingScreen extends StatefulWidget {
  const LessonReadingScreen(
      {super.key,
      required this.store,
      required this.lessonId,
      this.canManageAttachments = false});
  final LocalStore store;
  final String lessonId;
  final bool canManageAttachments;
  @override
  State<LessonReadingScreen> createState() => _LessonReadingScreenState();
}

class _LessonReadingScreenState extends State<LessonReadingScreen> {
  Map<String, dynamic>? lesson, record;
  List<Map<String, dynamic>> readings = [];
  List<String> paragraphs = [];
  String? rawReadings, rawNodes, error, pendingNote;
  int position = 0;
  bool busy = false, changed = false, readingsChanged = false;
  bool showArchivedNotes = false;
  double scale = 1, lineHeight = 1.9;
  @override
  void initState() {
    super.initState();
    _load();
    widget.store.revision.addListener(_sourceChanged);
  }

  @override
  void dispose() {
    widget.store.revision.removeListener(_sourceChanged);
    super.dispose();
  }

  void _sourceChanged() {
    if (!mounted || busy) return;
    final nodesChanged =
        widget.store.read(AcademyCurriculum.nodesKey) != rawNodes;
    final notesChanged = widget.store.read(LessonReading.key) != rawReadings;
    if (nodesChanged || notesChanged) {
      setState(() {
        if (nodesChanged) changed = true;
        if (notesChanged) readingsChanged = true;
      });
    }
  }

  void _load() {
    try {
      final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final issues = AcademyCurriculum.validateNodes(nodes);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      lesson = LessonReading.lesson(widget.lessonId, nodes);
      // Enforce prerequisites on entry as well as on completion; callers
      // outside the itinerary must not silently bypass a blocked lesson.
      final links = widget.store.readRecords(AcademyCurriculum.linksKey);
      final progress = widget.store.readRecords(LessonProgress.key);
      final pathIssues = <String>[
        ...AcademyCurriculum.validateLinks(links, nodes),
        ...LessonProgress.validate(progress),
      ];
      if (pathIssues.isNotEmpty) throw FormatException(pathIssues.first);
      final questions = widget.store.readRecords(ObjectiveQuiz.questionsKey);
      final attempts = widget.store.readRecords(ObjectiveQuiz.attemptsKey);
      final skills = CurriculumSkillEvidence.passedSkillIds(
          nodes: nodes, questions: questions, attempts: attempts);
      final missing = LessonReading.incompletePrerequisites(
          widget.lessonId, nodes, links, progress,
          locallyAssessedSkillIds: skills);
      if (missing.isNotEmpty) {
        throw StateError(
            'قبل قراءة الدرس أكمل المتطلبات: ${missing.join('، ')}');
      }
      readings = widget.store.readRecords(LessonReading.key);
      final invalid = LessonReading.validate(readings);
      if (invalid.isNotEmpty) throw FormatException(invalid.first);
      record = readings.where((r) => r['id'] == widget.lessonId).firstOrNull;
      paragraphs = LessonReading.paragraphs(lesson!);
      position = record?['sourceVersion'] == lesson!['updatedAt']
          ? (record!['paragraph'] as int).clamp(0, paragraphs.length - 1)
          : 0;
      scale = (record?['textScale'] as num?)?.toDouble() ?? 1.0;
      lineHeight = (record?['lineHeight'] as num?)?.toDouble() ?? 1.9;
      rawReadings = widget.store.read(LessonReading.key);
      rawNodes = widget.store.read(AcademyCurriculum.nodesKey);
      changed = false;
      readingsChanged = false;
      error = null;
    } catch (e) {
      error = 'تعذر فتح الدرس دون تغيير بياناتك: $e';
    }
  }

  void notice(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _save({String? note}) async {
    if (busy || changed || readingsChanged || error != null) return;
    setState(() => busy = true);
    try {
      var row = LessonReading.checkpoint(lesson!, position, record,
          textScale: scale, lineHeight: lineHeight);
      if (note != null) {
        row = LessonReading.addNote(row,
            noteId: DateTime.now().microsecondsSinceEpoch.toString(),
            text: note,
            quote: paragraphs[position],
            paragraph: position,
            sourceVersion: lesson!['updatedAt'] as String);
      }
      final next = [...readings.where((r) => r['id'] != widget.lessonId), row];
      final issues = LessonReading.validate(next);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      await widget.store.writeRecordsBatch({
        LessonReading.key: next
      }, expectedRaw: {
        LessonReading.key: rawReadings,
        AcademyCurriculum.nodesKey: rawNodes
      });
      if (mounted) {
        setState(() {
          if (note != null) pendingNote = null;
          readings = next;
          record = row;
          rawReadings = widget.store.read(LessonReading.key);
        });
      }
      notice(note == null
          ? 'حُفظ موضع التوقف'
          : 'حُفظت الملاحظة مع اقتباس المصدر ونسخته');
    } catch (e) {
      notice('لم يحفظ التغيير: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _note() async {
    final value = await horizonShowDialog<String>(
        context: context,
        builder: (_) => _ReadingNoteDialog(paragraph: position + 1));
    if (value != null) {
      if (mounted) setState(() => pendingNote = value);
      await _save(note: value);
    }
  }

  /// All edits are compare-and-set; no annotation is silently lost if
  /// another screen changes the reader data while a dialog is open.
  Future<void> _changeNote(String noteId,
      {String? text, bool? archived}) async {
    if (busy || changed || readingsChanged || error != null || record == null) {
      return;
    }
    setState(() => busy = true);
    try {
      final row = LessonReading.changeNote(record!, noteId,
          text: text, archived: archived);
      final next = [...readings.where((r) => r['id'] != widget.lessonId), row];
      final problems = LessonReading.validate(next);
      if (problems.isNotEmpty) throw FormatException(problems.first);
      await widget.store.writeRecordsBatch({
        LessonReading.key: next
      }, expectedRaw: {
        LessonReading.key: rawReadings,
        AcademyCurriculum.nodesKey: rawNodes
      });
      if (mounted) {
        setState(() {
          readings = next;
          record = row;
          rawReadings = widget.store.read(LessonReading.key);
          if (text != null) pendingNote = null;
        });
      }
      notice(archived == true
          ? 'أُرشفت الملاحظة دون حذفها'
          : archived == false
              ? 'استُعيدت الملاحظة'
              : 'حُفظ تعديل الملاحظة');
    } catch (e) {
      if (mounted && text != null) setState(() => pendingNote = text);
      notice('لم يُحفظ تعديل الملاحظة؛ أعد تحميل المصدر: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _editNote(Map note) async {
    if (busy || changed || readingsChanged || error != null) return;
    final text = await horizonShowDialog<String>(
        context: context,
        builder: (_) => _ReadingNoteDialog(
            paragraph: (note['paragraph'] as int) + 1,
            initialText: note['text'] as String));
    if (text == null || !mounted) return;
    if (changed || readingsChanged) {
      setState(() => pendingNote = text);
      notice('تغيرت البيانات أثناء التحرير؛ احتفظ بالنص الظاهر وحدّث المصدر.');
      return;
    }
    await _changeNote(note['id'] as String, text: text);
  }

  Future<void> _toggleNote(Map note) async {
    if (busy || changed || readingsChanged || error != null) return;
    final archive = note['archived'] != true;
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(archive ? 'أرشفة الملاحظة؟' : 'استعادة الملاحظة؟'),
                content: const Text(
                    'لن تُحذف الملاحظة أو اقتباسها أو مرجع إصدار الدرس.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (confirmed == true && mounted) {
      await _changeNote(note['id'] as String, archived: archive);
    }
  }

  Future<void> _complete() async {
    final yes = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تسجيل إكمال الدراسة؟'),
                content: const Text(
                    'إقرارك بإكمال الدراسة لا يعني اجتياز اختبار أو إتقان مهارة. لا يكتمل الدرس بمجرد فتحه.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('أكملت الدراسة'))
                ]));
    if (yes != true || !mounted) return;
    setState(() => busy = true);
    try {
      final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey),
          links = widget.store.readRecords(AcademyCurriculum.linksKey),
          progress = widget.store.readRecords(LessonProgress.key);
      final issues = [
        ...AcademyCurriculum.validateAll(nodes, links),
        ...LessonProgress.validate(progress)
      ];
      if (issues.isNotEmpty) throw FormatException(issues.first);
      LessonReading.lesson(widget.lessonId, nodes);
      final questionRaw = widget.store.read(ObjectiveQuiz.questionsKey);
      final attemptRaw = widget.store.read(ObjectiveQuiz.attemptsKey);
      final questions = widget.store.readRecords(ObjectiveQuiz.questionsKey);
      final attempts = widget.store.readRecords(ObjectiveQuiz.attemptsKey);
      final locallyAssessed = CurriculumSkillEvidence.passedSkillIds(
          nodes: nodes, questions: questions, attempts: attempts);
      final missing = LessonReading.incompletePrerequisites(
          widget.lessonId, nodes, links, progress,
          locallyAssessedSkillIds: locallyAssessed);
      if (missing.isNotEmpty) {
        throw StateError(
            'متطلبات سابقة لم تثبت: ${missing.join(', ')}. يلزم تقييم المهارات الموضوعي المحلي.');
      }
      await HomeProgressCoordinator.commitAcademy(
          store: widget.store,
          nodes: nodes,
          links: links,
          before: progress,
          lessonId: widget.lessonId,
          status: 2,
          evidenceRaw: {
            ObjectiveQuiz.questionsKey: questionRaw,
            ObjectiveQuiz.attemptsKey: attemptRaw,
          });
      notice('سُجل إكمال الدراسة في سجل التقدم');
    } catch (e) {
      notice('لم يعتمد الإكمال: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _createSummary() async {
    if (busy || changed || error != null || lesson == null) return;
    final choice = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إنشاء ملخص من فقرة الدرس؟'),
                content: const Text(
                    'ينسخ النص إلى ملخص محلي خاص بك، مع ربطه بمعرّف الدرس وإصداره. '
                    'لا يعدّل الدرس ولا يشارك الملخص تلقائياً.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إنشاء ملخص'))
                ]));
    if (choice != true || !mounted) return;
    setState(() => busy = true);
    try {
      final oldJson = widget.store.read(KnowledgeStudio.key);
      final documents = widget.store.readRecords(KnowledgeStudio.key);
      final issues = KnowledgeStudio.validate(documents);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      final now = DateTime.now();
      final summary = LessonSummaryBridge.draft(
          publishedLesson: lesson!,
          paragraph: position,
          id: 'lesson_summary_${now.microsecondsSinceEpoch}',
          now: now);
      final next = [...documents, summary];
      final nextIssues = KnowledgeStudio.validate(next);
      if (nextIssues.isNotEmpty) throw FormatException(nextIssues.first);
      await widget.store.writeRecordsBatch({
        KnowledgeStudio.key: next
      }, expectedRaw: {
        KnowledgeStudio.key: oldJson,
        AcademyCurriculum.nodesKey: rawNodes
      });
      notice(
          'تم إنشاء الملخص وربطه بنسخة الدرس. افتح استوديو الملخصات لتحريره.');
      if (mounted) {
        await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => KnowledgeStudioScreen(store: widget.store)));
      }
    } catch (e) {
      notice('لم يُنشأ الملخص ولم تُعدّل بيانات المصدر: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Re-checks committed summaries whenever their local collection changes.
  /// Stale citations remain visible with their source version, never silently
  /// rewritten to match a newly published lesson.
  Widget _linkedSummaries() => ValueListenableBuilder<int>(
        valueListenable: widget.store.revision,
        builder: (context, _, __) {
          try {
            final docs = widget.store.readRecords(KnowledgeStudio.key);
            final issues = KnowledgeStudio.validate(docs);
            if (issues.isNotEmpty) throw FormatException(issues.first);
            final related =
                LessonSummaryBridge.relatedDocuments(docs, widget.lessonId);
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('ملخصاتي المربوطة بهذا الدرس',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 6),
                  if (related.isEmpty)
                    const Text('لا يوجد ملخص مرتبط بهذا الدرس بعد.'),
                  for (final doc in related)
                    HorizonListRow(
                        leading: const Icon(Icons.note_alt_outlined),
                        title: Text(doc['title'].toString()),
                        subtitle: Text(LessonSummaryReference.tryParse(
                                        doc['sourceRef'].toString())
                                    ?.sourceVersion ==
                                lesson!['updatedAt']
                            ? 'مرتبط بإصدار الدرس الحالي · النسخة ${doc['version']}'
                            : 'من إصدار سابق للدرس — الاقتباس محفوظ كما كان'),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: busy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) => KnowledgeStudioScreen(
                                        store: widget.store,
                                        initialQuery:
                                            doc['title'].toString())))),
                ]);
          } catch (e) {
            return HorizonNotice(
                icon: Icons.error_outline,
                title: 'تعذر عرض الملخصات المربوطة',
                body: 'لم يتم تغيير أي سجل: $e',
                isError: true);
          }
        },
      );

  Future<void> _export() async {
    try {
      await FilePicker.platform.saveFile(
          fileName: 'lesson_notes.json',
          type: FileType.custom,
          allowedExtensions: ['json'],
          bytes: utf8.encode(jsonEncode({
            'kind': 'academy_lesson_notes',
            'lessonId': widget.lessonId,
            'title': lesson!['title'],
            'source': lesson!['sourceRef'],
            'reading': record
          })));
    } catch (e) {
      notice('تعذر التصدير: $e');
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final disabled = busy || changed || readingsChanged || error != null;
    return Scaffold(
        bottomNavigationBar: pendingNote == null
            ? null
            : SizedBox(
                height: 110,
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                        'ملاحظة لم تُحفظ بعد — احتفظ بنسخة منها قبل مغادرة الشاشة:\n$pendingNote'))),
        appBar: AppBar(title: Text(lesson?['title'] ?? 'قارئ الدرس'), actions: [
          IconButton(
              tooltip: 'تحديث المصدر',
              onPressed: busy ? null : () => setState(_load),
              icon: const Icon(Icons.refresh)),
          IconButton(
              tooltip: 'تصدير الملاحظات',
              onPressed: disabled ? null : _export,
              icon: const Icon(Icons.download))
        ]),
        body: error != null
            ? Center(child: SelectableText(error!))
            : changed || readingsChanged
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'تغير المنهج أو الملاحظات في شاشة أخرى. حدّث البيانات قبل التحرير حتى لا تُفقد تعديلاتك.'),
                    FilledButton(
                        onPressed: () => setState(_load),
                        child: const Text('تحديث المصدر'))
                  ]))
                : HorizonListView
                    .children(padding: const EdgeInsets.all(20), children: [
                    const Text(
                        'محتوى نصي محفوظ على الجهاز · لا يتطلب جلب خدمة خارجية أثناء القراءة. فتح التطبيق نفسه دون اتصال يعتمد على توافر نسخة مخزنة منه.'),
                    if (record != null &&
                        record!['sourceVersion'] != lesson!['updatedAt'])
                      const HorizonPanel(
                          padding: EdgeInsets.zero,
                          child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                  'تغير إصدار الدرس؛ بدأ القارئ من أول فقرة. الملاحظات القديمة محفوظة مع اقتباساتها.'))),
                    if (busy) const LinearProgressIndicator(),
                    HorizonListRow(
                        title: const Text('مخرج التعلم'),
                        subtitle: Text(lesson!['outcome'] ?? '')),
                    HorizonListRow(
                        title: const Text('علامة الإتقان المطلوبة'),
                        subtitle: Text(AcademyLessons.learnerView(
                                    lesson!)['masteryPercent'] ==
                                null
                            ? 'لم تُحدَّد بعد'
                            : '${AcademyLessons.learnerView(lesson!)['masteryPercent']}%')),
                    HorizonListRow(
                        title: const Text('الأنشطة'),
                        subtitle: Text((AcademyLessons.learnerView(
                                    lesson!)['activities'] as List<String>)
                                .isEmpty
                            ? 'لا أنشطة بعد'
                            : (AcademyLessons.learnerView(lesson!)['activities']
                                    as List<String>)
                                .join('\n'))),
                    HorizonListRow(
                        title: const Text('التقييم المرتبط'),
                        subtitle: Text(AcademyLessons.learnerView(
                                    lesson!)['linkedAssessmentId']
                                ?.toString() ??
                            'غير مرتبط')),
                    HorizonListRow(
                        title: const Text('مرجع المصدر'),
                        subtitle: SelectableText(
                            lesson!['sourceRef']?.toString().isNotEmpty == true
                                ? lesson!['sourceRef']
                                : 'لا يوجد مرجع مصدر مسجل')),
                    if (AcademyLessons.learnerView(lesson!)['videoUrl']
                        is String) ...[
                      Text('فيديو الدرس'),
                      LessonVideoPanel(
                          key: ValueKey(
                              AcademyLessons.learnerView(lesson!)['videoUrl']),
                          url: AcademyLessons.learnerView(lesson!)['videoUrl']
                              as String,
                          store: widget.store,
                          lessonId: widget.lessonId,
                          lessonTitle: lesson?['title']?.toString() ?? 'الدرس',
                          sourceVersion: lesson?['updatedAt']?.toString() ?? '',
                          captionsUrl: lesson?['captionsUrl']?.toString(),
                          institutionId: lesson?['institutionId']?.toString(),
                          cohortId: lesson?['cohortId']?.toString(),
                          assetSha256: lesson?['assetSha256']?.toString()),
                    ],
                    Wrap(spacing: 12, runSpacing: 8, children: [
                      Text('الفقرة ${position + 1} من ${paragraphs.length}'),
                      TextButton.icon(
                          onPressed: disabled || position == 0
                              ? null
                              : () => setState(() => position--),
                          icon: const Icon(Icons.navigate_before),
                          label: const Text('السابقة')),
                      TextButton.icon(
                          onPressed:
                              disabled || position >= paragraphs.length - 1
                                  ? null
                                  : () => setState(() => position++),
                          icon: const Icon(Icons.navigate_next),
                          label: const Text('التالية')),
                      FilledButton.icon(
                          onPressed: disabled ? null : () => _save(),
                          icon: const Icon(Icons.bookmark_add_outlined),
                          label: const Text('حفظ موضع التوقف')),
                      OutlinedButton.icon(
                          onPressed: disabled ? null : _note,
                          icon: const Icon(Icons.edit_note),
                          label: const Text('ملاحظة على الفقرة')),
                      FilledButton.tonalIcon(
                          onPressed: disabled ? null : _createSummary,
                          icon: const Icon(Icons.note_add_outlined),
                          label: const Text('إنشاء ملخص مرتبط بالدرس')),
                      OutlinedButton.icon(
                          onPressed: disabled
                              ? null
                              : () => Navigator.push<void>(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => LessonAttachmentsScreen(
                                          store: widget.store,
                                          lessonId: widget.lessonId,
                                          canManage:
                                              widget.canManageAttachments))),
                          icon: const Icon(Icons.attach_file_outlined),
                          label: const Text('ملفات ومرفقات الدرس')),
                      OutlinedButton.icon(
                          onPressed: disabled
                              ? null
                              : () => Navigator.push<void>(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => AudioLessonScreen(
                                          store: widget.store,
                                          lessonId: widget.lessonId,
                                          title: lesson?['title']?.toString() ??
                                              'الدرس'))),
                          icon: const Icon(Icons.headphones_outlined),
                          label: const Text('استماع للدرس الصوتي'))
                    ]),
                    Row(children: [
                      const Text('حجم النص'),
                      Expanded(
                          child: Slider(
                              value: scale,
                              min: 0.8,
                              max: 1.8,
                              divisions: 10,
                              onChanged: disabled
                                  ? null
                                  : (v) => setState(() => scale = v)))
                    ]),
                    Row(children: [
                      const Text('تباعد الأسطر'),
                      Expanded(
                          child: Slider(
                              value: lineHeight,
                              min: 1.4,
                              max: 2.2,
                              divisions: 8,
                              onChanged: disabled
                                  ? null
                                  : (v) => setState(() => lineHeight = v)))
                    ]),
                    TextButton.icon(
                        onPressed: disabled ? null : () => _save(),
                        icon: const Icon(Icons.tune_outlined),
                        label: const Text('حفظ إعدادات القراءة')),
                    HorizonPanel(
                        padding: EdgeInsets.zero,
                        child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: SelectableText(paragraphs[position],
                                style: TextStyle(
                                    fontSize: 18 * scale,
                                    height: lineHeight)))),
                    const SizedBox(height: 20),
                    Text('ملاحظاتي المرتبطة بالمصدر',
                        style: Theme.of(context).textTheme.titleLarge),
                    if ((record?['notes'] as List? ?? []).isNotEmpty)
                      SwitchListTile.adaptive(
                          title: const Text('عرض الملاحظات المؤرشفة'),
                          value: showArchivedNotes,
                          onChanged: (v) =>
                              setState(() => showArchivedNotes = v)),
                    if (LessonReading.notesFor(record,
                            archived: showArchivedNotes)
                        .isEmpty)
                      Text(showArchivedNotes
                          ? 'لا توجد ملاحظات مؤرشفة'
                          : 'لا توجد ملاحظات بعد'),
                    for (final n in LessonReading.notesFor(record,
                        archived: showArchivedNotes))
                      HorizonPanel(
                          padding: EdgeInsets.zero,
                          child: ExpansionTile(
                            title: Text(n['text'] as String),
                            subtitle: Text(
                                'فقرة ${(n['paragraph'] as int) + 1} · ${n['createdAt']} '
                                '${LessonReading.fromOlderVersion(n, lesson!['updatedAt']) ? '· من نسخة سابقة' : ''}'),
                            children: [
                              Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: SelectableText(n['quote'] as String)),
                              Wrap(spacing: 8, children: [
                                TextButton.icon(
                                    onPressed: disabled || showArchivedNotes
                                        ? null
                                        : () => _editNote(n),
                                    icon: const Icon(Icons.edit_outlined),
                                    label: const Text('تعديل نص الملاحظة')),
                                TextButton.icon(
                                    onPressed:
                                        disabled ? null : () => _toggleNote(n),
                                    icon: Icon(showArchivedNotes
                                        ? Icons.restore_outlined
                                        : Icons.archive_outlined),
                                    label: Text(showArchivedNotes
                                        ? 'استعادة'
                                        : 'أرشفة')),
                              ]),
                            ],
                          )),
                    const SizedBox(height: 20),
                    _linkedSummaries(),
                    const SizedBox(height: 20),
                    OutlinedButton(
                        onPressed: disabled ? null : _complete,
                        child: const Text('تسجيل إكمال الدراسة بإقرار صريح'))
                  ]));
  }
}

class LearningRoomScreen extends StatefulWidget {
  const LearningRoomScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<LearningRoomScreen> createState() => _LearningRoomScreenState();
}

class _LearningRoomScreenState extends State<LearningRoomScreen> {
  String query = '';
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar:
          AppBar(title: const Text('قاعة قراءة الدروس والملاحظات'), actions: [
        IconButton(
          tooltip: 'مساري التعليمي والمتطلبات السابقة',
          icon: const Icon(Icons.route_outlined),
          onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      CurriculumLearningPathScreen(store: widget.store))),
        )
      ]),
      body: ValueListenableBuilder<int>(
          valueListenable: widget.store.revision,
          builder: (context, revision, _) {
            try {
              final nodes =
                  widget.store.readRecords(AcademyCurriculum.nodesKey);
              final issues = AcademyCurriculum.validateNodes(nodes);
              if (issues.isNotEmpty) throw FormatException(issues.first);
              final visible =
                  AcademyCurriculum.filter(nodes, type: 'lesson', query: query);
              return Column(children: [
                Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextField(
                        decoration: const InputDecoration(
                            labelText: 'ابحث في الدروس المنشورة',
                            prefixIcon: Icon(Icons.search)),
                        onChanged: (v) => setState(() => query = v))),
                const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                        'دروس الاستوديو المنشورة محلياً. القارئ يحفظ موضع التوقف والملاحظات؛ مشغلات الفيديو والصوت ليست ضمن هذه الشاشة.')),
                Expanded(
                    child: visible.isEmpty
                        ? const Center(
                            child: Text(
                                'لا توجد دروس منشورة مطابقة. انشر المحتوى من استوديو الأكاديمية أولاً.'))
                        : HorizonListView.children(
                            children: visible
                                .map((n) => HorizonPanel(
                                    padding: EdgeInsets.zero,
                                    child: HorizonListRow(
                                        title: Text(n['title']),
                                        subtitle: Text(n['outcome'] ?? ''),
                                        leading: const Icon(
                                            Icons.auto_stories_outlined),
                                        trailing:
                                            const Icon(Icons.chevron_left),
                                        onTap: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                                builder: (_) =>
                                                    LessonReadingScreen(
                                                      store: widget.store,
                                                      lessonId: n['id'],
                                                    ))))))
                                .toList()))
              ]);
            } catch (e) {
              return Center(
                  child: Text('تعذر قراءة المنهج دون تغيير البيانات: $e'));
            }
          }));
}

class _ReadingNoteDialog extends StatefulWidget {
  const _ReadingNoteDialog({required this.paragraph, this.initialText});
  final int paragraph;
  final String? initialText;
  @override
  State<_ReadingNoteDialog> createState() => _ReadingNoteDialogState();
}

class _ReadingNoteDialogState extends State<_ReadingNoteDialog> {
  late final text = TextEditingController(text: widget.initialText ?? '');
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.initialText == null
              ? 'ملاحظة مرتبطة بالفقرة ${widget.paragraph}'
              : 'تعديل ملاحظة الفقرة ${widget.paragraph}'),
          content: SizedBox(
              width: 600,
              child: TextField(
                  controller: text,
                  maxLength: 20000,
                  maxLines: 7,
                  decoration: const InputDecoration(labelText: 'الملاحظة'))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () {
                  if (text.text.trim().isNotEmpty) {
                    Navigator.pop(context, text.text.trim());
                  }
                },
                child: const Text('حفظ الملاحظة'))
          ]);
}
