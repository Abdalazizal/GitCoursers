import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'widgets/academy_snow_scope.dart';
import 'dart:async';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/curriculum_learning_path.dart';
import '../../core/academy/learning_hall_pdf_notes.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/storage/local_store.dart';
import '../library/platform/pdf_view.dart';

import '../../core/errors/academy_error_text.dart';

/// Personal PDF reading with page-index bookmarks and annotations.
/// PDF bytes never leave the device or enter Hive. Only source SHA-256 and
/// annotations are stored. A locally locked lesson cannot open a new book.
class LearningHallPdfReaderScreen extends StatefulWidget {
  const LearningHallPdfReaderScreen(
      {super.key,
      required this.store,
      required this.lessonId,
      required this.lessonTitle});
  final LocalStore store;
  final String lessonId, lessonTitle;
  @override
  State<LearningHallPdfReaderScreen> createState() => _PdfState();
}

class _PdfState extends State<LearningHallPdfReaderScreen> {
  Uint8List? _bytes;
  Map<String, dynamic>? _record;
  String? _error;
  String _sourceVersion = '';
  bool _busy = false, _stale = false;
  int _currentPage = 0, _pages = 0;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _access() {
    final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
    final errors = AcademyCurriculum.validateNodes(nodes);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final lesson = nodes.where((n) => n['id'] == widget.lessonId).firstOrNull;
    if (lesson == null ||
        lesson['type'] != 'lesson' ||
        lesson['status'] != 'published' ||
        lesson['archived'] == true) {
      throw StateError('الدرس غير منشور أو أصبح غير متاح');
    }
    final available = CurriculumLearningPath.build(
        nodes: nodes,
        links: widget.store.readRecords(AcademyCurriculum.linksKey),
        progress: widget.store.readRecords(LessonProgress.key),
        questions: widget.store.readRecords(ObjectiveQuiz.questionsKey),
        attempts: widget.store.readRecords(ObjectiveQuiz.attemptsKey));
    if (!available.any((l) =>
        l.id == widget.lessonId &&
        l.status != CurriculumLearningPath.blocked)) {
      throw StateError('لم تستوفِ المتطلبات المحلية لفتح هذا الدرس');
    }
    _sourceVersion = lesson['updatedAt'].toString();
  }

