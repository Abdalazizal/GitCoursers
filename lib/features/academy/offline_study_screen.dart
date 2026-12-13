import '../../app/design_tokens.dart';
import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/academy/academy_duration.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/curriculum_learning_path.dart';
import '../../core/academy/lesson_attachments.dart';
import '../../core/academy/offline_study_packs.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/storage/local_store.dart';
import 'lesson_reading_screen.dart';
import '../library/platform/pdf_view.dart';

import '../../core/errors/academy_error_text.dart';

/// Entry point for section_03_item_08. Only committed local content is shown.
/// Exported packs remain read-only after import, so they cannot bypass the
/// curriculum's publication workflow or affect learner progress.
class OfflineStudyScreen extends StatefulWidget {
  const OfflineStudyScreen({super.key, required this.store});
  final LocalStore store;

  @override
  State<OfflineStudyScreen> createState() => _OfflineStudyScreenState();
}

class _OfflineStudyScreenState extends State<OfflineStudyScreen> {
  bool busy = false, showArchived = false;
  String search = '';
  final Set<String> selected = <String>{};

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _export() async {
    if (busy || selected.isEmpty) return;
    setState(() => busy = true);
    try {
      final now = DateTime.now().toUtc();
      // Re-read all dependencies at export time, not an old widget snapshot.
      final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final links = widget.store.readRecords(AcademyCurriculum.linksKey);
      final progress = widget.store.readRecords(LessonProgress.key);
      final questions = widget.store.readRecords(ObjectiveQuiz.questionsKey);
      final attempts = widget.store.readRecords(ObjectiveQuiz.attemptsKey);
      final attachments = widget.store.readRecords(LessonAttachments.key);
      final pack = OfflineStudyPacks.create(
        id: 'study_${now.microsecondsSinceEpoch}',
        title: 'دروسي المختارة — ${selected.length}',
        lessonIds: Set<String>.from(selected),
        nodes: nodes,
        links: links,
        progress: progress,
        questions: questions,
        attempts: attempts,
        attachments: attachments,
        now: now,
      );
      final bytes =
          Uint8List.fromList(utf8.encode(OfflineStudyPacks.encode(pack)));
      if (!mounted) return;
      final filename = OfflineStudyPacks.exportFileName(now);
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ حزمة للدراسة دون اتصال',
        fileName: filename,
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: bytes,
      );
      if (path != null) {
        final left = OfflineStudyPacks.excludedAttachments(
            Set<String>.from(selected), attachments);
        _message('حُفظت الحزمة دون ملاحظاتك الخاصة أو نتائج الاختبارات.'
            '${left == 0 ? '' : ' لم يُضمَّن $left مرفق لأنه محجوب أو بلا ترخيص محدد أو للمعاينة فقط.'}');
      }
    } catch (e) {
      _message('لم تُصدَّر أي بيانات: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _import() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final data = file.bytes;
      if (data == null) {
        throw const FormatException('تعذر قراءة محتوى الحزمة');
      }
      final incoming = OfflineStudyPacks.decodeBytes(data);
      if (!mounted) return;
      final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('استيراد حزمة قراءة محلية؟'),
          content: Text('«${incoming['title']}» تحتوي على '
              '${(incoming['lessons'] as List).length} درسًا و'
              '${(incoming['attachments'] as List).length} مرفقًا.\n'
              'ستُحفظ للقراءة فقط. لن تنشر دروسًا في الأكاديمية، '
              'ولن تغيّر تقدمك أو تختبر صلاحياتك.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('استيراد')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      // Compare-and-set prevents a second screen from losing an earlier import.
      final oldRaw = widget.store.read(OfflineStudyPacks.key);
      final current = widget.store.readRecords(OfflineStudyPacks.key);
      final updated = OfflineStudyPacks.add(current, incoming);
      await widget.store.writeRecordsBatch({OfflineStudyPacks.key: updated},
          expectedRaw: {OfflineStudyPacks.key: oldRaw});
      _message('تم حفظ الحزمة محليًا للقراءة دون اتصال.');
    } catch (e) {
      _message('تعذر الاستيراد دون تغيير بياناتك: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _archive(Map<String, dynamic> pack) async {
    if (busy) return;
    final archived = pack['archived'] != true;
    final confirmed = await horizonShowDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(archived ? 'أرشفة الحزمة؟' : 'استعادة الحزمة؟'),
        content: const Text('لا تُحذف ملفات الحزمة أو دروسها من جهازك.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تأكيد')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      final oldRaw = widget.store.read(OfflineStudyPacks.key);
      final current = widget.store.readRecords(OfflineStudyPacks.key);
      final updated = OfflineStudyPacks.setArchived(
          current, pack['id'] as String, archived);
      await widget.store.writeRecordsBatch({OfflineStudyPacks.key: updated},
          expectedRaw: {OfflineStudyPacks.key: oldRaw});
      _message(archived ? 'أُرشفت الحزمة دون حذف' : 'استُعيدت الحزمة');
    } catch (e) {
      _message('تعذر تحديث الحزمة: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _deleteLocalCopy(Map<String, dynamic> pack) async {
    if (busy || pack['archived'] != true) return;
    final confirmed = await horizonShowDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف نسخة الحزمة المستوردة من هذا الجهاز؟'),
        content: const Text('سيُزال ملف الحزمة من مكتبة الحزم فقط. '
            'لن تُحذف الدروس الأصلية أو مرفقاتها أو تقدم الطالب. '
            'صدّر أو احتفظ بنسخة من ملف JSON إن أردت استيرادها لاحقًا.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف النسخة المستوردة')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      final oldRaw = widget.store.read(OfflineStudyPacks.key);
      final current = widget.store.readRecords(OfflineStudyPacks.key);
      final updated = OfflineStudyPacks.remove(current, pack['id'] as String);
      await widget.store.writeRecordsBatch({OfflineStudyPacks.key: updated},
          expectedRaw: {OfflineStudyPacks.key: oldRaw});
      _message('حُذفت نسخة الحزمة المستوردة فقط');
    } catch (e) {
      _message('لم تُحذف الحزمة: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _capabilityLine(IconData icon, Color color, String line) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Expanded(child: Text(line)),
        ]),
      );

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AcademyAppBar(title: const Text('التعلم دون اتصال')),
      body: SafeArea(
          child: ValueListenableBuilder<int>(
        valueListenable: widget.store.revision,
        builder: (context, _, __) {
          try {
            final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
            final links = widget.store.readRecords(AcademyCurriculum.linksKey);
            final progress = widget.store.readRecords(LessonProgress.key);
            final questions =
                widget.store.readRecords(ObjectiveQuiz.questionsKey);
            final attempts =
                widget.store.readRecords(ObjectiveQuiz.attemptsKey);
            final attachments = widget.store.readRecords(LessonAttachments.key);
            final packs = widget.store.readRecords(OfflineStudyPacks.key);
            OfflineStudyPacks.validateLibrary(packs);
            final problems = LessonAttachments.validate(attachments);
            if (problems.isNotEmpty) throw FormatException(problems.first);
            final available = CurriculumLearningPath.build(
                nodes: nodes,
                links: links,
                progress: progress,
                questions: questions,
                attempts: attempts);
            final ids = available.map((e) => e.id).toSet();
            selected.removeWhere((id) => !ids.contains(id));
            final filtered = available
                .where((e) =>
                    e.title.toLowerCase().contains(search.trim().toLowerCase()))
                .toList();
            final stored =
                packs.where((p) => p['archived'] == showArchived).toList();
            return HorizonListView
                .children(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: AcademyDesignMetrics.scaled(context, 24),
                  gradient: LinearGradient(
                      // White text below: each stop darkened to 5:1 at least.
                      colors: DesignTokens.fitUnder(Colors.white, [
                    theme.colorScheme.primary,
                    theme.colorScheme.tertiary,
                  ])),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.offline_bolt_outlined,
                        color: Colors.white, size: 34),
                    SizedBox(height: 8),
                    Text('معرفتك معك، حتى دون إنترنت',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    Text(
                        'الدروس المنشورة المخزنة على هذا الجهاز قابلة للقراءة محليًا. '
                        'اختر دروسًا لتصدير حزمة مستقلة، أو استورد حزمة للقراءة فقط. '
                        'الفيديوهات السحابية لا تُنزّل تلقائيًا.',
                        style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              HorizonPanel(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('يعمل دون اتصال', style: theme.textTheme.titleSmall),
                    // Material icons, not text marks: the bundled Arabic
                    // font has no '⨯' glyph and drew an empty box.
                    for (final line in OfflineStudyPacks.worksOffline)
                      _capabilityLine(Icons.check_circle_outline,
                          theme.colorScheme.primary, line),
                    const SizedBox(height: 8),
                    Text('يحتاج اتصالًا بالإنترنت',
                        style: theme.textTheme.titleSmall),
                    for (final line in OfflineStudyPacks.needsConnection)
                      _capabilityLine(Icons.cloud_off_outlined,
                          theme.colorScheme.error, line),
                  ])),
              const SizedBox(height: 16),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                HorizonInfoChip(
                    avatar: const Icon(Icons.menu_book_outlined),
                    label: Text('الدروس المحلية: ${available.length}')),
                HorizonInfoChip(
                    avatar: const Icon(Icons.check_circle_outline),
                    label: Text('المختارة: ${selected.length}')),
                HorizonInfoChip(
                    avatar: const Icon(Icons.inventory_2_outlined),
                    label: Text('حزم محفوظة: ${packs.length}')),
              ]),
              const SizedBox(height: 12),
              TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                decoration: const InputDecoration(
                    labelText: 'بحث في الدروس المحلية',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder()),
                onChanged: (value) => setState(() => search = value),
              ),
              const SizedBox(height: 10),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                    onPressed: busy || selected.isEmpty ? null : _export,
                    icon: const Icon(Icons.file_download_outlined),
                    label: const Text('تصدير المختار')),
                OutlinedButton.icon(
                    onPressed: busy ? null : _import,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: const Text('استيراد حزمة')),
              ]),
              if (busy) const LinearProgressIndicator(),
              const SizedBox(height: 12),
              Text('الدروس المنشورة على الجهاز',
                  style: theme.textTheme.titleLarge),
              if (filtered.isEmpty)
                HorizonEmptyState(
                    icon: Icons.search_off_outlined,
                    title: 'لا توجد دروس محلية مطابقة',
                    body: 'انشر دروسًا من الأكاديمية أو استورد حزمة قراءة.'),
              for (final lesson in filtered)
                HorizonPanel(
                    padding: EdgeInsets.zero,
                    child: CheckboxListTile(
                      value: selected.contains(lesson.id),
                      onChanged: busy ||
                              lesson.status == CurriculumLearningPath.blocked
                          ? null
                          : (yes) => setState(() {
                                if (yes == true) {
                                  selected.add(lesson.id);
                                } else {
                                  selected.remove(lesson.id);
                                }
                              }),
                      secondary: Icon(
                          lesson.status == CurriculumLearningPath.blocked
                              ? Icons.lock_outline
                              : Icons.auto_stories_outlined),
                      title: Text(lesson.title),
                      subtitle: Text(lesson.status ==
                              CurriculumLearningPath.blocked
                          ? 'متطلبات غير مكتملة • لا يمكن تصدير الدرس قبل استيفائها'
                          : '${AcademyDuration.format(lesson.durationSeconds)} • متاح للقراءة الآن'),
                      controlAffinity: ListTileControlAffinity.leading,
                    )),
              if (filtered.isNotEmpty)
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => _LocalLessonList(
                                  store: widget.store, lessons: filtered))),
                  icon: const Icon(Icons.open_in_new_outlined),
                  label: const Text('فتح الدروس المتاحة للقراءة'),
                ),
              const Divider(height: 36),
              Row(children: [
                Expanded(
                    child: Text('حزم الدراسة المستوردة',
                        style: theme.textTheme.titleLarge)),
                Switch.adaptive(
                    value: showArchived,
                    onChanged: (value) => setState(() => showArchived = value)),
                const Text('المؤرشفة'),
              ]),
              if (stored.isEmpty)
                HorizonEmptyState(
                    icon: Icons.folder_open_outlined,
                    title: 'لا توجد حزم في هذا العرض',
                    body: 'استورد ملف JSON صادرًا من قسم التعلم دون اتصال.'),
              for (final pack in stored)
                HorizonListRow(
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: Text(pack['title'] as String),
                    subtitle: Text('${(pack['lessons'] as List).length} درس • '
                        '${(pack['attachments'] as List).length} مرفق • للقراءة فقط'),
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => _OfflinePackReader(pack: pack))),
                    trailing: Wrap(children: [
                      IconButton(
                          tooltip:
                              pack['archived'] == true ? 'استعادة' : 'أرشفة',
                          onPressed: busy ? null : () => _archive(pack),
                          icon: Icon(pack['archived'] == true
                              ? Icons.restore_outlined
                              : Icons.archive_outlined)),
                      if (pack['archived'] == true)
                        IconButton(
                            tooltip: 'حذف النسخة المستوردة بعد التأكيد',
                            onPressed:
                                busy ? null : () => _deleteLocalCopy(pack),
                            icon: const Icon(Icons.delete_outline)),
                    ])),
              const SizedBox(height: 80),
            ]);
          } catch (e) {
            return Center(
                child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: SelectableText(
                        'تعذر عرض المحتوى المحلي دون تعديل بياناتك: ${describeError(e)}')));
          }
        },
      )),
    );
  }
}

