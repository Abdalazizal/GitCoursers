import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../assessments/academy_exam_desk_screen.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import '../../core/storage/local_store.dart';
import '../../core/catalog/section_record_ops.dart';
import '../../core/catalog/section_view_preferences.dart';
import '../../app/widgets/horizon_charts.dart';

import '../../core/errors/academy_error_text.dart';

/// A local-first content area for catalog entries that do not yet have a
/// dedicated module.
///
/// V6.206 phase 2 (axis 3, unified section control): active / archived /
/// trash views, multi-select with bulk actions, duplicate, pin, tags, version
/// history, multi-key sort, saved filters, CSV/JSON import and export, an
/// operation log and undo/redo. Every write is a compare-and-set over the
/// stored records and their log, so another window's edit is never
/// overwritten; logic lives in [SectionRecordOps].
class SectionContentScreen extends StatefulWidget {
  const SectionContentScreen(
      {super.key,
      required this.store,
      required this.sectionId,
      required this.childId,
      required this.title,
      this.sectionKind,
      this.accentColor});
  final LocalStore store;
  final String sectionId, childId, title;
  final String? sectionKind;
  final Color? accentColor;
  @override
  State<SectionContentScreen> createState() => _SectionContentScreenState();
}

/// One reversible step: the stored raw value before and after an operation.
class _Step {
  const _Step(this.before, this.after, this.label);
  final String? before;
  final String after;
  final String label;
}

class _SectionContentScreenState extends State<SectionContentScreen> {
  String? loadError;
  String? _loadedRaw;
  bool showInsights = true;
  SectionViewOptions viewOptions = const SectionViewOptions();
  String? viewError;
  bool savingView = false, busy = false;
  late final String keyName =
      'section_content_${widget.sectionId}_${widget.childId}';
  late final String logKey =
      'section_content_log_${widget.sectionId}_${widget.childId}';
  late final String filtersKey =
      'section_content_filters_${widget.sectionId}_${widget.childId}';
  late List<Map<String, dynamic>> entries = _load();

  SectionQuery query = const SectionQuery();
  final selected = <String>{};
  bool selecting = false;
  final _undo = <_Step>[], _redo = <_Step>[];
  static const _maxSteps = 20;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _readView();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _readView() {
    try {
      viewOptions = SectionViewPreferences.read(
          widget.store.readRecords(SectionViewPreferences.key),
          widget.sectionId);
      viewError = null;
    } catch (e) {
      viewError =
          'تعذر قراءة تخصيص القسم، لم يتم استبداله: ${describeError(e)}';
    }
  }

