import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/storage/local_store.dart';
import '../../core/home/home_resume.dart';
import '../../core/content/book_file_importer.dart';
import 'platform/pdf_view.dart';

import '../../core/errors/academy_error_text.dart';

class LocalFilesScreen extends StatefulWidget {
  const LocalFilesScreen(
      {super.key,
      required this.store,
      this.pdfOnly = false,
      this.initialFileId});
  final LocalStore store;
  final bool pdfOnly;

  /// Opens one previously saved PDF after the list is loaded.
  final String? initialFileId;
  @override
  State<LocalFilesScreen> createState() => _LocalFilesScreenState();
}

class _LocalFilesScreenState extends State<LocalFilesScreen> {
  static const key = 'library_local_files_v1';
  List<Map<String, dynamic>> files = [];
  Map<String, Map<String, dynamic>> pdfBookmarks = {};
  bool pdfBookmarksUnreadable = false;
  String? raw, error;
  bool busy = false;
  String query = '';
  Future<void> _pdfBookmarkQueue = Future<void>.value();
  @override
  void initState() {
    super.initState();
    _load();
    if (widget.initialFileId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || error != null) return;
        final matching = files
            .where((f) =>
                f['id'] == widget.initialFileId && f['extension'] == 'pdf')
            .toList();
        if (matching.length == 1) {
          _open(matching.single);
        } else {
          notify('لم يعد ملف PDF المحفوظ موجودًا على هذا الجهاز.');
        }
      });
    }
  }

  void _load() {
    try {
      files = widget.store.readRecords(key);
      for (final f in files) {
        if (f['id'] is! String ||
            f['name'] is! String ||
            f['data'] is! String ||
            f['size'] is! int) {
          throw const FormatException('بيانات ملف غير صالحة');
        }
      }
      raw = widget.store.read(key);
      // Broken bookmarks never prevent the owner from opening the source file.
      try {
        final bookmarks = widget.store.readRecords(HomeResume.key);
        final problems = HomeResume.validate(bookmarks);
        if (problems.isNotEmpty) throw FormatException(problems.first);
        pdfBookmarks = {
          for (final b in bookmarks)
            if (b['kind'] == 'pdf') b['contentId'].toString(): b
        };
        pdfBookmarksUnreadable = false;
      } catch (_) {
        pdfBookmarks = {};
        pdfBookmarksUnreadable = true;
      }
      error = null;
    } catch (e) {
      error = 'تعذر قراءة الملفات دون تغيير بياناتك: ${describeError(e)}';
    }
  }

  void notify(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<void> _upload() async {
    if (busy || error != null) return;
    setState(() => busy = true);
    try {
      final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: widget.pdfOnly ? ['pdf'] : ['pdf', 'txt', 'md'],
          withData: true);
      if (result == null) return;
      final f = result.files.single;
      final bytes = f.bytes;
      if (bytes == null ||
          bytes.isEmpty ||
          bytes.length > BookFileImporter.maxBytes) {
        throw const FormatException(
            'الحد الأقصى 15 ميغابايت، والملف لا يكون فارغًا');
      }
      if (files.fold<int>(0, (s, f) => s + (f['size'] as int)) + bytes.length >
          60 * 1024 * 1024) {
        throw const FormatException(
            'مساحة الملفات المحلية تجاوزت 60 ميغابايت؛ صدّر الملفات قبل إضافة المزيد');
      }
      final ext = f.name.split('.').last.toLowerCase();
      if (!['pdf', 'txt', 'md'].contains(ext)) {
        throw const FormatException('صيغة غير مدعومة');
      }
      if (ext == 'pdf' &&
          (bytes.length < 5 ||
              ascii.decode(bytes.take(5).toList(), allowInvalid: true) !=
                  '%PDF-')) {
        throw const FormatException('توقيع PDF غير صالح');
      }
      String text = '', warning = '';
      try {
        final extracted = BookFileImporter.extract(f.name, bytes);
        text = extracted.text;
        warning = extracted.warnings.join('\n');
        if (text.length > 500000) {
          text = text.substring(0, 500000);
          warning += '\nالنص المعروض محدود؛ الملف الأصلي محفوظ كاملًا.';
        }
      } catch (e) {
        if (ext != 'pdf') rethrow;
        warning =
            'تعذر استخراج نص من هذا الملف. قد يكون مصورًا أو محميًا؛ المعاينة الأصلية محفوظة. لا يُدّعى إجراء OCR.';
      }
      final item = <String, dynamic>{
        'id': 'file_${DateTime.now().microsecondsSinceEpoch}',
        'name': f.name,
        'size': bytes.length,
        'data': base64Encode(bytes),
        'text': text,
        'warning': warning,
        'extension': ext,
        'createdAt': DateTime.now().toUtc().toIso8601String()
      };
      await widget.store.writeRecordsBatch({
        key: [...files, item]
      }, expectedRaw: {
        key: raw
      });
      if (mounted) setState(_load);
      notify('حُفظ الملف الأصلي على هذا الجهاز');
    } catch (e) {
      notify('لم يُحفظ الملف: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _download(Map<String, dynamic> f) async {
    try {
      await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ الملف الأصلي',
          fileName: f['name'],
          bytes: base64Decode(f['data']),
          type: FileType.custom,
          allowedExtensions: [f['extension']]);
    } catch (e) {
      notify('تعذر التنزيل: ${describeError(e)}');
    }
  }

  /// Commit each rendered page in order; do not overwrite other bookmarks
  /// with a stale list. The PDF bytes and source records are never rewritten.
  void _recordPdfPage(Map<String, dynamic> file, int pageIndex, int count) {
    _pdfBookmarkQueue = _pdfBookmarkQueue.then((_) async {
      final previousRaw = widget.store.read(HomeResume.key);
      final previous = widget.store.readRecords(HomeResume.key);
      final issues = HomeResume.validate(previous);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      final id = file['id'] as String;
      final old = previous.where((p) => p['id'] == 'pdf::$id').toList();
      if (old.length == 1 &&
          old.single['position'] == pageIndex + 1 &&
          old.single['total'] == count) {
        return;
      }
      final name = file['name'].toString().trim();
      final title = name.length > 160 ? name.substring(0, 160) : name;
      final updated = HomeResume.upsert(previous,
          kind: 'pdf',
          contentId: id,
          title: title,
          position: pageIndex + 1,
          total: count,
          now: DateTime.now());
      await widget.store.writeRecordsBatch({HomeResume.key: updated},
          expectedRaw: {HomeResume.key: previousRaw});
      if (mounted) {
        setState(() {
          pdfBookmarks[id] = updated.singleWhere((p) => p['id'] == 'pdf::$id');
        });
      }
    }).catchError((Object e) {
      notify('تعذر حفظ صفحة PDF؛ بقي ملفك دون تغيير: ${describeError(e)}');
    });
  }

  Future<void> _open(Map<String, dynamic> f) async {
    try {
      final bytes = base64Decode(f['data']);
      var savedIndex = 0;
      var canBookmark = f['extension'] == 'pdf';
      if (canBookmark) {
        try {
          final bookmarks = widget.store.readRecords(HomeResume.key);
          final issues = HomeResume.validate(bookmarks);
          if (issues.isNotEmpty) throw FormatException(issues.first);
          final matching =
              bookmarks.where((b) => b['id'] == 'pdf::${f['id']}').toList();
          if (matching.length == 1) {
            savedIndex = (matching.single['position'] as int) - 1;
          }
        } catch (e) {
          canBookmark = false;
          notify(
              'نقاط المتابعة غير قابلة للقراءة؛ سنفتح الملف دون تعديلها: ${describeError(e)}');
        }
      }
      await Navigator.of(context).push(MaterialPageRoute(
          builder: (ctx) => DefaultTabController(
              length: f['extension'] == 'pdf' ? 2 : 1,
              child: Scaffold(
                  appBar: AcademyAppBar(
                      title: Text(f['name']),
                      actions: [
                        IconButton(
                            tooltip: 'تنزيل الأصل',
                            onPressed: () => _download(f),
                            icon: const Icon(Icons.download))
                      ],
                      bottom: TabBar(tabs: [
                        if (f['extension'] == 'pdf')
                          const Tab(text: 'الملف الأصلي'),
                        const Tab(text: 'النص')
                      ])),
                  body: TabBarView(children: [
                    if (f['extension'] == 'pdf')
                      pdfView(bytes,
                          initialPage: savedIndex < 0 ? 0 : savedIndex,
                          onPageChanged: canBookmark
                              ? (page, total) => _recordPdfPage(f, page, total)
                              : null),
                    SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if ((f['warning'] as String).isNotEmpty)
                                Text(f['warning'],
                                    style: TextStyle(
                                        color:
                                            Theme.of(ctx).colorScheme.error)),
                              const SizedBox(height: 16),
                              SelectableText(
                                  (f['text'] as String).isEmpty
                                      ? 'لا يوجد نص قابل للاستخراج.'
                                      : f['text'],
                                  style: const TextStyle(height: 1.9))
                            ]))
                  ])))));
      if (mounted) setState(_load);
    } catch (e) {
      notify('تعذر فتح الملف: ${describeError(e)}');
    }
  }

  String _progressLabel(Map<String, dynamic> file) {
    final point = pdfBookmarks[file['id']];
    if (point == null) return '';
    return '\nاستكمال القراءة: صفحة ${point['position']} من ${point['total']}';
  }

  @override
  Widget build(BuildContext context) {
    final found = files
        .where((f) =>
            (!widget.pdfOnly || f['extension'] == 'pdf') &&
            (f['name'] as String).toLowerCase().contains(query.toLowerCase()))
        .toList();
    return Scaffold(
        appBar: AcademyAppBar(
            title:
                Text(widget.pdfOnly ? 'قارئ PDF' : 'الكتب والملفات المحفوظة')),
        floatingActionButton: autoHideFab(error != null
            ? null
            : FloatingActionButton.extended(
                onPressed: busy ? null : _upload,
                icon: busy
                    ? const CircularProgressIndicator()
                    : const Icon(Icons.upload_file),
                label: Text(widget.pdfOnly ? 'إضافة PDF' : 'تحميل كتاب'))),
        body: error != null
            ? Center(child: Text(error!))
            : Column(children: [
                Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(widget.pdfOnly
                        ? 'قارئ PDF محلي. اضغط على ملف لعرض صفحاته والتكبير والتنقل. الملف لا يُرفع إلى الإنترنت.'
                        : 'PDF وTXT وMD · الأصل محفوظ محليًا على جهازك، وليس في حساب سحابي. صدّر ملفاتك قبل مسح بيانات المتصفح. حمّل فقط محتوى يحق لك استخدامه.')),
                if (pdfBookmarksUnreadable)
                  const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Text('تعذر قراءة نقاط متابعة PDF؛ الملفات متاحة '
                          'لكن لن يُستبدل سجل المتابعة قبل إصلاحه.')),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        decoration: const InputDecoration(
                            labelText: 'بحث باسم الكتاب',
                            prefixIcon: Icon(Icons.search)),
                        onChanged: (v) => setState(() => query = v))),
                Expanded(
                    child: found.isEmpty
                        ? const Center(
                            child:
                                Text('لا توجد ملفات مطابقة. ابدأ بتحميل كتاب.'))
                        : HorizonListView.builder(
                            itemCount: found.length,
                            itemBuilder: (ctx, i) {
                              final f = found[i];
                              return HorizonPanel(
                                  padding: EdgeInsets.zero,
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 8),
                                  child: HorizonListRow(
                                      leading: const Icon(Icons.picture_as_pdf),
                                      title: Text(f['name']),
                                      subtitle: Text(
                                          '${((f['size'] as int) / 1024).toStringAsFixed(1)} KB · ${f['createdAt']}'
                                          '${_progressLabel(f)}'),
                                      onTap: () => _open(f),
                                      trailing: IconButton(
                                          tooltip: 'تنزيل الملف',
                                          icon: const Icon(Icons.download),
                                          onPressed: () => _download(f))));
                            }))
              ]));
  }
}
