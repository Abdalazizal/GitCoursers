import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:file_picker/file_picker.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';
import '../../core/content/book_layout.dart';
import '../../core/content/published_book_content.dart';
import '../../core/content/book_pdf_export.dart';
import '../../core/content/book_restorer.dart';
import '../../core/storage/local_store.dart';
import 'book_reader_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Book publishing workspace. Edits are kept separate from original source.
class BookPublishingStudio extends StatefulWidget {
  const BookPublishingStudio({super.key, required this.store});
  final LocalStore store;
  @override
  State<BookPublishingStudio> createState() => _BookPublishingStudioState();
}

class _BookPublishingStudioState extends State<BookPublishingStudio> {
  final title = TextEditingController();
  final author = TextEditingController();
  final source = TextEditingController();
  final chapters = <BookChapter>[];
  String template = 'أكاديمي';
  bool busy = false;
  String? editingId;
  String? status;
  static const key = 'stage3_restored_books';
  late List<Map<String, dynamic>> books;
  @override
  void initState() {
    super.initState();
    try {
      books = widget.store.readRecords(key);
    } catch (_) {
      books = [];
      status = 'تعذرت قراءة الكتب المحفوظة؛ لن يُسمح بالحفظ حتى إصلاح التخزين.';
    }
  }

  @override
  void dispose() {
    title.dispose();
    author.dispose();
    source.dispose();
    super.dispose();
  }

  bool get storageHealthy =>
      status == null || !status!.startsWith('تعذرت قراءة');
  void message(String value) {
    if (mounted) setState(() => status = value);
  }

  void openBook(Map<String, dynamic> book) {
    setState(() {
      editingId = book['id']?.toString();
      title.text = (book['field0'] ?? book['title'] ?? '').toString();
      author.text = (book['field2'] ?? '').toString();
      source.text = (book['sourceText'] ?? '').toString();
      template = (book['layoutTemplate'] ?? 'أكاديمي').toString();
      chapters
        ..clear()
        ..addAll(PublishedBookContent.read(book));
      status = 'تم فتح نسخة محفوظة؛ الأصل محفوظ منفصلاً.';
    });
  }

  void structure() {
    try {
      final restored = BookRestorer.restore(
          title: title.text,
          author: author.text,
          source: source.text,
          includeStudyPrompts: false);
      setState(() {
        chapters
          ..clear()
          ..addAll(BookLayout.parse(restored.markdown));
        status = restored.warnings.isEmpty
            ? 'تم تنظيم النص. راجع الفصول قبل النشر.'
            : restored.warnings.join(' | ');
      });
    } catch (e) {
      message('تعذر التنظيم: ${describeError(e)}');
    }
  }

