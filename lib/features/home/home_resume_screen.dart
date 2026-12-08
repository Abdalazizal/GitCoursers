import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:convert';
import 'widgets/educational_tools_header.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../core/home/home_resume.dart';
import '../../core/storage/local_store.dart';
import '../../core/learning/learning_graph.dart';
import '../learning/learning_graph_screen.dart';
import '../workspace/book_reader_screen.dart';
import '../workspace/book_publishing_studio.dart';
import '../workspace/media_studio.dart';
import '../library/local_files_screen.dart';
import '../workspace/study_workspace.dart';

import '../../core/errors/academy_error_text.dart';

class HomeResumeScreen extends StatefulWidget {
  const HomeResumeScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<HomeResumeScreen> createState() => _HomeResumeScreenState();
}

class _HomeResumeScreenState extends State<HomeResumeScreen> {
  List<Map<String, dynamic>> points = [];
  String? error;
  bool saving = false;
  String searchText = '';
  String kindFilter = 'all';
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    try {
      points = widget.store.readRecords(HomeResume.key);
      final issues = HomeResume.validate(points);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      error = null;
    } catch (_) {
      error = 'تعذر قراءة نقاط التوقف. البيانات محمية من الاستبدال.';
    }
  }

  void _toast(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    }
  }

  String _collection(String kind) => switch (kind) {
        'lesson' => LearningGraph.key,
        'book' => 'stage3_restored_books',
        'lecture' => 'stage3_media_projects',
        _ => 'stage3_notes',
      };
  Future<void> _save(List<Map<String, dynamic>> next) async {
    if (saving || error != null) return;
    setState(() => saving = true);
    try {
      final issues = HomeResume.validate(next);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      final raw = widget.store.read(HomeResume.key);
      final live = widget.store.readRecords(HomeResume.key);
      if (HomeResume.validate(live).isNotEmpty ||
          jsonEncode(live) != jsonEncode(points)) {
        throw StateError(
            'تغيرت نقاط المتابعة في شاشة أخرى؛ حدّث القائمة أولاً');
      }
      await widget.store.writeRecordsBatch({HomeResume.key: next},
          expectedRaw: {HomeResume.key: raw});
      if (mounted) setState(() => points = next);
    } catch (e) {
      _toast('تعذر حفظ المرجع: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _newPoint() async {
    var kind = 'lesson';
    var selected = '';
    var sources = <Map<String, dynamic>>[];
    final offset = TextEditingController(text: '0');
    final total = TextEditingController(text: '100');
    bool readOk = true;
    void load() {
      try {
        sources = widget.store
            .readRecords(_collection(kind))
            .where((row) => row['id'] is String && row['title'] is String)
            .toList();
        if (kind == 'book') {
          // Keep older catalog bookmarks available. The published text reader
          // is activated only when the referenced ID belongs to that catalog.
          final ids = {for (final row in sources) row['id']};
          sources.addAll(widget.store.readRecords('stage3_books').where((row) =>
              row['id'] is String &&
              row['title'] is String &&
              !ids.contains(row['id'])));
        }
        readOk = true;
      } catch (_) {
        sources = [];
        readOk = false;
      }
      selected = sources.isEmpty ? '' : sources.first['id'].toString();
    }

    load();
    try {
      final ok = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [offset, total],
              child: StatefulBuilder(
                  builder: (ctx, change) => EducationalToolsDialog(
                          title: const Text('حفظ نقطة متابعة للمحتوى'),
                          content: SizedBox(
                              width: 480,
                              child: SingleChildScrollView(
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                    // PDF positions are sourced from the reader, never entered manually.
                                    AcademySelectField<String>(
                                        label: 'نوع المحتوى',
                                        icon: Icons.category_outlined,
                                        value: kind,
                                        options: {
                                          for (final e
                                              in HomeResume.kinds.entries)
                                            if (e.key != 'pdf') e.key: e.value
                                        },
                                        onChanged: (v) {
                                          if (v != null) {
                                            change(() {
                                              kind = v;
                                              load();
                                            });
                                          }
                                        }),
                                    const SizedBox(height: 10),
                                    if (!readOk)
                                      const Text(
                                          'تعذر قراءة مصادر هذا القسم. لم تُحذف بيانات.'),
                                    if (sources.isEmpty)
                                      const HorizonInlineEmpty(
                                          'لا توجد عناصر محفوظة من هذا النوع حتى الآن.'),
                                    if (sources.isNotEmpty)
                                      AcademySelectField<String>(
                                          label: 'المصدر',
                                          icon: Icons.source_outlined,
                                          value: selected,
                                          options: {
                                            for (final r in sources.take(200))
                                              r['id'].toString():
                                                  r['title'].toString()
                                          },
                                          onChanged: (v) {
                                            if (v != null) {
                                              change(() => selected = v);
                                            }
                                          }),
                                    const SizedBox(height: 10),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: offset,
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                            labelText: kind == 'book'
                                                ? 'الصفحة (قديم) أو الفصل (الكتاب المنشور)'
                                                : kind == 'lecture'
                                                    ? 'الثانية الحالية'
                                                    : 'الخطوة الحالية')),
                                    const SizedBox(height: 8),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: total,
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                            labelText: kind == 'book'
                                                ? 'إجمالي الصفحات أو الفصول'
                                                : kind == 'lecture'
                                                    ? 'إجمالي الثواني'
                                                    : 'إجمالي الخطوات')),
                                    const SizedBox(height: 10),
                                    const Text(
                                        'حفظ موضع الكتاب المنشور أصبح متاحاً من قارئ الفصول. أما الدروس فمواضعها يدوية. لمحاضرة محفوظة يمكن استعادة الثانية '
                                        'بعد اختيار ملف الوسائط المحلي المطابق؛ ملفات الوسائط لا تُحفظ داخل التطبيق.',
                                        style: TextStyle(fontSize: 12)),
                                  ]))),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('إلغاء')),
                            FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('حفظ'))
                          ]))));
      if (ok != true || !mounted || selected.isEmpty) return;
      final item = sources.where((s) => s['id'].toString() == selected).first;
      final position = int.tryParse(offset.text.trim()) ?? -1;
      final length = int.tryParse(total.text.trim()) ?? -1;
      await _save(HomeResume.upsert(points,
          kind: kind,
          contentId: selected,
          title: item['title'].toString(),
          position: position,
          total: length,
          now: DateTime.now()));
    } catch (e) {
      _toast('لا يمكن حفظ نقطة التوقف: ${describeError(e)}');
    } finally {
      offset.dispose();
      total.dispose();
    }
  }

  Future<void> _openSource(Map<String, dynamic> point) async {
    bool publishedBook = false;
    if (point['kind'] == 'book') {
      try {
        publishedBook = this
            .widget
            .store
            .readRecords('stage3_restored_books')
            .any((row) => row['id'] == point['contentId']);
      } catch (_) {
        /* Reader will display a protected storage error. */ publishedBook =
            true;
      }
    }
    final widget = switch (point['kind']) {
      'lesson' => LearningGraphScreen(store: this.widget.store),
      'book' => publishedBook
          ? BookReaderScreen(
              store: this.widget.store,
              bookId: point['contentId']?.toString() ?? '')
          : BookPublishingStudio(store: this.widget.store),
      'pdf' => LocalFilesScreen(
          store: this.widget.store,
          pdfOnly: true,
          initialFileId: point['contentId']?.toString()),
      'lecture' => MediaStudio(
          store: this.widget.store,
          initialProjectId: point['contentId']?.toString(),
          initialSeekSeconds:
              point['position'] is int ? point['position'] as int : null),
      _ => StudyWorkspace(store: this.widget.store),
    };
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => widget));
    if (mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final latest = HomeResume.recent(points, max: points.length).where((p) {
      final matchesKind = kindFilter == 'all' || p['kind'] == kindFilter;
      final query = searchText.trim().toLowerCase();
      return matchesKind &&
          (query.isEmpty ||
              p['title'].toString().toLowerCase().contains(query) ||
              (HomeResume.kinds[p['kind']] ?? '').contains(query));
    }).toList();
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('متابعة الكتب والدروس والمحاضرات وPDF'),
            actions: [
              IconButton(
                  tooltip: 'تحديث',
                  onPressed: () => setState(_load),
                  icon: const Icon(Icons.refresh))
            ]),
        floatingActionButton: autoHideFab(error == null
            ? FloatingActionButton.extended(
                onPressed: saving ? null : _newPoint,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('نقطة توقف'))
            : null),
        body: HorizonListView.children(
            padding: const EdgeInsets.fromLTRB(15, 12, 15, 90),
            children: [
              EducationalToolsHeader(
                  title: 'متابعة المحتوى',
                  icon: Icons.auto_stories_outlined,
                  description:
                      'احفظ موضعك في الدروس والكتب والمحاضرات، واستأنف من آخر نقطة.',
                  countLabel:
                      '${points.length} نقاط محفوظة • ${latest.length} ظاهرة'),
              const SizedBox(height: 12),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  onChanged: (value) => setState(() => searchText = value),
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      labelText: 'البحث في نقاط المتابعة',
                      border: OutlineInputBorder())),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final option in <String, String>{
                  'all': 'الكل',
                  ...HomeResume.kinds
                }.entries)
                  ChoiceChip(
                      label: Text(option.value),
                      selected: kindFilter == option.key,
                      onSelected: (_) =>
                          setState(() => kindFilter = option.key)),
              ]),
              if (error != null)
                EducationalToolsFeedback(message: error!, isError: true),
              if (latest.isEmpty && error == null)
                EducationalToolsEmptyState(
                    icon: Icons.info_outline,
                    title: points.isEmpty
                        ? 'لا توجد علامات متابعة'
                        : 'لا توجد نتائج مطابقة',
                    message: points.isEmpty
                        ? 'اختر درساً أو كتاباً أو محاضرة بعد إضافتها إلى الأكاديمية.'
                        : 'غيّر البحث أو نوع المحتوى لعرض بقية العلامات.'),
              if (error == null)
                for (final p in latest)
                  EducationalToolsCard(
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p['title'].toString(),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                const SizedBox(height: 8),
                                Text(
                                    '${HomeResume.kinds[p['kind']]} • ${p['position']} / ${p['total']}'),
                                LinearProgressIndicator(
                                    value: (p['position'] as int) /
                                        (p['total'] as int),
                                    minHeight: 7),
                                Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      TextButton.icon(
                                          onPressed: () => _openSource(p),
                                          icon: const Icon(Icons.open_in_new),
                                          label: const Text('فتح قسم المصدر')),
                                      IconButton(
                                          tooltip: 'حذف علامة المتابعة فقط',
                                          icon:
                                              const Icon(Icons.delete_outline),
                                          onPressed: saving
                                              ? null
                                              : () async {
                                                  final confirmed = await showDialog<
                                                          bool>(
                                                      context: context,
                                                      builder: (ctx) =>
                                                          EducationalToolsDialog(
                                                              title: const Text(
                                                                  'حذف نقطة المتابعة؟'),
                                                              content: Text(
                                                                  'ستُحذف علامة «${p['title']}» فقط دون المساس بالمحتوى الأصلي.'),
                                                              actions: [
                                                                TextButton(
                                                                    onPressed: () =>
                                                                        Navigator.pop(
                                                                            ctx,
                                                                            false),
                                                                    child: const Text(
                                                                        'إلغاء')),
                                                                FilledButton(
                                                                    onPressed: () =>
                                                                        Navigator.pop(
                                                                            ctx,
                                                                            true),
                                                                    child: const Text(
                                                                        'حذف العلامة'))
                                                              ]));
                                                  if (confirmed == true &&
                                                      mounted) {
                                                    await _save(
                                                        HomeResume.remove(
                                                            points,
                                                            p['id']
                                                                .toString()));
                                                  }
                                                }),
                                    ]),
                              ]))),
            ]));
  }
}