class _LocalLessonList extends StatelessWidget {
  const _LocalLessonList({required this.store, required this.lessons});
  final LocalStore store;
  final List<LessonAvailability> lessons;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(title: const Text('قراءة الدروس المحلية')),
        body: SafeArea(
            child: HorizonListView.children(children: [
          for (final lesson in lessons)
            HorizonListRow(
                leading: Icon(lesson.status == CurriculumLearningPath.blocked
                    ? Icons.lock_outline
                    : Icons.menu_book_outlined),
                title: Text(lesson.title),
                subtitle: Text(lesson.status == CurriculumLearningPath.blocked
                    ? 'أكمل المتطلبات قبل القراءة'
                    : 'متاح للقراءة حتى دون اتصال'),
                enabled: lesson.status != CurriculumLearningPath.blocked,
                onTap: lesson.status == CurriculumLearningPath.blocked
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => LessonReadingScreen(
                                store: store, lessonId: lesson.id)))),
        ])),
      );
}

/// Preview verified attachment bytes from a read-only portable package.
/// No import to the shared curriculum and no network access are performed.
Future<void> _previewPackAttachment(
    BuildContext context, Map<String, dynamic> file) async {
  try {
    final bytes = OfflineStudyPacks.attachmentBytes(file);
    final ext = file['extension'] as String;
    Widget content;
    if (ext == 'pdf') {
      content = pdfView(bytes);
    } else if (ext == 'png' || ext == 'jpg' || ext == 'jpeg') {
      content = InteractiveViewer(
          child: Center(
              child: Image.memory(bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) =>
                      const Text('تعذر عرض الصورة'))));
    } else if (ext == 'txt' || ext == 'md') {
      content = HorizonListView.children(
          padding: const EdgeInsets.all(20),
          children: [
            SelectableText(utf8.decode(bytes, allowMalformed: false),
                style: const TextStyle(height: 1.8)),
          ]);
    } else {
      throw const FormatException('نوع مرفق غير مدعوم للمعاينة');
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
            appBar: AcademyAppBar(title: Text(file['fileName'] as String)),
            body: SafeArea(child: content))));
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تعذر معاينة المرفق دون تغييره: ${describeError(e)}')));
    }
  }
}

