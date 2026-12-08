import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/horizon_info_chip.dart';
import 'widgets/academy_snow_scope.dart';
import 'package:file_picker/file_picker.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
      // The licence, block and export rules are checked on the bytes
      // themselves, not only by hiding the button.
      final bytes = LessonAttachments.open(record,
          editor: widget.canManage, action: LessonAttachments.download);
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ نسخة من مرفق الدرس',
          fileName: record['fileName'] as String,
          type: FileType.custom,
          allowedExtensions: [record['extension'] as String],
          bytes: bytes);
      if (path != null) _notice('تم تصدير المرفق إلى الموقع الذي اخترته');
    } catch (e) {
      _notice('تعذر تصدير الملف: ${_reason(e)}');
    }
  }

  Future<void> _preview(Map<String, dynamic> record) async {
    try {
      final bytes = LessonAttachments.open(record,
          editor: widget.canManage, action: LessonAttachments.preview);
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
      _notice('لم تُفتح المعاينة: ${_reason(e)}');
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
    try {
      final changed = LessonAttachments.setArchived(item, toArchive);
      await _commit(
          [for (final row in records) row['id'] == item['id'] ? changed : row]);
    } catch (e) {
      _notice(_reason(e));
    }
  }

  String _reason(Object e) => e is StateError
      ? e.message
      : e is FormatException
          ? e.message
          : describeError(e);

  Future<void> _replaceRow(Map<String, dynamic> row,
      Map<String, dynamic> Function(Map<String, dynamic>) change) async {
    try {
      final changed = change(row);
      await _commit(
          [for (final r in records) r['id'] == row['id'] ? changed : r]);
    } catch (e) {
      _notice('لم يُحفظ التغيير: ${_reason(e)}');
    }
  }

  Future<void> _editDetails(Map<String, dynamic> row) async {
    if (!widget.canManage || busy || error != null) return;
    final description =
        TextEditingController(text: row['description']?.toString() ?? '');
    final note =
        TextEditingController(text: row['licenseNote']?.toString() ?? '');
    var license = LessonAttachments.licenseOf(row);
    var allowDownload = LessonAttachments.allowsDownload(row);
    String? problem;
    try {
      final next = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [description, note],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: const Text('وصف المرفق وترخيصه'),
                        content: SizedBox(
                            width: 560,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  TextField(
                                      controller: description,
                                      maxLines: 3,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            LessonAttachments.maxDescription)
                                      ],
                                      decoration: const InputDecoration(
                                          labelText: 'وصف المرفق للطالب')),
                                  const SizedBox(height: 8),
                                  AcademySelectField<String>(
                                      label: 'الترخيص',
                                      icon: Icons.copyright_outlined,
                                      value: license,
                                      options: LessonAttachments.licenses,
                                      onChanged: (v) =>
                                          update(() => license = v ?? license)),
                                  const SizedBox(height: 8),
                                  TextField(
                                      controller: note,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            LessonAttachments.maxLicenseNote)
                                      ],
                                      decoration: const InputDecoration(
                                          labelText:
                                              'المصدر أو صاحب الإذن ومرجعه')),
                                  SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      value: allowDownload,
                                      title: const Text(
                                          'السماح للطالب بتصدير نسخة'),
                                      subtitle: const Text(
                                          'عند الإيقاف يُعرض الملف داخل التطبيق فقط ولا يُتاح تصديره. '
                                          'هذا لا يمنع التقاط الشاشة أو تصويرها، وليس حماية تقنية من النسخ.'),
                                      onChanged: (v) =>
                                          update(() => allowDownload = v)),
                                  if (license == 'unknown')
                                    const Text(
                                        'ما دام الترخيص غير محدد لا يُفتح المرفق للطلاب.'),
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
                                  Navigator.pop(
                                      ctx,
                                      LessonAttachments.withDetails(row,
                                          description: description.text,
                                          license: license,
                                          licenseNote: note.text,
                                          allowDownload: allowDownload));
                                } catch (e) {
                                  update(() => problem = _reason(e));
                                }
                              },
                              child: const Text('حفظ البيانات')),
                        ],
                      ))));
      if (next == null || !mounted) return;
      await _replaceRow(row, (_) => next);
    } finally {
      description.dispose();
      note.dispose();
    }
  }

  Future<void> _toggleBlock(Map<String, dynamic> row) async {
    if (!widget.canManage || busy || error != null) return;
    if (LessonAttachments.isBlocked(row)) {
      final ok = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('رفع الحجب عن المرفق؟'),
                  content: Text(
                      'سبب الحجب المسجل: ${row['blockReason']}\nسيُتاح المرفق للطلاب إن كان ترخيصه محددًا.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('رفع الحجب')),
                  ]));
      if (ok == true && mounted) {
        await _replaceRow(row, (r) => LessonAttachments.unblock(r));
      }
      return;
    }
    final reason = TextEditingController();
    String? problem;
    try {
      final blocked = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [reason],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                          title: const Text('حجب المرفق عن الطلاب'),
                          content: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                    'يبقى الملف محفوظًا ويراه المحررون للمراجعة، ولا يفتحه الطلاب ولا يدخل حزم الدراسة.'),
                                TextField(
                                    controller: reason,
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(300)
                                    ],
                                    decoration: const InputDecoration(
                                        labelText: 'سبب الحجب *')),
                                if (problem != null)
                                  Text(problem!,
                                      style: TextStyle(
                                          color:
                                              Theme.of(ctx).colorScheme.error)),
                              ]),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('إلغاء')),
                            FilledButton(
                                onPressed: () {
                                  try {
                                    Navigator.pop(
                                        ctx,
                                        LessonAttachments.block(row,
                                            reason: reason.text));
                                  } catch (e) {
                                    update(() => problem = _reason(e));
                                  }
                                },
                                child: const Text('حجب')),
                          ]))));
      if (blocked == null || !mounted) return;
      await _replaceRow(row, (_) => blocked);
    } finally {
      reason.dispose();
    }
  }

  Future<void> _replaceFile(Map<String, dynamic> row) async {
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
      final result = LessonAttachments.replace(row,
          id: 'attachment_${DateTime.now().microsecondsSinceEpoch}',
          lesson: lesson!,
          fileName: chosen.name,
          data: chosen.bytes!);
      await _commit([
        for (final r in records) r['id'] == row['id'] ? result.archived : r,
        result.current,
      ]);
    } catch (e) {
      _notice('تعذر استبدال المرفق: ${_reason(e)}');
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    // Learners only ever list live attachments; the guard refuses the rest.
    final current = LessonAttachments.forLesson(records, widget.lessonId,
        archived: widget.canManage && showArchived);
    final learnerVisible = [
      for (final row in LessonAttachments.forLesson(records, widget.lessonId))
        if (LessonAttachments.accessIssue(row,
                editor: false, action: LessonAttachments.preview) ==
            null)
          row
    ].length;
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
                                          'وضع القراءة: تُفتح المرفقات المرخّصة غير المحجوبة فقط. '
                                          'تعديل المرفقات متاح من شاشة تحرير المناهج فقط.'),
                                    if (widget.canManage)
                                      Text(
                                          'يفتحها الطلاب: $learnerVisible من ${LessonAttachments.forLesson(records, widget.lessonId).length}. '
                                          'لا يُفتح للطلاب مرفق محجوب أو بلا ترخيص محدد.'),
                                    const SizedBox(height: 8),
                                    Text(
                                        'سعة مستخدمة: ${(used / 1048576).toStringAsFixed(1)} من 20 ميجابايت.'),
                                    if (busy) const LinearProgressIndicator(),
                                  ]))),
                      const SizedBox(height: 12),
                      if (widget.canManage)
                        SwitchListTile(
                            value: showArchived,
                            title: const Text(
                                'عرض المرفقات المؤرشفة والنسخ السابقة'),
                            onChanged: (v) => setState(() => showArchived = v)),
                      if (current.isEmpty)
                        HorizonEmptyState(
                            icon: Icons.folder_open_outlined,
                            title: 'لا توجد مرفقات في هذا العرض',
                            body: widget.canManage
                                ? 'يمكنك إرفاق ملف محلي محفوظ أو استعادة مرفق مؤرشف.'
                                : 'لم يُضف المؤلف مرفقات لهذا الدرس بعد.'),
                      for (final row in current) _row(row),
                      const SizedBox(height: 100),
                    ])),
    );
  }

  Widget _row(Map<String, dynamic> row) {
    final previewIssue = LessonAttachments.accessIssue(row,
        editor: widget.canManage, action: LessonAttachments.preview);
    final downloadIssue = LessonAttachments.accessIssue(row,
        editor: widget.canManage, action: LessonAttachments.download);
    final learnerIssue = LessonAttachments.accessIssue(row,
        editor: false, action: LessonAttachments.preview);
    final license = LessonAttachments.licenseOf(row);
    final description = row['description']?.toString() ?? '';
    return HorizonListRow(
        leading: Icon(previewIssue != null
            ? Icons.lock_outline
            : LessonAttachments.isBlocked(row)
                ? Icons.block_outlined
                : Icons.attach_file_outlined),
        title: Text(row['fileName'] as String),
        isThreeLine: true,
        subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (description.isNotEmpty) Text(description),
              Text('${((row['bytes'] as int) / 1024).toStringAsFixed(1)} KB · '
                  'النسخة ${LessonAttachments.versionOf(row)} · '
                  '${row['sourceVersion'] == lesson?['updatedAt'] ? 'إصدار الدرس الحالي' : 'مرفق من نسخة سابقة للدرس'}'),
              Text('الترخيص: ${LessonAttachments.licenses[license]}'
                  '${(row['licenseNote']?.toString() ?? '').isEmpty ? '' : ' — ${row['licenseNote']}'}'),
              if (previewIssue != null)
                Text(previewIssue,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error))
              else if (downloadIssue != null)
                Text(downloadIssue),
              if (widget.canManage && learnerIssue != null)
                HorizonInfoChip(
                    avatar: const Icon(Icons.visibility_off_outlined, size: 16),
                    label: Text('لا يراه الطلاب: $learnerIssue')),
            ]),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (previewIssue == null)
            IconButton(
                onPressed: busy ? null : () => _preview(row),
                tooltip: 'معاينة المرفق',
                icon: const Icon(Icons.visibility_outlined)),
          if (downloadIssue == null)
            IconButton(
                onPressed: busy ? null : () => _saveFile(row),
                tooltip: 'تصدير الملف',
                icon: const Icon(Icons.download_outlined)),
          if (widget.canManage)
            PopupMenuButton<String>(
                tooltip: 'إجراءات المرفق',
                enabled: !busy,
                onSelected: (action) => switch (action) {
                      'details' => _editDetails(row),
                      'block' => _toggleBlock(row),
                      'replace' => _replaceFile(row),
                      _ => _archive(row),
                    },
                itemBuilder: (_) => [
                      if (row['archived'] != true) ...[
                        const PopupMenuItem(
                            value: 'details', child: Text('الوصف والترخيص')),
                        PopupMenuItem(
                            value: 'block',
                            child: Text(LessonAttachments.isBlocked(row)
                                ? 'رفع الحجب'
                                : 'حجب عن الطلاب')),
                        const PopupMenuItem(
                            value: 'replace',
                            child: Text('استبدال بنسخة جديدة')),
                      ],
                      if (!LessonAttachments.isSuperseded(row))
                        PopupMenuItem(
                            value: 'archive',
                            child: Text(
                                row['archived'] == true ? 'استعادة' : 'أرشفة')),
                    ]),
        ]));
  }
}