  Future<void> _pick() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _access();
      final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['pdf'],
          withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      if (file.bytes == null || file.size > LearningHallPdfNotes.maxBytes) {
        throw const FormatException('اختر PDF بحد أقصى 24 MiB');
      }
      final bytes = file.bytes!,
          digest = LearningHallPdfNotes.fingerprint(bytes);
      final all = widget.store.readRecords(LearningHallPdfNotes.key);
      final errors = LearningHallPdfNotes.validate(all);
      if (errors.isNotEmpty) throw FormatException(errors.first);
      final id = LearningHallPdfNotes.identity(widget.lessonId, digest);
      final existing = all.where((r) => r['id'] == id).firstOrNull;
      final current = existing ??
          LearningHallPdfNotes.create(
              lessonId: widget.lessonId,
              digest: digest,
              fileName: file.name,
              sourceVersion: _sourceVersion);
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _record = current;
        _currentPage = current['pageIndex'] as int;
        _pages = current['pageCount'] as int;
        _stale = current['sourceVersion'] != _sourceVersion;
      });
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'تعذر فتح PDF دون تغيير البيانات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _commit(Map<String, dynamic> next) async {
    final raw = widget.store.read(LearningHallPdfNotes.key);
    final all = widget.store.readRecords(LearningHallPdfNotes.key);
    final stored = all.where((r) => r['id'] == next['id']).firstOrNull;
    // If another screen updated this PDF, do not overwrite its notes.
    if (_record != null &&
        stored != null &&
        stored['updatedAt'] != _record!['updatedAt']) {
      throw StateError('تغير دفتر PDF على الجهاز؛ أعد تحميل الملف');
    }
    _access();
    if (_stale) {
      throw StateError('تغير إصدار الدرس؛ راجع الملاحظات قبل إعادة ربطها');
    }
    final updated = LearningHallPdfNotes.upsert(all, next);
    await widget.store.writeRecordsBatch({LearningHallPdfNotes.key: updated},
        expectedRaw: {LearningHallPdfNotes.key: raw});
    if (mounted) setState(() => _record = next);
  }

  void _pageChanged(int page, int count) {
    if (!mounted || _record == null) return;
    setState(() {
      _currentPage = page;
      _pages = count;
    });
    if (_stale) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () async {
      final current = _record;
      if (current == null) return;
      try {
        await _commit(LearningHallPdfNotes.move(current, page, count));
      } catch (e) {
        if (mounted) {
          setState(() => _error = 'تعذر حفظ موضع الصفحة: ${describeError(e)}');
        }
      }
    });
  }

  Future<void> _bookmark() async {
    final current = _record;
    if (current == null || _pages < 1) return;
    try {
      _debounce?.cancel();
      final moved = LearningHallPdfNotes.move(current, _currentPage, _pages);
      final next = LearningHallPdfNotes.mark(moved, _currentPage);
      await _commit(next);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر حفظ العلامة: ${describeError(e)}');
      }
    }
  }

  Future<void> _addNote() async {
    final current = _record;
    if (current == null || _pages < 1) return;
    final ctl = TextEditingController();
    try {
      final text = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [ctl],
              child: AlertDialog(
                  title: Text('ملاحظة الصفحة ${_currentPage + 1}'),
                  content: TextField(
                      controller: ctl,
                      maxLength: 1200,
                      maxLines: 5,
                      decoration: const InputDecoration(
                          hintText: 'اكتب تعليقك على الصفحة')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, ctl.text),
                        child: const Text('حفظ'))
                  ])));
      if (text == null || text.trim().isEmpty || !mounted) return;
      _debounce?.cancel();
      final moved = LearningHallPdfNotes.move(current, _currentPage, _pages);
      await _commit(
          LearningHallPdfNotes.note(moved, page: _currentPage, text: text));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر حفظ الملاحظة: ${describeError(e)}');
      }
    } finally {
      ctl.dispose();
    }
  }

  Future<void> _review() async {
    final old = _record;
    if (old == null) return;
    final approve = await showSettledDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إصدار الدرس تغير'),
                content: const Text(
                    'تأكد من صحة اقتباسات PDF والملاحظات قبل إلحاقها بالإصدار الحالي. '
                    'هذه الخطوة لا تغيّر المنهج أو الإثبات الرسمي.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('راجعت المصدر'))
                ]));
    if (approve != true || !mounted) return;
    try {
      final next = {
        ...old,
        'sourceVersion': _sourceVersion,
        'updatedAt': DateTime.now().toUtc().toIso8601String()
      };
      final raw = widget.store.read(LearningHallPdfNotes.key);
      final all = widget.store.readRecords(LearningHallPdfNotes.key);
      final current = all.where((r) => r['id'] == old['id']).firstOrNull;
      if (current != null && current['updatedAt'] != old['updatedAt']) {
        throw StateError('تغير الملف');
      }
      await widget.store.writeRecordsBatch(
          {LearningHallPdfNotes.key: LearningHallPdfNotes.upsert(all, next)},
          expectedRaw: {LearningHallPdfNotes.key: raw});
      if (mounted) {
        setState(() {
          _record = next;
          _stale = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'تعذر اعتماد مراجعة المصدر: ${describeError(e)}');
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final record = _record, bytes = _bytes;
    final currentNotes = (record?['notes'] as List? ?? [])
        .whereType<Map>()
        .where((m) => m['archived'] == false && m['page'] == _currentPage)
        .toList();
    final marks =
        (record?['bookmarks'] as List? ?? []).whereType<Map>().toList();
    return Scaffold(
        appBar: AcademyAppBar(
            title: Text('قارئ PDF — ${widget.lessonTitle}'),
            actions: [
              IconButton(
                  onPressed: _busy ? null : _pick,
                  tooltip: 'اختيار ملف PDF',
                  icon: const Icon(Icons.folder_open))
            ]),
        body: Column(children: [
          Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                const Text(
                    'قراءة PDF محلية مع حفظ رقم الصفحة والعلامات والملاحظات. '
                    'الملف نفسه لا يُرفع للسحابة، والملاحظات لا تُحتسب حضورًا أو إنجازًا رسميًا.'),
                if (bytes == null)
                  FilledButton.icon(
                      onPressed: _busy ? null : _pick,
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('اختيار PDF من الجهاز')),
                if (_stale)
                  OutlinedButton.icon(
                      onPressed: _review,
                      icon: const Icon(Icons.warning_amber),
                      label: const Text(
                          'ملاحظات مرتبطة بإصدار قديم — راجع المصدر')),
                if (_error != null)
                  SelectableText(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                if (bytes != null)
                  HorizonFlow(spacing: 8, children: [
                    OutlinedButton.icon(
                        onPressed: _stale ? null : _bookmark,
                        icon: const Icon(Icons.bookmark_add_outlined),
                        label: const Text('حفظ/إزالة علامة')),
                    OutlinedButton.icon(
                        onPressed: _stale ? null : _addNote,
                        icon: const Icon(Icons.note_add_outlined),
                        label: const Text('ملاحظة للصفحة')),
                  ]),
                if (marks.isNotEmpty)
                  HorizonFlow(spacing: 6, children: [
                    for (final m in marks)
                      HorizonInfoChip(
                          label: Text('علامة ص ${((m['page'] as int) + 1)}'))
                  ]),
                if (currentNotes.isNotEmpty)
                  Column(children: [
                    for (final m in currentNotes)
                      ListTile(
                          dense: true,
                          leading: const Icon(Icons.sticky_note_2_outlined),
                          title: Text('${m['text']}'))
                  ]),
              ])),
          if (bytes != null)
            Expanded(
                child: pdfView(bytes,
                    initialPage: _currentPage, onPageChanged: _pageChanged)),
        ]));
  }
}
