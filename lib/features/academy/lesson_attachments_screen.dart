import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'widgets/academy_snow_scope.dart';
import 'package:file_picker/file_picker.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'dart:convert';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/lesson_attachments.dart';
import '../../core/academy/lesson_reading.dart';
import '../../core/storage/local_store.dart';
import '../library/platform/pdf_view.dart';

import '../../core/errors/academy_error_text.dart';

/// Bounded, offline-only lesson attachments with safe archival and export.
class LessonAttachmentsScreen extends StatefulWidget {
  const LessonAttachmentsScreen(
      {super.key,
      required this.store,
      required this.lessonId,
      this.canManage = false});
  final LocalStore store;
  final String lessonId;

  /// UI-level local authoring permission; server rules remain authoritative.
  final bool canManage;

  @override
  State<LessonAttachmentsScreen> createState() =>
      _LessonAttachmentsScreenState();
}

class _LessonAttachmentsScreenState extends State<LessonAttachmentsScreen> {
  List<Map<String, dynamic>> records = [];
  Map<String, dynamic>? lesson;
  String? rawRecords, rawNodes, error;
  bool busy = false, showArchived = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    try {
      final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final issues = AcademyCurriculum.validateNodes(nodes);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      lesson = LessonReading.lesson(widget.lessonId, nodes);
      final value = widget.store.readRecords(LessonAttachments.key);
      final problems = LessonAttachments.validate(value);
      if (problems.isNotEmpty) throw FormatException(problems.first);
      records = value;
      rawRecords = widget.store.read(LessonAttachments.key);
      rawNodes = widget.store.read(AcademyCurriculum.nodesKey);
      error = null;
    } catch (e) {
      error = 'تعذر قراءة المرفقات بأمان: ${describeError(e)}';
    }
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _commit(List<Map<String, dynamic>> next) async {
    if (busy || error != null) return;
    final problems = LessonAttachments.validate(next);
    if (problems.isNotEmpty) {
      _notice(problems.first);
      return;
    }
    setState(() => busy = true);
    try {
      await widget.store.writeRecordsBatch({
        LessonAttachments.key: next
      }, expectedRaw: {
        LessonAttachments.key: rawRecords,
        AcademyCurriculum.nodesKey: rawNodes
      });
      if (mounted) setState(_load);
      _notice('حُفظ التغيير على الجهاز');
    } catch (e) {
      _notice('لم تُعدّل المرفقات؛ أعد التحميل: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _add() async {
    if (!widget.canManage || busy || lesson == null || error != null) return;
    try {
      final selection = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: LessonAttachments.supportedExtensions.toList(),
          withData: true);
      if (selection == null || selection.files.isEmpty) return;
      final chosen = selection.files.single;
      if (chosen.size > LessonAttachments.maxSingleBytes ||
          chosen.bytes == null) {
        _notice('الحد 2 ميجابايت لكل ملف؛ اختر ملفاً أصغر يمكن قراءته.');
        return;
      }
      final next = LessonAttachments.create(
          id: 'attachment_${DateTime.now().microsecondsSinceEpoch}',
          lesson: lesson!,
          fileName: chosen.name,
          data: chosen.bytes!);
      await _commit([...records, next]);
    } catch (e) {
      _notice('تعذر إضافة المرفق: ${describeError(e)}');
    }
  }

  Future<void> _saveFile(Map<String, dynamic> record) async {
    try {
      final bytes = LessonAttachments.contents(record);
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ نسخة من مرفق الدرس',
          fileName: record['fileName'] as String,
          type: FileType.custom,
          allowedExtensions: [record['extension'] as String],
          bytes: bytes);
      if (path != null) _notice('تم تصدير المرفق إلى الموقع الذي اخترته');
    } catch (e) {
      _notice('تعذر تصدير الملف: ${describeError(e)}');
    }
  }