  Future<void> editChapter(int index) async {
    final heading = TextEditingController(text: chapters[index].heading);
    final body = TextEditingController(text: chapters[index].body);
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [heading, body],
              child: AlertDialog(
                  title: const Text('تحرير الفصل'),
                  content: SizedBox(
                      width: 650,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: heading,
                            decoration: const InputDecoration(
                                labelText: 'عنوان الفصل')),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.long)
                            ],
                            controller: body,
                            minLines: 8,
                            maxLines: 15,
                            decoration: const InputDecoration(
                                labelText: 'المحتوى',
                                border: OutlineInputBorder())),
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('اعتماد'))
                  ])));
      if (accepted == true && heading.text.trim().isNotEmpty && mounted) {
        setState(() => chapters[index] =
            BookChapter(heading: heading.text.trim(), body: body.text));
      }
    } finally {
      heading.dispose();
      body.dispose();
    }
  }

  String get output => BookLayout.compose(chapters,
      title: title.text, author: author.text, template: template);
  Future<void> save() async {
    if (!storageHealthy) {
      message('التخزين غير قابل للقراءة؛ الحفظ معطل لحماية البيانات');
      return;
    }
    if (title.text.trim().isEmpty || chapters.isEmpty) {
      message('أدخل عنواناً ونظّم فصلاً واحداً على الأقل');
      return;
    }
    final id = editingId ?? DateTime.now().microsecondsSinceEpoch.toString();
    final entry = <String, dynamic>{
      'id': id,
      'title': title.text.trim(),
      'updatedAt': DateTime.now().toIso8601String(),
      'field0': title.text.trim(),
      'field1': output,
      'field2': author.text.trim(),
      'field3': 'تمت المراجعة يدوياً في استوديو النشر',
      'sourceText': source.text,
      'layoutTemplate': template,
      'chapterCount': chapters.length,
      'chapters': [
        for (final part in chapters)
          {'heading': part.heading, 'body': part.body}
      ],
      'processingMethod': 'local_book_publishing_v3_10',
    };
    final next = [...books];
    final index = next.indexWhere((b) => b['id']?.toString() == id);
    if (index < 0) {
      next.insert(0, entry);
    } else {
      next[index] = {...next[index], ...entry};
    }
    try {
      await widget.store.writeRecords(key, next);
      if (mounted) {
        setState(() {
          books = next;
          editingId = id;
          status = 'تم حفظ الكتاب والأصل النصي محلياً.';
        });
      }
    } catch (e) {
      message('فشل الحفظ: ${describeError(e)}');
    }
  }

  Future<void> export(bool pdf) async {
    if (title.text.trim().isEmpty || chapters.isEmpty) {
      message('نظّم الكتاب أولاً');
      return;
    }
    setState(() => busy = true);
    try {
      final bytes = pdf
          ? await BookPdfExport.render(output, template: template)
          : utf8.encode(output);
      final name =
          'smart_horizons_book_${DateTime.now().millisecondsSinceEpoch}.${pdf ? 'pdf' : 'md'}';
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ الكتاب',
          fileName: name,
          type: FileType.custom,
          allowedExtensions: [pdf ? 'pdf' : 'md'],
          bytes: bytes);
      message(path == null
          ? 'تم إلغاء عملية الحفظ أو لم يؤكدها النظام'
          : pdf
              ? 'تم تصدير PDF كصفحات مصورة تدعم العربية؛ النص داخله غير قابل للبحث.'
              : 'تم تصدير Markdown.');
    } catch (e) {
      message('فشل التصدير: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(title: const Text('استوديو إنتاج الكتب')),
        body: HorizonListView.children(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                  'تنسيق ومراجعة وتصدير الكتب دون تغيير المصدر الأصلي بصمت. النصوص العلمية تتطلب مراجعة بشرية.'),
              if (status != null)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(status!)),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final book in books.take(12)) ...[
                  ActionChip(
                      label: Text('تحرير: ${(book['title'] ?? 'كتاب')}'),
                      onPressed: () => openBook(book)),
                  ActionChip(
                      avatar: const Icon(Icons.menu_book_outlined, size: 18),
                      label: Text('قراءة: ${(book['title'] ?? 'كتاب')}'),
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => BookReaderScreen(
                                  store: widget.store,
                                  bookId: book['id'].toString())))),
                ],
              ]),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: title,
                  decoration: const InputDecoration(labelText: 'عنوان الكتاب')),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: author,
                  decoration: const InputDecoration(labelText: 'المؤلف')),
              AcademySelectField<String>(
                  label: 'قالب التصميم',
                  icon: Icons.auto_awesome_outlined,
                  value: template,
                  options: const {
                    'أكاديمي': 'أكاديمي',
                    'بحثي': 'بحثي',
                    'مذكرة': 'مذكرة',
                    'ليلي': 'ليلي'
                  },
                  onChanged: (v) {
                    if (v != null) setState(() => template = v);
                  }),
              const SizedBox(height: 12),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.long)
                  ],
                  controller: source,
                  minLines: 5,
                  maxLines: 10,
                  decoration: const InputDecoration(
                      labelText: 'النص الأصلي (محفوظ دون تعديل)',
                      border: OutlineInputBorder())),
              const SizedBox(height: 8),
              HorizonFlow(spacing: 8, children: [
                FilledButton.icon(
                    onPressed: structure,
                    icon: const Icon(Icons.auto_fix_high),
                    label: const Text('اكتشاف الفصول')),
                OutlinedButton.icon(
                    onPressed: () => setState(() => chapters
                        .add(const BookChapter(heading: 'فصل جديد', body: ''))),
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة فصل')),
                FilledButton.tonalIcon(
                    onPressed: storageHealthy ? save : null,
                    icon: const Icon(Icons.save),
                    label: const Text('حفظ نسخة')),
              ]),
              const Divider(),
              Text('الفهرس القابل للتحرير (${chapters.length})',
                  style: Theme.of(context).textTheme.titleLarge),
              for (var i = 0; i < chapters.length; i++)
                HorizonListRow(
                    title: Text(chapters[i].heading),
                    subtitle: Text(chapters[i].body,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => editChapter(i),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                          tooltip: 'لأعلى',
                          onPressed: i == 0
                              ? null
                              : () => setState(() {
                                    final item = chapters.removeAt(i);
                                    chapters.insert(i - 1, item);
                                  }),
                          icon: const Icon(Icons.arrow_upward)),
                      IconButton(
                          tooltip: 'لأسفل',
                          onPressed: i == chapters.length - 1
                              ? null
                              : () => setState(() {
                                    final item = chapters.removeAt(i);
                                    chapters.insert(i + 1, item);
                                  }),
                          icon: const Icon(Icons.arrow_downward)),
                      IconButton(
                          tooltip: 'حذف الفصل من النسخة المحررة',
                          onPressed: () => setState(() => chapters.removeAt(i)),
                          icon: const Icon(Icons.delete_outline)),
                    ])),
              const Divider(),
              Text('المعاينة والمقارنة',
                  style: Theme.of(context).textTheme.titleLarge),
              SizedBox(
                  height: 360,
                  child: Row(children: [
                    Expanded(
                        child: HorizonPanel(
                            padding: EdgeInsets.zero,
                            child: HorizonListView.children(
                                padding: const EdgeInsets.all(12),
                                children: [
                                  const Text('الأصل'),
                                  SelectableText(source.text)
                                ]))),
                    Expanded(
                        child: HorizonPanel(
                            padding: EdgeInsets.zero,
                            child: HorizonListView.children(
                                padding: const EdgeInsets.all(12),
                                children: [
                                  const Text('النسخة المنسقة'),
                                  SelectableText(chapters.isEmpty ? '' : output)
                                ]))),
                  ])),
              HorizonFlow(spacing: 8, children: [
                FilledButton.icon(
                    onPressed: busy ? null : () => export(true),
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('تصدير PDF عربي')),
                OutlinedButton.icon(
                    onPressed: busy ? null : () => export(false),
                    icon: const Icon(Icons.description),
                    label: const Text('تصدير Markdown')),
              ]),
              if (busy) const LinearProgressIndicator(),
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                      'تنبيه: PDF الحالي يستخدم صور صفحات للحفاظ على عرض العربية، ولا يدعم تحديد النص أو البحث فيه. القوالب أولية، والتصدير لا يرفع أي ملف إلى الإنترنت.')),
            ]),
      );
}