class _OfflinePackReader extends StatelessWidget {
  const _OfflinePackReader({required this.pack});
  final Map<String, dynamic> pack;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(title: Text(pack['title'] as String)),
        body: SafeArea(
            child: HorizonListView.children(
                padding: const EdgeInsets.all(16),
                children: [
              const HorizonNotice(
                  icon: Icons.verified_user_outlined,
                  title: 'نسخة محلية للقراءة فقط',
                  body:
                      'لا تعدّل المناهج أو تقدم الطالب ولا تثبت إتقان المهارات.'),
              for (final lesson in pack['lessons'] as List)
                HorizonPanel(
                    padding: EdgeInsets.zero,
                    child: ExpansionTile(
                      title: Text(lesson['title'] as String),
                      subtitle: Text(
                          'المصدر: ${lesson['sourceRef']} • نسخة: ${lesson['sourceVersion']}'),
                      childrenPadding: const EdgeInsets.all(16),
                      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SelectableText(lesson['body'] as String),
                        if ((lesson['outcome'] as String).isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text('مخرجات التعلم: ${lesson['outcome']}'),
                        ],
                        for (final file in pack['attachments'] as List)
                          if (file['lessonId'] == lesson['id'])
                            HorizonListRow(
                                leading: const Icon(Icons.attach_file_outlined),
                                title: Text(file['fileName'] as String),
                                subtitle: Text(file['sourceVersion'] ==
                                        lesson['sourceVersion']
                                    ? 'مرفق مطابق لنسخة الدرس — اضغط للمعاينة'
                                    : 'مرفق محفوظ من نسخة أقدم — اضغط للمعاينة'),
                                onTap: () => _previewPackAttachment(context,
                                    Map<String, dynamic>.from(file as Map)),
                                trailing: IconButton(
                                  tooltip: 'حفظ المرفق',
                                  icon: const Icon(Icons.download_outlined),
                                  onPressed: () async {
                                    try {
                                      final bytes =
                                          OfflineStudyPacks.attachmentBytes(
                                              Map<String, dynamic>.from(
                                                  file as Map));
                                      await FilePicker.platform.saveFile(
                                        dialogTitle: 'حفظ مرفق الحزمة',
                                        fileName: file['fileName'] as String,
                                        type: FileType.custom,
                                        allowedExtensions: [
                                          file['extension'] as String
                                        ],
                                        bytes: bytes,
                                      );
                                    } catch (e) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(SnackBar(
                                                content: Text(
                                                    'تعذر حفظ المرفق: ${describeError(e)}')));
                                      }
                                    }
                                  },
                                )),
                      ],
                    )),
              const SizedBox(height: 60),
            ])),
      );
}