  Future<void> _preview(Map<String, dynamic> record) async {
    try {
      final bytes = LessonAttachments.contents(record);
      if (!mounted) return;
      final ext = record['extension'] as String;
      Widget content;
      if (ext == 'txt' || ext == 'md') {
        content = SelectableText(utf8.decode(bytes, allowMalformed: false));
      } else if (ext == 'png' || ext == 'jpg' || ext == 'jpeg') {
        content = Image.memory(bytes,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) =>
                const Text('تعذر عرض الصورة؛ يمكن تصدير الملف.'));
      } else {
        content = pdfView(bytes);
      }
      await horizonShowDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: Text(record['fileName'] as String),
                content: SizedBox(
                    width: 620,
                    height: 390,
                    child: ext == 'pdf'
                        ? content
                        : SingleChildScrollView(child: content)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ],
              ));
    } catch (e) {
      _notice('لم تُفتح المعاينة: ${describeError(e)}');
    }
  }

  Future<void> _archive(Map<String, dynamic> item) async {
    if (!widget.canManage || busy || error != null) return;
    final toArchive = item['archived'] != true;
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(toArchive ? 'أرشفة المرفق؟' : 'استعادة المرفق؟'),
                content: const Text('تُحفظ بيانات الملف ومصدره دون حذف. '
                    'يمكن استعادته من قائمة المرفقات المؤرشفة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد')),
                ]));
    if (confirmed != true || !mounted) return;
    final updated = [
      for (final row in records)
        if (row['id'] == item['id'])
          <String, dynamic>{
            ...row,
            'archived': toArchive,
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          }
        else
          row
    ];
    await _commit(updated);
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final current = LessonAttachments.forLesson(records, widget.lessonId,
        archived: showArchived);
    final used =
        records.fold<int>(0, (sum, row) => sum + (row['bytes'] as int));
    return Scaffold(
      appBar: AcademyAppBar(title: const Text('مرفقات الدرس'), actions: [
        IconButton(
            tooltip: 'إعادة تحميل المرفقات',
            onPressed: busy ? null : () => setState(_load),
            icon: const Icon(Icons.refresh_outlined)),
      ]),
      floatingActionButton: autoHideFab(error != null || !widget.canManage
          ? null
          : FloatingActionButton.extended(
              onPressed: busy ? null : _add,
              icon: const Icon(Icons.add),
              label: const Text('إرفاق ملف'))),
      body: SafeArea(
          child: error != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: SelectableText(error!)))
              : HorizonListView.children(
                  padding: const EdgeInsets.all(16),
                  children: [
                      HorizonPanel(
                          padding: EdgeInsets.zero,
                          variant: HorizonPanelVariant.filled,
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(lesson?['title']?.toString() ?? 'درس',
                                        style: theme.textTheme.titleLarge),
                                    const SizedBox(height: 8),
                                    const Text(
                                        'مرفقات محلية فقط — PDF أو صور أو نصوص. '
                                        'لا تُرسل إلى الإنترنت تلقائياً، ويمكن تصدير نسخة منها.'),
                                    if (!widget.canManage)
                                      const Text(
                                          'وضع القراءة: يمكن المعاينة والتصدير. '
                                          'تعديل المرفقات متاح من شاشة تحرير المناهج فقط.'),
                                    const SizedBox(height: 8),
                                    Text(
                                        'سعة مستخدمة: ${(used / 1048576).toStringAsFixed(1)} من 20 ميجابايت.'),
                                    if (busy) const LinearProgressIndicator(),
                                  ]))),
                      const SizedBox(height: 12),
                      SwitchListTile(
                          value: showArchived,
                          title: const Text('عرض المرفقات المؤرشفة'),
                          onChanged: (v) => setState(() => showArchived = v)),
                      if (current.isEmpty)
                        HorizonEmptyState(
                            icon: Icons.folder_open_outlined,
                            title: 'لا توجد مرفقات في هذا العرض',
                            body:
                                'يمكنك إرفاق ملف محلي محفوظ أو استعادة مرفق مؤرشف.'),
                      for (final row in current)
                        HorizonListRow(
                            leading: const Icon(Icons.attach_file_outlined),
                            title: Text(row['fileName'] as String),
                            subtitle: Text(
                                '${((row['bytes'] as int) / 1024).toStringAsFixed(1)} KB · '
                                '${row['sourceVersion'] == lesson?['updatedAt'] ? 'إصدار الدرس الحالي' : 'مرفق من نسخة سابقة'}'),
                            trailing: Wrap(children: [
                              IconButton(
                                  onPressed: busy ? null : () => _preview(row),
                                  tooltip: 'معاينة المرفق',
                                  icon: const Icon(Icons.visibility_outlined)),
                              IconButton(
                                  onPressed: busy ? null : () => _saveFile(row),
                                  tooltip: 'تصدير الملف',
                                  icon: const Icon(Icons.download_outlined)),
                              if (widget.canManage)
                                IconButton(
                                    onPressed:
                                        busy ? null : () => _archive(row),
                                    tooltip: row['archived'] == true
                                        ? 'استعادة'
                                        : 'أرشفة',
                                    icon: Icon(row['archived'] == true
                                        ? Icons.restore_outlined
                                        : Icons.archive_outlined)),
                            ])),
                      const SizedBox(height: 100),
                    ])),
    );
  }
}