  Future<void> _changeView(SectionViewOptions options) async {
    if (savingView || viewError != null) return;
    setState(() => savingView = true);
    try {
      final raw = widget.store.read(SectionViewPreferences.key);
      final records = widget.store.readRecords(SectionViewPreferences.key);
      final live = SectionViewPreferences.read(records, widget.sectionId);
      if (live.layout != viewOptions.layout ||
          live.density != viewOptions.density ||
          live.columns != viewOptions.columns ||
          live.showDetails != viewOptions.showDetails) {
        throw StateError('تغيّر تخطيط القسم في نافذة أخرى. أعد تحميله أولاً');
      }
      await widget.store.writeRecordsBatch({
        SectionViewPreferences.key:
            SectionViewPreferences.upsert(records, widget.sectionId, options),
      }, expectedRaw: {
        SectionViewPreferences.key: raw
      });
      if (mounted) setState(() => viewOptions = options);
    } catch (e) {
      if (mounted) {
        setState(_readView);
        _notify('تعذر حفظ تخطيط القسم: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => savingView = false);
    }
  }

  void _chooseView(String option) {
    switch (option) {
      case 'grid':
        _changeView(viewOptions.copyWith(layout: 'grid'));
      case 'list':
        _changeView(viewOptions.copyWith(layout: 'list'));
      case 'airy':
        _changeView(viewOptions.copyWith(density: 'airy'));
      case 'balanced':
        _changeView(viewOptions.copyWith(density: 'balanced'));
      case 'compact':
        _changeView(viewOptions.copyWith(density: 'compact'));
      case 'ultra':
        _changeView(viewOptions.copyWith(density: 'ultra'));
      case 'one':
        _changeView(viewOptions.copyWith(columns: 1));
      case 'two':
        _changeView(viewOptions.copyWith(columns: 2));
      case 'three':
        _changeView(viewOptions.copyWith(columns: 3));
      case 'auto':
        _changeView(viewOptions.copyWith(columns: 0));
      case 'details':
        _changeView(
            viewOptions.copyWith(showDetails: !viewOptions.showDetails));
      case 'reset':
        _changeView(const SectionViewOptions());
    }
  }

  void _notify(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ------------------------------------------------------------ storage --

  List<Map<String, dynamic>> _load() {
    try {
      final raw = widget.store.read(keyName);
      _loadedRaw = raw;
      if (raw == null) {
        loadError = null;
        return [];
      }
      final rows = (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      // Very old records may lack an id; give them a stable in-memory id so
      // every operation can address them. It is persisted on the next save.
      for (var i = 0; i < rows.length; i++) {
        final id = rows[i]['id']?.toString() ?? '';
        if (id.isEmpty) rows[i]['id'] = 'legacy_$i';
      }
      loadError = null;
      return rows;
    } catch (e) {
      loadError =
          'سجلات القسم غير قابلة للقراءة. لن تُستبدل البيانات حتى تُحل المشكلة: ${describeError(e)}';
      return [];
    }
  }

  void _reload() => setState(() {
        entries = _load();
        selected.removeWhere((id) => !entries.any((r) => r['id'] == id));
        _readView();
      });

  List<Map<String, dynamic>> _readLog() {
    try {
      return widget.store.readRecords(logKey);
    } catch (_) {
      return const [];
    }
  }

  /// Writes records and the operation log together (compare-and-set on
  /// both), then records an undo step. Returns false when nothing was saved.
  Future<bool> _commit(
      List<Map<String, dynamic>> next, String action, Iterable<String> ids,
      {String? note, bool undoable = true}) async {
    if (loadError != null || busy) return false;
    setState(() => busy = true);
    final before = _loadedRaw;
    try {
      final logRaw = widget.store.read(logKey);
      final log = SectionRecordOps.logAppend(
          _readLog(), action, ids, DateTime.now(),
          note: note);
      await widget.store.writeRecordsBatch({keyName: next, logKey: log},
          expectedRaw: {keyName: before, logKey: logRaw});
      final after = widget.store.read(keyName) ?? '[]';
      if (mounted) {
        setState(() {
          entries = next;
          _loadedRaw = after;
          // Keep only selections still shown in the current view; a record
          // restored from the trash must not stay selected for a purge.
          final shown = {
            for (final r in SectionRecordOps.query(next, query)) '${r['id']}'
          };
          selected.removeWhere((id) => !shown.contains(id));
          if (undoable) {
            _undo.add(_Step(before, after,
                SectionRecordOps.actionLabels[action] ?? action));
            if (_undo.length > _maxSteps) _undo.removeAt(0);
            _redo.clear();
          }
        });
      }
      return true;
    } catch (e) {
      _notify(
          'تعذر حفظ سجلات القسم. لم تُستبدل النسخة المحفوظة؛ حدّث الصفحة ثم أعد المحاولة: ${describeError(e)}');
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Applies [op] to the current records and commits; format errors from the
  /// operation are shown to the user and nothing is written.
  Future<bool> _apply(List<Map<String, dynamic>> Function() op, String action,
      Iterable<String> ids,
      {String? done}) async {
    List<Map<String, dynamic>> next;
    try {
      next = op();
    } on FormatException catch (e) {
      _notify(e.message);
      return false;
    }
    final ok = await _commit(next, action, ids);
    if (ok && done != null) _notify(done);
    return ok;
  }

  /// Undo/redo restore the exact stored value of a step, and only when the
  /// stored value is still the one this screen produced (no lost updates).
  Future<void> _travel({required bool back}) async {
    final stack = back ? _undo : _redo;
    if (stack.isEmpty || busy) return;
    final step = stack.last;
    final expected = back ? step.after : step.before;
    final target = back ? step.before : step.after;
    if (widget.store.read(keyName) != expected) {
      setState(() {
        _undo.clear();
        _redo.clear();
      });
      _notify('تغيّرت السجلات في نافذة أخرى؛ أُلغي سجل التراجع حفاظًا عليها.');
      _reload();
      return;
    }
    final rows = target == null
        ? <Map<String, dynamic>>[]
        : (jsonDecode(target) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    final ok = await _commit(rows, back ? 'undo' : 'redo', const [],
        note: step.label, undoable: false);
    if (!ok || !mounted) return;
    // The stored value after this write; the opposite stack gets a step that
    // starts from exactly this value, so the chain stays compare-and-set.
    final now = _loadedRaw ?? '[]';
    setState(() {
      stack.removeLast();
      if (back) {
        _redo.add(_Step(now, step.after, step.label));
      } else {
        _undo.add(_Step(step.before, now, step.label));
      }
    });
    _notify(back ? 'تم التراجع: ${step.label}' : 'أعيد تطبيق: ${step.label}');
  }

  // -------------------------------------------------------------- kinds --

  String get kind {
    if (const {'resource', 'assessment', 'project', 'lesson', 'note'}
        .contains(widget.sectionKind)) {
      return widget.sectionKind!;
    }
    final name = widget.title;
    if (RegExp('كتاب|مكتبة|ملف|مرجع|مصدر').hasMatch(name)) return 'resource';
    if (RegExp('اختبار|سؤال|تقييم|تمرين').hasMatch(name)) return 'assessment';
    if (RegExp('مشروع|مهمة|مختبر|تجربة').hasMatch(name)) return 'project';
    if (RegExp('محاضرة|درس|دورة|تعلم').hasMatch(name)) return 'lesson';
    return 'note';
  }

  String get extraLabel => switch (kind) {
        'resource' => 'رابط المصدر أو مسار الملف',
        'assessment' => 'الإجابة النموذجية أو معيار التقييم',
        'project' => 'النتيجة المطلوبة أو خطوات التنفيذ',
        'lesson' => 'هدف التعلم أو رابط المحاضرة',
        _ => 'تصنيف أو مرجع اختياري',
      };
  String get kindLabel =>
      const {
        'resource': 'مكتبة الموارد',
        'assessment': 'بنك الأسئلة',
        'project': 'متابعة المشاريع',
        'lesson': 'الدروس والمحاضرات',
        'note': 'دفتر الملاحظات'
      }[kind] ??
      'مساحة العمل';

  // ------------------------------------------------------------ editing --

  Future<void> _edit([Map<String, dynamic>? old]) async {
    if (loadError != null) return;
    final title = TextEditingController(text: old?['title']?.toString() ?? '');
    final body = TextEditingController(text: old?['body']?.toString() ?? '');
    final extra = TextEditingController(text: old?['extra']?.toString() ?? '');
    final tags = TextEditingController(
        text: old == null ? '' : SectionRecordOps.tagsOf(old).join('، '));
    var priority = old?['priority'] is int ? old!['priority'] as int : 2;
    var status = old?['status']?.toString() ?? 'new';
    String? error;
    try {
      final ok = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, body, extra, tags],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                          title: Text(
                              old == null ? 'إضافة محتوى' : 'تعديل المحتوى'),
                          content: SizedBox(
                              width: 520,
                              child: SingleChildScrollView(
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                    TextField(
                                        controller: title,
                                        maxLength: 300,
                                        decoration: InputDecoration(
                                            labelText: 'العنوان',
                                            errorText: error)),
                                    const SizedBox(height: 12),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.long)
                                        ],
                                        controller: body,
                                        minLines: 5,
                                        maxLines: 12,
                                        decoration: const InputDecoration(
                                            labelText: 'التفاصيل والملاحظات')),
                                    const SizedBox(height: 12),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: extra,
                                        decoration: InputDecoration(
                                            labelText: extraLabel)),
                                    const SizedBox(height: 12),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: tags,
                                        decoration: const InputDecoration(
                                            labelText: 'وسوم (افصل بفاصلة)')),
                                    const SizedBox(height: 12),
                                    AcademySelectField<String>(
                                        label: 'حالة العمل',
                                        icon: Icons.task_alt_rounded,
                                        value: status,
                                        options: SectionRecordOps.statusLabels,
                                        onChanged: (v) {
                                          if (v != null) {
                                            update(() => status = v);
                                          }
                                        }),
                                    const SizedBox(height: 10),
                                    AcademySelectField<int>(
                                        label: 'أولوية السجل',
                                        icon: Icons.flag_outlined,
                                        value: priority,
                                        options:
                                            SectionRecordOps.priorityLabels,
                                        onChanged: (v) {
                                          if (v != null) {
                                            update(() => priority = v);
                                          }
                                        }),
                                  ]))),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('إلغاء')),
                            FilledButton(
                                onPressed: () {
                                  if (title.text.trim().isEmpty) {
                                    update(() => error = 'العنوان مطلوب');
                                    return;
                                  }
                                  Navigator.pop(ctx, true);
                                },
                                child: const Text('حفظ'))
                          ]))));
      if (ok != true || !mounted) return;
      final id = old?['id']?.toString() ??
          DateTime.now().microsecondsSinceEpoch.toString();
      final record = <String, dynamic>{
        'id': id,
        'title': title.text.trim(),
        'body': body.text.trim(),
        'extra': extra.text.trim(),
        'tags': SectionRecordOps.tagsOf({'tags': tags.text}).join('، '),
        'status': status,
        'priority': priority,
        'kind': kind,
      };
      await _apply(
          () => SectionRecordOps.upsert(entries, record, DateTime.now()),
          old == null ? 'add' : 'edit',
          [id]);
    } finally {
      title.dispose();
      body.dispose();
      extra.dispose();
      tags.dispose();
    }
  }

  Future<bool> _confirm(String title, String body, String action,
      {bool destructive = false}) async {
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) =>
            AlertDialog(title: Text(title), content: Text(body), actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('إلغاء')),
              FilledButton(
                  style: destructive
                      ? FilledButton.styleFrom(
                          backgroundColor: Theme.of(ctx).colorScheme.error,
                          foregroundColor: Theme.of(ctx).colorScheme.onError)
                      : null,
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(action))
            ]));
    return ok == true && mounted;
  }

  Future<void> _recordAction(Map<String, dynamic> r, String action) async {
    final id = r['id'].toString();
    final now = DateTime.now();
    switch (action) {
      case 'edit':
        await _edit(r);
      case 'duplicate':
        await _apply(
            () => SectionRecordOps.duplicate(
                entries, id, now.microsecondsSinceEpoch.toString(), now),
            'duplicate',
            [id],
            done: 'أُنشئت نسخة من السجل.');
      case 'pin':
        final pin = !SectionRecordOps.isPinned(r);
        await _apply(() => SectionRecordOps.setPinned(entries, {id}, pin),
            pin ? 'pin' : 'unpin', [id]);
      case 'archive':
        await _apply(
            () => SectionRecordOps.setArchived(entries, {id}, true, now),
            'archive',
            [id],
            done: 'أُرشف السجل ويمكن استعادته من تبويب المؤرشفة.');
      case 'unarchive':
        await _apply(
            () => SectionRecordOps.setArchived(entries, {id}, false, now),
            'unarchive',
            [id]);
      case 'trash':
        await _apply(
            () => SectionRecordOps.trash(entries, {id}, now), 'trash', [id],
            done: 'نُقل السجل إلى سلة المحذوفات.');
      case 'restore':
        await _apply(
            () => SectionRecordOps.restoreFromTrash(entries, {id}, now),
            'restore',
            [id]);
      case 'purge':
        if (await _confirm(
            'حذف نهائي؟',
            'سيُحذف «${r['title']}» نهائيًا من هذا الجهاز. يمكنك التراجع فقط قبل مغادرة الشاشة.',
            'حذف نهائي',
            destructive: true)) {
          await _apply(
              () => SectionRecordOps.purge(entries, {id}), 'purge', [id]);
        }
      case 'up':
        await _apply(
            () => SectionRecordOps.moveBy(entries, id, -1), 'move', [id]);
      case 'down':
        await _apply(
            () => SectionRecordOps.moveBy(entries, id, 1), 'move', [id]);
      case 'history':
        await _showHistory(r);
    }
  }

  Future<void> _showHistory(Map<String, dynamic> r) async {
    final history = SectionRecordOps.historyOf(r);
    final chosen = await horizonShowDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('سجل إصدارات السجل'),
              content: SizedBox(
                  width: 520,
                  child: history.isEmpty
                      ? const HorizonInlineEmpty(
                          'لا توجد إصدارات سابقة لهذا السجل بعد.')
                      : ListView(shrinkWrap: true, children: [
                          for (var i = 0; i < history.length; i++)
                            ListTile(
                                leading: const Icon(Icons.history_rounded),
                                title: Text('${history[i]['title'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                subtitle: Text(
                                    '${SectionRecordOps.statusLabels[history[i]['status']] ?? ''} • حُفظ ${history[i]['savedAt'] ?? 'سابقًا'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                trailing: TextButton(
                                    onPressed: () => Navigator.pop(ctx, i),
                                    child: const Text('استعادة'))),
                        ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إغلاق'))
              ],
            ));
    if (chosen == null || !mounted) return;
    await _apply(
        () => SectionRecordOps.restoreVersion(
            entries, r['id'].toString(), chosen, DateTime.now()),
        'version',
        [r['id'].toString()],
        done: 'استُعيد الإصدار؛ المحتوى السابق محفوظ في السجل.');
  }

  // --------------------------------------------------------------- bulk --

  Future<void> _bulk(String action) async {
    // Only records selected AND visible in the current view are affected.
    final shown = {
      for (final r in SectionRecordOps.query(entries, query)) '${r['id']}'
    };
    final ids = selected.intersection(shown);
    if (ids.isEmpty) return;
    final now = DateTime.now();
    final count = ids.length;
    switch (action) {
      case 'archive':
        await _apply(
            () => SectionRecordOps.setArchived(entries, ids, true, now),
            'archive',
            ids,
            done: 'أُرشف $count سجل.');
      case 'unarchive':
        await _apply(
            () => SectionRecordOps.setArchived(entries, ids, false, now),
            'unarchive',
            ids);
      case 'trash':
        await _apply(
            () => SectionRecordOps.trash(entries, ids, now), 'trash', ids,
            done: 'نُقل $count سجل إلى السلة.');
      case 'restore':
        await _apply(() => SectionRecordOps.restoreFromTrash(entries, ids, now),
            'restore', ids);
      case 'purge':
        if (await _confirm('حذف $count سجل نهائيًا؟',
            'لا يمكن استعادة السجلات بعد مغادرة الشاشة.', 'حذف نهائي',
            destructive: true)) {
          await _apply(
              () => SectionRecordOps.purge(entries, ids), 'purge', ids);
        }
      case 'pin':
      case 'unpin':
        await _apply(
            () => SectionRecordOps.setPinned(entries, ids, action == 'pin'),
            action,
            ids);
      case 'tag':
        final tags =
            await _askText('إضافة وسوم إلى $count سجل', 'وسوم مفصولة بفاصلة');
        if (tags != null) {
          await _apply(() => SectionRecordOps.addTags(entries, ids, tags, now),
              'tag', ids);
        }
      default:
        if (action.startsWith('status:')) {
          final status = action.substring(7);
          await _apply(
              () => SectionRecordOps.setStatus(entries, ids, status, now),
              'status',
              ids,
              done:
                  'تغيّرت حالة $count سجل إلى «${SectionRecordOps.statusLabels[status]}».');
        } else if (action.startsWith('priority:')) {
          final p = int.parse(action.substring(9));
          await _apply(() => SectionRecordOps.setPriority(entries, ids, p, now),
              'priority', ids);
        }
    }
  }

  Future<String?> _askText(String title, String label,
      {String initial = ''}) async {
    final controller = TextEditingController(text: initial);
    try {
      final value = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: Text(title),
                  content: TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: controller,
                      autofocus: true,
                      decoration: InputDecoration(labelText: label)),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(ctx, controller.text.trim()),
                        child: const Text('تأكيد'))
                  ])));
      return value == null || value.isEmpty || !mounted ? null : value;
    } finally {
      controller.dispose();
    }
  }

  // ------------------------------------------------------ import/export --

  Future<void> _exportCsv(List<Map<String, dynamic>> rows) async {
    final csv = SectionRecordOps.toCsv(rows);
    try {
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'تصدير سجلات ${widget.title}',
          fileName: '${widget.childId}.csv',
          type: FileType.custom,
          allowedExtensions: ['csv'],
          bytes: Uint8List.fromList(utf8.encode(csv)));
      _notify(path == null
          ? 'لم يُختر ملف؛ لم يُصدَّر شيء.'
          : 'صُدّر ${rows.length} سجل بصيغة CSV.');
    } catch (_) {
      // Platforms without a save dialog: fall back to the clipboard.
      await Clipboard.setData(ClipboardData(text: csv));
      _notify('نُسخ ${rows.length} سجل بصيغة CSV إلى الحافظة.');
    }
  }

  Future<void> _import() async {
    final controller = TextEditingController();
    try {
      final text = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('استيراد سجلات'),
                  content: SizedBox(
                      width: 560,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'الصق CSV بسطر عناوين يحتوي title، أو قائمة JSON. السجلات ذات المعرّف الموجود تُحدَّث وتُحفظ نسختها السابقة؛ غيرها يُضاف. الصفوف غير الصالحة تُتخطى مع ذكر السبب.'),
                        const SizedBox(height: 10),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.bulk)
                            ],
                            controller: controller,
                            minLines: 6,
                            maxLines: 12,
                            decoration: const InputDecoration(
                                labelText: 'محتوى CSV أو JSON')),
                        const SizedBox(height: 8),
                        Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton.icon(
                                icon: const Icon(Icons.upload_file_outlined),
                                label: const Text('اختيار ملف CSV أو JSON'),
                                onPressed: () async {
                                  final picked = await FilePicker.platform
                                      .pickFiles(
                                          type: FileType.custom,
                                          allowedExtensions: ['csv', 'json'],
                                          withData: true);
                                  final bytes = picked?.files.single.bytes;
                                  if (bytes != null) {
                                    controller.text = utf8.decode(bytes,
                                        allowMalformed: true);
                                  }
                                })),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, controller.text),
                        child: const Text('معاينة الاستيراد'))
                  ])));
      if (text == null || !mounted) return;
      final now = DateTime.now();
      final SectionImportResult result;
      try {
        result = SectionRecordOps.import(entries, text, now,
            newId: (i) => '${now.microsecondsSinceEpoch}_$i');
      } on FormatException catch (e) {
        _notify('تعذر الاستيراد: ${e.message}');
        return;
      }
      if (!mounted) return;
      final ok = await _confirm(
          'تأكيد الاستيراد',
          'سيُضاف ${result.added} سجل ويُحدَّث ${result.updated}.'
              '${result.skipped.isEmpty ? '' : '\nسيُتخطى ${result.skipped.length}:\n${result.skipped.take(8).join('\n')}'}',
          'استيراد');
      if (!ok || result.added + result.updated == 0) return;
      await _commit(result.records, 'import', const [],
          note:
              'أُضيف ${result.added} وحُدّث ${result.updated} وتُخطي ${result.skipped.length}');
      _notify(
          'اكتمل الاستيراد: ${result.added} جديد، ${result.updated} محدّث.');
    } finally {
      controller.dispose();
    }
  }

  // -------------------------------------------------- saved filters/log --

  List<Map<String, dynamic>> _savedFilters() {
    try {
      return widget.store.readRecords(filtersKey);
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveFilter() async {
    final name = await _askText('حفظ الفلتر الحالي', 'اسم الفلتر');
    if (name == null) return;
    final raw = widget.store.read(filtersKey);
    final list = [
      ..._savedFilters().where((f) => f['name'] != name),
      {'id': name, 'name': name, 'query': query.toJson()},
    ];
    try {
      await widget.store.writeRecordsBatch({filtersKey: list},
          expectedRaw: {filtersKey: raw});
      _notify('حُفظ الفلتر «$name».');
      if (mounted) setState(() {});
    } catch (e) {
      _notify('تعذر حفظ الفلتر: ${describeError(e)}');
    }
  }

  Future<void> _deleteFilter(String name) async {
    final raw = widget.store.read(filtersKey);
    try {
      await widget.store.writeRecordsBatch({
        filtersKey: _savedFilters().where((f) => f['name'] != name).toList()
      }, expectedRaw: {
        filtersKey: raw
      });
      if (mounted) setState(() {});
    } catch (e) {
      _notify('تعذر حذف الفلتر: ${describeError(e)}');
    }
  }

  void _applyQuery(SectionQuery q) => setState(() {
        query = q;
        _searchController.text = q.text;
        selected.clear();
      });

  Future<void> _showLog() async {
    final log = _readLog();
    await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
            child: log.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('لا توجد عمليات مسجلة في هذا القسم بعد.'))
                : ListView(children: [
                    const ListTile(title: Text('سجل العمليات (الأحدث أولًا)')),
                    for (final e in log)
                      ListTile(
                          dense: true,
                          leading: const Icon(Icons.receipt_long_outlined),
                          title: Text(
                              '${SectionRecordOps.actionLabels[e['action']] ?? e['action']} • ${e['count']} سجل'),
                          subtitle: Text(
                              '${e['at']}${e['note'] == null ? '' : ' — ${e['note']}'}')),
                  ])));
  }

  Future<void> _more(String action, List<Map<String, dynamic>> visible) async {
    switch (action) {
      case 'json':
        await Clipboard.setData(ClipboardData(
            text: const JsonEncoder.withIndent('  ').convert(entries)));
        _notify('نُسخت بيانات هذا القسم إلى الحافظة؛ احتفظ بها في مكان آمن.');
      case 'csv_visible':
        await _exportCsv(visible);
      case 'csv_all':
        await _exportCsv(entries);
      case 'import':
        await _import();
      case 'log':
        await _showLog();
      case 'save_filter':
        await _saveFilter();
      case 'empty_trash':
        final count = entries.where(SectionRecordOps.isTrashed).length;
        if (count == 0) {
          _notify('سلة المحذوفات فارغة.');
        } else if (await _confirm('إفراغ سلة المحذوفات؟',
            'سيُحذف $count سجل نهائيًا من هذا الجهاز.', 'إفراغ السلة',
            destructive: true)) {
          await _apply(
              () => SectionRecordOps.emptyTrash(entries),
              'empty_trash',
              entries
                  .where(SectionRecordOps.isTrashed)
                  .map((r) => '${r['id']}'));
        }
      default:
        if (action.startsWith('filter:')) {
          final name = action.substring(7);
          final f = _savedFilters().where((f) => f['name'] == name).firstOrNull;
          if (f != null) _applyQuery(SectionQuery.fromJson(f['query']));
        } else if (action.startsWith('unfilter:')) {
          await _deleteFilter(action.substring(9));
        }
    }
  }

  // ---------------------------------------------------------------- UI ---

  Widget _recordMenu(Map<String, dynamic> r) {
    final view = SectionRecordOps.viewOf(r);
    return PopupMenuButton<String>(
        tooltip: 'إجراءات السجل',
        enabled: loadError == null && !busy,
        onSelected: (a) => _recordAction(r, a),
        itemBuilder: (_) => [
              if (view != 'trash') ...[
                AcademyPremiumMenu.action<String>(
                    'edit', 'تعديل', Icons.edit_outlined),
                AcademyPremiumMenu.action<String>(
                    'duplicate', 'تكرار السجل', Icons.copy_outlined),
                AcademyPremiumMenu.action<String>(
                    'pin',
                    SectionRecordOps.isPinned(r)
                        ? 'إلغاء التثبيت'
                        : 'تثبيت أعلى القائمة',
                    Icons.push_pin_outlined),
                AcademyPremiumMenu.action<String>(
                    'history', 'سجل الإصدارات', Icons.history_rounded),
                AcademyPremiumMenu.action<String>(
                    'up', 'نقل لأعلى', Icons.arrow_upward_rounded),
                AcademyPremiumMenu.action<String>(
                    'down', 'نقل لأسفل', Icons.arrow_downward_rounded),
                view == 'archived'
                    ? AcademyPremiumMenu.action<String>(
                        'unarchive', 'إلغاء الأرشفة', Icons.unarchive_outlined)
                    : AcademyPremiumMenu.action<String>(
                        'archive', 'أرشفة', Icons.archive_outlined),
                AcademyPremiumMenu.action<String>(
                    'trash', 'نقل إلى السلة', Icons.delete_outline),
              ] else ...[
                AcademyPremiumMenu.action<String>(
                    'restore', 'استعادة من السلة', Icons.restore_from_trash),
                AcademyPremiumMenu.action<String>(
                    'purge', 'حذف نهائي', Icons.delete_forever_outlined),
              ],
            ],
        icon: const Icon(Icons.more_vert_rounded));
  }

  Widget _recordTile(Map<String, dynamic> item) {
    final id = item['id'].toString();
    final isSelected = selected.contains(id);
    final scheme = Theme.of(context).colorScheme;
    final tags = SectionRecordOps.tagsOf(item);
    return HorizonPanel(
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: isSelected ? scheme.primaryContainer.withValues(alpha: .45) : null,
      padding: EdgeInsets.all(switch (viewOptions.density) {
        'airy' => 20,
        'compact' => 9,
        'ultra' => 6,
        _ => 14,
      }),
      onTap: loadError != null
          ? null
          : selecting
              ? () => setState(
                  () => isSelected ? selected.remove(id) : selected.add(id))
              : SectionRecordOps.isTrashed(item)
                  ? null
                  : () => _edit(item),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        if (selecting)
          Checkbox(
              value: isSelected,
              onChanged: (v) => setState(
                  () => v == true ? selected.add(id) : selected.remove(id)))
        else
          Icon(
              item['status'] == 'done'
                  ? Icons.check_circle
                  : item['status'] == 'active'
                      ? Icons.pending_actions
                      : Icons.article_outlined,
              color: widget.accentColor ?? scheme.primary),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (SectionRecordOps.isPinned(item))
              Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: Icon(Icons.push_pin, size: 15, color: scheme.primary)),
            Expanded(
                child: Text(item['title']?.toString() ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall)),
          ]),
          if (viewOptions.showDetails) ...[
            const SizedBox(height: 5),
            Text('${item['body'] ?? ''}\n${item['extra'] ?? ''}'.trim(),
                maxLines: viewOptions.density == 'ultra' ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall),
            if (tags.isNotEmpty && viewOptions.density != 'ultra')
              Text(tags.map((t) => '#$t').join('  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: scheme.primary)),
          ],
        ])),
        if (!selecting) _recordMenu(item),
      ]),
    );
  }

  Widget _visibleRecords(List<Map<String, dynamic>> visible) {
    final Widget content;
    if (visible.isEmpty) {
      content = ListView(children: [
        const SizedBox(height: 40),
        Center(
            child: Text(query.view == 'trash'
                ? 'سلة المحذوفات فارغة.'
                : query.view == 'archived'
                    ? 'لا توجد سجلات مؤرشفة مطابقة.'
                    : 'لا توجد سجلات مطابقة. اضغط إضافة للبدء.')),
      ]);
    } else {
      content = LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth;
        final grid = viewOptions.layout == 'grid' ||
            (viewOptions.layout == 'inherit' && width >= 730);
        if (!grid || width < 500) {
          return HorizonListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              itemCount: visible.length,
              itemBuilder: (_, index) => _recordTile(visible[index]));
        }
        final suggested = width >= 1100 ? 3 : 2;
        final count =
            (viewOptions.columns == 0 ? suggested : viewOptions.columns)
                .clamp(1, (width / 245).floor().clamp(1, 4))
                .toInt();
        final extent = switch (viewOptions.density) {
          'airy' => viewOptions.showDetails ? 200.0 : 144.0,
          'compact' => viewOptions.showDetails ? 142.0 : 105.0,
          'ultra' => viewOptions.showDetails ? 122.0 : 96.0,
          _ => viewOptions.showDetails ? 165.0 : 122.0,
        };
        return GridView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
            itemCount: visible.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: count,
                mainAxisExtent: extent,
                mainAxisSpacing: 7,
                crossAxisSpacing: 7),
            itemBuilder: (_, index) => _recordTile(visible[index]));
      });
    }
    // Pull to refresh re-reads the stored records (another window may have
    // changed them).
    return RefreshIndicator(onRefresh: () async => _reload(), child: content);
  }

  Widget _bulkBar(List<Map<String, dynamic>> visible) {
    final trash = query.view == 'trash';
    final allIds = visible.map((r) => r['id'].toString()).toSet();
    final all = allIds.isNotEmpty && selected.containsAll(allIds);
    return Material(
        elevation: 6,
        color: Theme.of(context).colorScheme.surface,
        child: SafeArea(
            top: false,
            child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('المحدد: ${selected.length}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      TextButton(
                          onPressed: () => setState(() =>
                              all ? selected.clear() : selected.addAll(allIds)),
                          child: Text(all ? 'إلغاء تحديد الكل' : 'تحديد الكل')),
                      if (selected.isNotEmpty && !busy) ...[
                        if (trash) ...[
                          OutlinedButton.icon(
                              onPressed: () => _bulk('restore'),
                              icon: const Icon(Icons.restore_from_trash),
                              label: const Text('استعادة')),
                          OutlinedButton.icon(
                              onPressed: () => _bulk('purge'),
                              icon: const Icon(Icons.delete_forever_outlined),
                              label: const Text('حذف نهائي')),
                        ] else ...[
                          PopupMenuButton<String>(
                              tooltip: 'تغيير الحالة أو الأولوية',
                              onSelected: _bulk,
                              itemBuilder: (_) => [
                                    for (final s in SectionRecordOps
                                        .statusLabels.entries)
                                      AcademyPremiumMenu.action<String>(
                                          'status:${s.key}',
                                          'الحالة: ${s.value}',
                                          Icons.task_alt_rounded),
                                    const PopupMenuDivider(),
                                    for (final p in SectionRecordOps
                                        .priorityLabels.entries)
                                      AcademyPremiumMenu.action<String>(
                                          'priority:${p.key}',
                                          'الأولوية: ${p.value}',
                                          Icons.flag_outlined),
                                  ],
                              child: const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.edit_attributes_outlined),
                                        SizedBox(width: 4),
                                        Text('الحالة والأولوية'),
                                      ]))),
                          OutlinedButton.icon(
                              onPressed: () => _bulk('tag'),
                              icon: const Icon(Icons.sell_outlined),
                              label: const Text('وسم')),
                          OutlinedButton.icon(
                              onPressed: () => _bulk('pin'),
                              icon: const Icon(Icons.push_pin_outlined),
                              label: const Text('تثبيت')),
                          OutlinedButton.icon(
                              onPressed: () => _bulk(query.view == 'archived'
                                  ? 'unarchive'
                                  : 'archive'),
                              icon: const Icon(Icons.archive_outlined),
                              label: Text(query.view == 'archived'
                                  ? 'إلغاء الأرشفة'
                                  : 'أرشفة')),
                          OutlinedButton.icon(
                              onPressed: () => _bulk('trash'),
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('إلى السلة')),
                        ],
                      ],
                    ]))));
  }

  @override
  Widget build(BuildContext context) {
    final visible = SectionRecordOps.query(entries, query);
    final current = entries.where(SectionRecordOps.isLive).toList();
    final archivedCount =
        entries.where((r) => SectionRecordOps.viewOf(r) == 'archived').length;
    final trashCount = entries.where(SectionRecordOps.isTrashed).length;
    final done = current.where((e) => e['status'] == 'done').length;
    final active = current.where((e) => e['status'] == 'active').length;
    final newlyAdded = current.where((e) => e['status'] == 'new').length;
    final tagCounts = SectionRecordOps.tagCounts(entries).take(12).toList();
    final saved = _savedFilters();
    final primarySort = query.sort.first;
    return Scaffold(
      appBar: AcademyAppBar(title: Text(widget.title), actions: [
        IconButton(
            tooltip: _undo.isEmpty ? 'تراجع' : 'تراجع: ${_undo.last.label}',
            onPressed: _undo.isEmpty || busy ? null : () => _travel(back: true),
            icon: const Icon(Icons.undo_rounded)),
        IconButton(
            tooltip: _redo.isEmpty
                ? 'إعادة تطبيق'
                : 'إعادة تطبيق: ${_redo.last.label}',
            onPressed:
                _redo.isEmpty || busy ? null : () => _travel(back: false),
            icon: const Icon(Icons.redo_rounded)),
        IconButton(
            tooltip: selecting ? 'إنهاء التحديد' : 'تحديد متعدد',
            isSelected: selecting,
            onPressed: loadError != null
                ? null
                : () => setState(() {
                      selecting = !selecting;
                      selected.clear();
                    }),
            icon: const Icon(Icons.checklist_rounded)),
        IconButton(
            tooltip: 'نسخ سجلات القسم بصيغة JSON',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () => _more('json', visible)),
        PopupMenuButton<String>(
            constraints: const BoxConstraints(
                minWidth: 210, maxWidth: 350, maxHeight: 430),
            position: PopupMenuPosition.under,
            tooltip: 'خيارات عرض السجلات',
            enabled: !savingView && viewError == null,
            onSelected: _chooseView,
            itemBuilder: (_) => [
                  AcademyPremiumMenu.action<String>(
                      'grid', 'بطاقات شبكية', Icons.grid_view_rounded),
                  AcademyPremiumMenu.action<String>(
                      'list', 'قائمة عمودية', Icons.view_list_rounded),
                  const PopupMenuDivider(),
                  AcademyPremiumMenu.action<String>(
                      'airy', 'كثافة مريحة', Icons.view_agenda_outlined),
                  AcademyPremiumMenu.action<String>(
                      'balanced', 'كثافة متوازنة', Icons.view_module_outlined),
                  AcademyPremiumMenu.action<String>(
                      'compact', 'كثافة مضغوطة', Icons.density_medium_rounded),
                  AcademyPremiumMenu.action<String>(
                      'ultra', 'كثافة فائقة', Icons.density_small_rounded),
                  const PopupMenuDivider(),
                  AcademyPremiumMenu.action<String>('auto', 'أعمدة تلقائية',
                      Icons.auto_awesome_mosaic_outlined),
                  AcademyPremiumMenu.action<String>(
                      'one', 'عمود واحد', Icons.view_stream_outlined),
                  AcademyPremiumMenu.action<String>(
                      'two', 'عمودان', Icons.view_column_outlined),
                  AcademyPremiumMenu.action<String>(
                      'three', 'ثلاثة أعمدة', Icons.view_week_outlined),
                  AcademyPremiumMenu.action<String>(
                      'details',
                      viewOptions.showDetails
                          ? 'إخفاء تفاصيل السجلات'
                          : 'إظهار تفاصيل السجلات',
                      Icons.info_outline_rounded),
                  AcademyPremiumMenu.action<String>('reset',
                      'استعادة التخطيط الافتراضي', Icons.restart_alt_rounded),
                ],
            icon: const Icon(Icons.tune_rounded)),
        PopupMenuButton<String>(
            tooltip: 'المزيد: استيراد وتصدير وفلاتر وسجل العمليات',
            enabled: loadError == null && !busy,
            constraints: const BoxConstraints(minWidth: 230, maxWidth: 360),
            position: PopupMenuPosition.under,
            onSelected: (a) => _more(a, visible),
            itemBuilder: (_) => [
                  AcademyPremiumMenu.action<String>('csv_visible',
                      'تصدير المعروض (CSV)', Icons.table_view_outlined),
                  AcademyPremiumMenu.action<String>('csv_all',
                      'تصدير كل السجلات (CSV)', Icons.download_outlined),
                  AcademyPremiumMenu.action<String>(
                      'import', 'استيراد CSV أو JSON', Icons.upload_outlined),
                  const PopupMenuDivider(),
                  AcademyPremiumMenu.action<String>('save_filter',
                      'حفظ الفلتر الحالي', Icons.bookmark_add_outlined),
                  for (final f in saved) ...[
                    AcademyPremiumMenu.action<String>('filter:${f['name']}',
                        'تطبيق: ${f['name']}', Icons.bookmark_outline),
                    AcademyPremiumMenu.action<String>(
                        'unfilter:${f['name']}',
                        'حذف الفلتر: ${f['name']}',
                        Icons.bookmark_remove_outlined),
                  ],
                  const PopupMenuDivider(),
                  AcademyPremiumMenu.action<String>(
                      'log', 'سجل العمليات', Icons.receipt_long_outlined),
                  AcademyPremiumMenu.action<String>('empty_trash',
                      'إفراغ سلة المحذوفات', Icons.delete_sweep_outlined),
                ],
            icon: const Icon(Icons.more_horiz_rounded)),
        IconButton(
            tooltip: 'تحديث',
            onPressed: _reload,
            icon: const Icon(Icons.refresh))
      ]),
      floatingActionButton: autoHideFab(selecting || query.view == 'trash'
          ? null
          : FloatingActionButton.extended(
              onPressed: loadError == null && !busy ? () => _edit() : null,
              icon: const Icon(Icons.add),
              label: const Text('إضافة'))),
      bottomNavigationBar: selecting ? _bulkBar(visible) : null,
      body: Column(children: [
        if (busy) const LinearProgressIndicator(minHeight: 2),
        ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .50),
            child: SingleChildScrollView(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(children: [
                      // Inside the scrollable panel: long messages on a
                      // narrow phone scroll instead of overflowing the page.
                      if (viewError != null)
                        MaterialBanner(
                            forceActionsBelow: true,
                            content: Text(viewError!),
                            leading: const Icon(Icons.palette_outlined),
                            actions: [
                              TextButton(
                                  onPressed: () => setState(_readView),
                                  child: const Text('إعادة تحميل التخطيط')),
                            ]),
                      if (loadError != null)
                        MaterialBanner(
                            forceActionsBelow: true,
                            content: Text(loadError!),
                            leading: const Icon(Icons.warning_amber_rounded),
                            actions: [
                              TextButton(
                                  onPressed: _reload,
                                  child: const Text('إعادة المحاولة')),
                            ]),
                      if (widget.sectionId == 'section_06' &&
                          widget.childId == 'section_06_item_03')
                        ListTile(
                            leading: const Icon(Icons.assignment_outlined),
                            title: const Text('الاختبارات المؤسسية'),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const AcademyExamDeskScreen()))),
                      HorizonPanel(
                          padding: EdgeInsets.zero,
                          color: widget.accentColor?.withValues(alpha: .10),
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(children: [
                                Icon(
                                    switch (kind) {
                                      'resource' => Icons.library_books,
                                      'assessment' => Icons.quiz,
                                      'project' => Icons.task_alt,
                                      'lesson' => Icons.school,
                                      _ => Icons.edit_note
                                    },
                                    color: widget.accentColor),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(kindLabel,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold)),
                                      Text(
                                          'أنشئ سجلات، حدّث حالتها، وابحث عنها محلياً',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall)
                                    ]))
                              ]))),
                      const SizedBox(height: 8),
                      SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(
                                value: 'active',
                                icon: const Icon(Icons.inbox_outlined),
                                label: Text('النشطة ${current.length}')),
                            ButtonSegment(
                                value: 'archived',
                                icon: const Icon(Icons.archive_outlined),
                                label: Text('الأرشيف ($archivedCount)')),
                            ButtonSegment(
                                value: 'trash',
                                icon: const Icon(Icons.delete_outline),
                                label: Text('السلة ($trashCount)')),
                          ],
                          selected: {query.view},
                          onSelectionChanged: (v) => setState(() {
                                query = query.copyWith(view: v.first);
                                selected.clear();
                              })),
                      const SizedBox(height: 8),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: _searchController,
                          decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              hintText: 'ابحث في سجلات القسم',
                              suffixIcon: query.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'مسح البحث',
                                      onPressed: () => setState(() {
                                            _searchController.clear();
                                            query = query.copyWith(text: '');
                                          }),
                                      icon: const Icon(Icons.close))),
                          onChanged: (v) =>
                              setState(() => query = query.copyWith(text: v))),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 4, children: [
                        ChoiceChip(
                            label: const Text('الكل'),
                            selected: query.statuses.isEmpty,
                            onSelected: (_) => setState(
                                () => query = query.copyWith(statuses: {}))),
                        for (final f in SectionRecordOps.statusLabels.entries)
                          FilterChip(
                              label: Text(f.value),
                              selected: query.statuses.contains(f.key),
                              onSelected: (on) => setState(() {
                                    final s = {...query.statuses};
                                    on ? s.add(f.key) : s.remove(f.key);
                                    query = query.copyWith(statuses: s);
                                  })),
                      ]),
                      if (tagCounts.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(spacing: 6, runSpacing: 4, children: [
                          for (final t in tagCounts)
                            FilterChip(
                                avatar:
                                    const Icon(Icons.sell_outlined, size: 16),
                                label: Text('${t.key} (${t.value})'),
                                selected: query.tags.contains(t.key),
                                onSelected: (on) => setState(() {
                                      final list = [...query.tags];
                                      on ? list.add(t.key) : list.remove(t.key);
                                      query = query.copyWith(tags: list);
                                    })),
                        ]),
                      ],
                      Wrap(spacing: 8, children: [
                        Chip(label: Text('الإجمالي ${current.length}')),
                        Chip(label: Text('قيد العمل $active')),
                        Chip(label: Text('مكتمل $done')),
                        if (query.view != 'active' ||
                            query.statuses.isNotEmpty ||
                            query.tags.isNotEmpty ||
                            query.text.isNotEmpty)
                          ActionChip(
                              avatar: const Icon(Icons.filter_alt_off_outlined,
                                  size: 16),
                              label: const Text('مسح كل الفلاتر'),
                              onPressed: () =>
                                  _applyQuery(const SectionQuery())),
                      ]),
                      if (current.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(
                              child: Text('تحليل حالات السجلات',
                                  style:
                                      Theme.of(context).textTheme.titleSmall)),
                          TextButton.icon(
                              onPressed: () =>
                                  setState(() => showInsights = !showInsights),
                              icon: Icon(showInsights
                                  ? Icons.visibility_off_outlined
                                  : Icons.bar_chart),
                              label: Text(showInsights
                                  ? 'إخفاء المخطط'
                                  : 'إظهار المخطط')),
                        ]),
                        if (showInsights)
                          HorizonPanel(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                HorizonBarChart(
                                    items: [
                                      HorizonBarItem(
                                          label: 'جديد', value: newlyAdded),
                                      HorizonBarItem(
                                          label: 'قيد العمل', value: active),
                                      HorizonBarItem(
                                          label: 'مكتمل', value: done),
                                    ],
                                    onSelected: (index) => setState(() {
                                          query = query.copyWith(
                                              view: 'active',
                                              statuses: {
                                                const [
                                                  'new',
                                                  'active',
                                                  'done'
                                                ][index]
                                              });
                                        })),
                                const SizedBox(height: 8),
                                Text(
                                    'اضغط على أحد الأعمدة لتصفية السجلات من البيانات المحلية.',
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                              ])),
                      ],
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                          value: current.isEmpty ? 0 : done / current.length,
                          minHeight: 8),
                      const SizedBox(height: 6),
                      Row(children: [
                        Expanded(
                            child: AcademySelectField<String>(
                                label: 'ترتيب السجلات',
                                icon: Icons.sort_rounded,
                                value: primarySort.key,
                                options: SectionSort.keys,
                                onChanged: (value) => setState(() =>
                                    query = query.copyWith(sort: [
                                      SectionSort(value ?? 'updated',
                                          descending: primarySort.descending),
                                      ...query.sort.skip(1),
                                    ])))),
                        IconButton(
                            tooltip: primarySort.descending
                                ? 'تنازلي (اضغط للتصاعدي)'
                                : 'تصاعدي (اضغط للتنازلي)',
                            onPressed: () =>
                                setState(() => query = query.copyWith(sort: [
                                      SectionSort(primarySort.key,
                                          descending: !primarySort.descending),
                                      ...query.sort.skip(1),
                                    ])),
                            icon: Icon(primarySort.descending
                                ? Icons.arrow_downward_rounded
                                : Icons.arrow_upward_rounded)),
                        const SizedBox(width: 6),
                        Expanded(
                            child: AcademySelectField<String>(
                                label: 'ثم حسب',
                                icon: Icons.low_priority_rounded,
                                value: query.sort.length > 1
                                    ? query.sort[1].key
                                    : 'none',
                                options: {
                                  'none': 'بلا ترتيب ثانٍ',
                                  ...SectionSort.keys
                                },
                                onChanged: (value) => setState(
                                    () => query = query.copyWith(sort: [
                                          primarySort,
                                          if (value != null && value != 'none')
                                            SectionSort(value),
                                        ])))),
                      ]),
                    ])))),
        Expanded(child: _visibleRecords(visible)),
      ]),
    );
  }
}
