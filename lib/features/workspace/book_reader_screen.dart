import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/content/book_layout.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/content/published_book_content.dart';
import '../../core/home/home_resume.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Chapter-based reading for *published local text books*. This is distinct
/// from external PDF files, which are not stored in this workspace.
class BookReaderScreen extends StatefulWidget {
  const BookReaderScreen(
      {super.key, required this.store, required this.bookId});
  final LocalStore store;
  final String bookId;
  @override
  State<BookReaderScreen> createState() => _BookReaderScreenState();
}

class _BookReaderScreenState extends State<BookReaderScreen> {
  List<BookChapter> chapters = [];
  String name = 'كتاب';
  String? error;
  int index = 0;
  bool saving = false;
  final ScrollController scroller = ScrollController();

  @override
  void initState() {
    super.initState();
    try {
      final rows = widget.store.readRecords('stage3_restored_books');
      final candidates = rows.where((r) => r['id'] == widget.bookId).toList();
      if (candidates.length != 1) throw const FormatException('Book not found');
      final item = candidates.single;
      chapters = PublishedBookContent.read(item);
      name = item['title']?.toString() ?? 'كتاب';
      if (chapters.isEmpty) throw const FormatException('Book has no chapters');
      final points = widget.store.readRecords(HomeResume.key);
      if (HomeResume.validate(points).isNotEmpty) {
        throw const FormatException('Invalid bookmarks');
      }
      final matching =
          points.where((r) => r['id'] == 'book::${widget.bookId}').toList();
      final saved = matching.isEmpty ? 1 : (matching.single['position'] as int);
      index = (saved - 1).clamp(0, chapters.length - 1).toInt();
    } catch (_) {
      error =
          'تعذر فتح الكتاب أو قراءة علامات المتابعة. لم تُحذف البيانات القديمة.';
    }
  }

  @override
  void dispose() {
    scroller.dispose();
    super.dispose();
  }

  Future<void> _bookmark(int chapter) async {
    if (saving || error != null) return;
    setState(() => saving = true);
    try {
      final beforeRaw = widget.store.read(HomeResume.key);
      final before = widget.store.readRecords(HomeResume.key);
      if (HomeResume.validate(before).isNotEmpty) {
        throw const FormatException('Invalid existing bookmarks');
      }
      final after = HomeResume.upsert(before,
          kind: 'book',
          contentId: widget.bookId,
          title: name,
          position: chapter + 1,
          total: chapters.length,
          now: DateTime.now());
      await widget.store.writeRecordsBatch({HomeResume.key: after},
          expectedRaw: {HomeResume.key: beforeRaw});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر حفظ موضع القراءة: ${describeError(e)}')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _to(int next) async {
    if (next < 0 || next >= chapters.length || saving) return;
    setState(() => index = next);
    if (scroller.hasClients) scroller.jumpTo(0);
    await _bookmark(next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AcademyAppBar(title: Text(name), actions: [
        IconButton(
            tooltip: 'حفظ موضع القراءة',
            onPressed: error != null || saving ? null : () => _bookmark(index),
            icon: const Icon(Icons.bookmark_add_outlined)),
      ]),
      body: error != null
          ? Center(
              child: Padding(
                  padding: const EdgeInsets.all(24), child: Text(error!)))
          : Column(children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Column(children: [
                    Text(
                        'الفصل ${index + 1} من ${chapters.length} • متابعة محفوظة محلياً',
                        style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                        value: (index + 1) / chapters.length, minHeight: 7),
                  ])),
              Expanded(
                  child: Scrollbar(
                      controller: scroller,
                      thumbVisibility: false,
                      child: HorizonListView.children(
                          controller: scroller,
                          padding: const EdgeInsets.all(20),
                          children: [
                            HorizonPanel(
                                padding: EdgeInsets.zero,
                                color: scheme.primaryContainer,
                                child: Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: Text(chapters[index].heading,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall,
                                        textAlign: TextAlign.center))),
                            const SizedBox(height: 18),
                            SelectableText(chapters[index].body,
                                textAlign: TextAlign.start,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.copyWith(height: 1.85)),
                            const SizedBox(height: 24),
                            const Text(
                                'هذه القراءة خاصة بالكتب النصية المنشورة داخل الأكاديمية. '
                                'ملفات PDF الخارجية لها مسار مختلف ولا يتم حفظ ملفها تلقائياً.'),
                          ]))),
              SafeArea(
                  top: false,
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        Expanded(
                            child: OutlinedButton.icon(
                                onPressed: saving || index == 0
                                    ? null
                                    : () => _to(index - 1),
                                icon: const Icon(Icons.chevron_right),
                                label: const Text('السابق'))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: FilledButton.icon(
                                onPressed:
                                    saving || index == chapters.length - 1
                                        ? null
                                        : () => _to(index + 1),
                                icon: const Icon(Icons.chevron_left),
                                label: const Text('التالي'))),
                      ]))),
            ]),
    );
  }
}
