import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_action_toolbar.dart';
import '../../app/widgets/academy_filter_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import 'local_files_screen.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/library/library_catalog.dart';
import '../../core/storage/local_store.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/premium_stat_grid.dart';
import '../../app/responsive_design.dart';
import '../../app/widgets/dashboard_visual_scope.dart';

import '../../app/widgets/reference_design_shell.dart';
import '../../app/widgets/reference_analytics.dart';

import '../../core/errors/academy_error_text.dart';

/// On-device library. Text and bibliographic entries are user-provided.
/// Does not fetch remote files or assert that a URL is licensed for reuse.
class LibraryStudioScreen extends StatefulWidget {
  const LibraryStudioScreen(
      {super.key, required this.store, this.initialTab = 0});
  final LocalStore store;
  final int initialTab;
  @override
  State<LibraryStudioScreen> createState() => _LibraryStudioScreenState();
}

class _LibraryStudioScreenState extends State<LibraryStudioScreen> {
  static const _tabs = [
    'الكتب',
    'الفيديوهات',
    'الدورات',
    'الملفات',
    'المفضلة',
    'النصوص المحلية',
    'إدارة التخزين',
    'المصادر الخارجية',
    'الحقوق والتراخيص'
  ];
  static const _icons = <String, IconData>{
    'book': Icons.menu_book_outlined,
    'video': Icons.ondemand_video_outlined,
    'course': Icons.school_outlined,
    'file': Icons.description_outlined,
    'external': Icons.public_outlined,
  };
  List<Map<String, dynamic>> items = [];
  List<Map<String, dynamic>> annotations = [];
  String? itemsRaw, annotationsRaw, error;
  bool busy = false, archived = false;
  String query = '', collection = '', license = '', sort = 'recent';
  late int tab = widget.initialTab.clamp(0, 8).toInt();
  final searchController = TextEditingController();
  int _nextNumber = 0;
  Timer? _searchDebounce;
  static const _layoutKey = 'visual_library_list_v394';
  bool _listLayout = false;
  bool _layoutSaving = false;

  @override
  void initState() {
    super.initState();
    try {
      _listLayout = widget.store.read(_layoutKey) == '1';
    } catch (_) {}
    _load();
  }

  Future<void> _setListLayout(bool next) async {
    if (_layoutSaving || _listLayout == next) return;
    final previous = _listLayout;
    setState(() {
      _layoutSaving = true;
      _listLayout = next;
    });
    try {
      await widget.store.write(_layoutKey, next ? '1' : '0');
    } catch (_) {
      if (mounted) {
        setState(() => _listLayout = previous);
        _toast('تعذّر حفظ تخطيط المكتبة؛ لم تتغير موادك.');
      }
    } finally {
      if (mounted) setState(() => _layoutSaving = false);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    searchController.dispose();
    super.dispose();
  }

  void _load() {
    try {
      final loadedItems = widget.store.readRecords(LibraryCatalog.itemsKey);
      final loadedNotes =
          widget.store.readRecords(LibraryCatalog.annotationsKey);
      final errors = LibraryCatalog.validateAll(loadedItems, loadedNotes);
      if (errors.isNotEmpty) throw FormatException(errors.first);
      items = loadedItems;
      annotations = loadedNotes;
      itemsRaw = widget.store.read(LibraryCatalog.itemsKey);
      annotationsRaw = widget.store.read(LibraryCatalog.annotationsKey);
      error = null;
    } catch (e) {
      error = 'تعذر فتح المكتبة؛ لم يتم استبدال البيانات: ${describeError(e)}';
    }
  }

  void _toast(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  String _newId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_nextNumber++}';

  Future<bool> _save(List<Map<String, dynamic>> nextItems,
      List<Map<String, dynamic>> nextAnnotations) async {
    if (busy || error != null) return false;
    final issues = LibraryCatalog.validateAll(nextItems, nextAnnotations);
    if (issues.isNotEmpty) {
      _toast(issues.first);
      return false;
    }
    setState(() => busy = true);
    try {
      await widget.store.writeRecordsBatch({
        LibraryCatalog.itemsKey: nextItems,
        LibraryCatalog.annotationsKey: nextAnnotations,
      }, expectedRaw: {
        LibraryCatalog.itemsKey: itemsRaw,
        LibraryCatalog.annotationsKey: annotationsRaw,
      });
      if (mounted) {
        setState(() {
          items = nextItems;
          annotations = nextAnnotations;
          itemsRaw = widget.store.read(LibraryCatalog.itemsKey);
          annotationsRaw = widget.store.read(LibraryCatalog.annotationsKey);
        });
      }
      return true;
    } catch (e) {
      _toast(
          'تعذر الحفظ؛ لم تُعتمد التغييرات. أعد فتح الشاشة. ${describeError(e)}');
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _copy(String data, String label) async {
    await Clipboard.setData(ClipboardData(text: data));
    _toast('تم نسخ $label؛ لم يُرسل إلى خدمة خارجية.');
  }

  Future<void> _editItem([Map<String, dynamic>? current]) async {
    if (busy || error != null) return;
    final title =
        TextEditingController(text: current?['title']?.toString() ?? '');
    final author =
        TextEditingController(text: current?['author']?.toString() ?? '');
    final description =
        TextEditingController(text: current?['description']?.toString() ?? '');
    final text =
        TextEditingController(text: current?['text']?.toString() ?? '');
    final source =
        TextEditingController(text: current?['sourceUrl']?.toString() ?? '');
    final collectionController = TextEditingController(
        text: current?['collection']?.toString() ?? 'عام');
    final tags = TextEditingController(
        text: (current?['tags'] as List?)?.join('، ') ?? '');
    var type = current?['type']?.toString() ?? _typeForTab(tab);
    var rights = current?['license']?.toString() ?? 'unknown';
    String? validation;
    try {
      final submitted = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (dialogContext) => DiscardChangesGuard(
                  controllers: [
                    title,
                    author,
                    description,
                    text,
                    source,
                    collectionController,
                    tags
                  ],
                  child: StatefulBuilder(
                      builder: (dialogContext, refresh) => AlertDialog(
                            title: Text(current == null
                                ? 'إضافة مصدر إلى المكتبة'
                                : 'تحرير المصدر'),
                            content: SizedBox(
                                width: 680,
                                child: SingleChildScrollView(
                                    child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                      TextField(
                                          controller: title,
                                          maxLength: 200,
                                          decoration: const InputDecoration(
                                              labelText: 'عنوان المادة *')),
                                      TextField(
                                          controller: author,
                                          maxLength: 200,
                                          decoration: const InputDecoration(
                                              labelText: 'المؤلف أو الجهة')),
                                      AcademySelectField<String>(
                                          label: 'نوع المصدر',
                                          value: type,
                                          icon: Icons.local_library_outlined,
                                          options: LibraryCatalog.types,
                                          onChanged: (value) {
                                            if (value != null) {
                                              refresh(() => type = value);
                                            }
                                          }),
                                      AcademySelectField<String>(
                                          label:
                                              'حالة الحقوق (حسب معلومات المستخدم)',
                                          value: rights,
                                          icon: Icons.verified_user_outlined,
                                          options: LibraryCatalog.licenses,
                                          onChanged: (value) {
                                            if (value != null) {
                                              refresh(() => rights = value);
                                            }
                                          }),
                                      TextField(
                                          controller: source,
                                          maxLength: 1200,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'رابط المصدر HTTPS (اختياري)'),
                                          keyboardType: TextInputType.url),
                                      TextField(
                                          controller: collectionController,
                                          maxLength: 100,
                                          decoration: const InputDecoration(
                                              labelText: 'المجموعة')),
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: tags,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'وسوم، مفصولة بفاصلة')),
                                      TextField(
                                          controller: description,
                                          maxLines: 3,
                                          maxLength: 3000,
                                          decoration: const InputDecoration(
                                              labelText: 'ملخص / وصف المصدر')),
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.long)
                                          ],
                                          controller: text,
                                          maxLines: 7,
                                          minLines: 3,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'النص الذي تملك حق حفظه للقراءة دون اتصال',
                                              helperText:
                                                  'النص الذي تضيفه محفوظ محلياً؛ لا يوجد تنزيل تلقائي أو استخراج PDF هنا')),
                                      if (validation != null)
                                        Text(validation!,
                                            style: TextStyle(
                                                color: Theme.of(dialogContext)
                                                    .colorScheme
                                                    .error)),
                                    ]))),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(dialogContext),
                                  child: const Text('إلغاء')),
                              FilledButton(
                                  onPressed: () {
                                    try {
                                      final result = current == null
                                          ? LibraryCatalog.createItem(
                                              id: _newId('lib'),
                                              title: title.text,
                                              type: type,
                                              author: author.text,
                                              description: description.text,
                                              text: text.text,
                                              sourceUrl: source.text,
                                              license: rights,
                                              collection:
                                                  collectionController.text,
                                              tags: LibraryCatalog.tagsFromText(
                                                  tags.text))
                                          : LibraryCatalog.editItem(current,
                                              title: title.text,
                                              type: type,
                                              author: author.text,
                                              description: description.text,
                                              text: text.text,
                                              sourceUrl: source.text,
                                              license: rights,
                                              collection:
                                                  collectionController.text,
                                              tags: LibraryCatalog.tagsFromText(
                                                  tags.text));
                                      Navigator.pop(dialogContext, result);
                                    } catch (e) {
                                      refresh(
                                          () => validation = describeError(e));
                                    }
                                  },
                                  child: const Text('تحقق واحفظ'))
                            ],
                          ))));
      if (submitted != null && mounted) {
        final next = [
          for (final e in items)
            if (current == null || e['id'] != current['id']) e else submitted,
          if (current == null) submitted
        ];
        if (await _save(next, annotations)) _toast('حُفظ المصدر محلياً');
      }
    } finally {
      title.dispose();
      author.dispose();
      description.dispose();
      text.dispose();
      source.dispose();
      collectionController.dispose();
      tags.dispose();
    }
  }

  String _typeForTab(int index) {
    switch (index) {
      case 1:
        return 'video';
      case 2:
        return 'course';
      case 3:
        return 'file';
      case 7:
        return 'external';
      default:
        return 'book';
    }
  }

  Future<void> _flag(Map<String, dynamic> item, String flag) async {
    final next = [
      for (final row in items)
        if (row['id'] == item['id'])
          LibraryCatalog.toggleFlag(row, flag)
        else
          row
    ];
    await _save(next, annotations);
  }

  Future<void> _progress(Map<String, dynamic> item, int progress) async {
    final next = [
      for (final row in items)
        if (row['id'] == item['id'])
          LibraryCatalog.setProgress(row, progress)
        else
          row
    ];
    if (await _save(next, annotations)) _toast('تم تحديث تقدم القراءة');
  }

  Future<void> _annotationEditor(Map<String, dynamic> item,
      [Map<String, dynamic>? current]) async {
    if (busy || error != null) return;
    final content =
        TextEditingController(text: current?['content']?.toString() ?? '');
    final quote =
        TextEditingController(text: current?['quote']?.toString() ?? '');
    final location =
        TextEditingController(text: current?['location']?.toString() ?? '');
    var kind = current?['kind']?.toString() ?? 'note';
    String? problem;
    try {
      final result = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [content, quote, location],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: Text(current == null
                            ? 'أضف ملاحظة موثقة'
                            : 'تعديل الملاحظة'),
                        content: SizedBox(
                            width: 560,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  AcademySelectField<String>(
                                      label: 'نوع العلامة',
                                      value: kind,
                                      icon: Icons.bookmark_outline_rounded,
                                      options: const {
                                        'note': 'ملاحظة',
                                        'highlight': 'اقتباس بارز',
                                        'bookmark': 'علامة مرجعية'
                                      },
                                      onChanged: (v) {
                                        if (v != null) update(() => kind = v);
                                      }),
                                  TextField(
                                      controller: content,
                                      maxLines: 4,
                                      maxLength: 5000,
                                      decoration: const InputDecoration(
                                          labelText: 'الشرح أو الملاحظة')),
                                  TextField(
                                      controller: quote,
                                      maxLines: 2,
                                      maxLength: 1500,
                                      decoration: const InputDecoration(
                                          labelText: 'نص مقتبس اختياري')),
                                  TextField(
                                      controller: location,
                                      maxLength: 160,
                                      decoration: const InputDecoration(
                                          labelText: 'صفحة أو فصل أو توقيت')),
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
                                  final result = current == null
                                      ? LibraryCatalog.createAnnotation(
                                          id: _newId('annotation'),
                                          itemId: item['id'].toString(),
                                          content: content.text,
                                          quote: quote.text,
                                          location: location.text,
                                          kind: kind)
                                      : LibraryCatalog.editAnnotation(current,
                                          content: content.text,
                                          quote: quote.text,
                                          location: location.text);
                                  Navigator.pop(ctx, result);
                                } catch (e) {
                                  update(() => problem = describeError(e));
                                }
                              },
                              child: const Text('حفظ الملاحظة'))
                        ],
                      ))));
      if (result != null && mounted) {
        final next = [
          for (final old in annotations)
            if (current == null || old['id'] != current['id']) old else result,
          if (current == null) result
        ];
        if (await _save(items, next)) _toast('حُفظت الملاحظة وربطت بالمصدر');
      }
    } finally {
      content.dispose();
      quote.dispose();
      location.dispose();
    }
  }

  Future<void> _notes(Map<String, dynamic> item) async {
    var showArchivedNotes = false;
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
              final visible = annotations
                  .where((a) =>
                      a['itemId'] == item['id'] &&
                      a['archived'] == showArchivedNotes)
                  .toList();
              return AlertDialog(
                title: Text('ملاحظات: ${item['title']}'),
                content: SizedBox(
                    width: 570,
                    height: 340,
                    child: Column(children: [
                      SwitchListTile(
                          title: const Text('عرض الملاحظات المؤرشفة'),
                          value: showArchivedNotes,
                          onChanged: (value) =>
                              refresh(() => showArchivedNotes = value)),
                      Expanded(
                          child: HorizonListView.children(children: [
                        for (final note in visible)
                          HorizonListRow(
                              title: Text(note['content'].toString().isEmpty
                                  ? 'علامة مرجعية'
                                  : note['content'].toString()),
                              subtitle: Text(
                                  'الموقع: ${note['location']}\nالاقتباس: ${note['quote']}'),
                              isThreeLine: true,
                              onTap: showArchivedNotes
                                  ? null
                                  : () async {
                                      Navigator.pop(ctx);
                                      await _annotationEditor(item, note);
                                    },
                              trailing: IconButton(
                                  tooltip: showArchivedNotes
                                      ? 'استعادة العلامة'
                                      : 'أرشفة العلامة',
                                  icon: Icon(showArchivedNotes
                                      ? Icons.unarchive_outlined
                                      : Icons.archive_outlined),
                                  onPressed: () async {
                                    Navigator.pop(ctx);
                                    final next = [
                                      for (final e in annotations)
                                        if (e['id'] == note['id'])
                                          LibraryCatalog.archiveAnnotation(e)
                                        else
                                          e
                                    ];
                                    await _save(items, next);
                                  })),
                        if (visible.isEmpty)
                          const HorizonListRow(
                              title: Text('لا توجد ملاحظات في هذا العرض')),
                      ])),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق')),
                  FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _annotationEditor(item);
                      },
                      icon: const Icon(Icons.add_comment_outlined),
                      label: const Text('ملاحظة جديدة'))
                ],
              );
            }));
  }

  Future<void> _read(Map<String, dynamic> item) async {
    final body = item['text'] as String;
    var percentage = (item['progress'] as int).toDouble();
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => Dialog(
                child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: 840, maxHeight: 680),
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(children: [
                                Expanded(
                                    child: Text(item['title'].toString(),
                                        style: Theme.of(ctx)
                                            .textTheme
                                            .titleLarge)),
                                IconButton(
                                    tooltip: 'إغلاق القارئ',
                                    onPressed: () => Navigator.pop(ctx),
                                    icon: const Icon(Icons.close))
                              ]),
                              Text(
                                  'المؤلف: ${item['author'].toString().isEmpty ? 'غير محدد' : item['author']}'),
                              const SizedBox(height: 12),
                              Expanded(
                                  child: body.trim().isEmpty
                                      ? const Center(
                                          child: Text(
                                              'هذا المصدر فهرس بيانات فقط. أضف نصاً مصرحاً به من شاشة التحرير للقراءة دون اتصال.'))
                                      : SingleChildScrollView(
                                          child: SelectableText(body,
                                              textAlign: TextAlign.start,
                                              style: Theme.of(ctx)
                                                  .textTheme
                                                  .bodyLarge
                                                  ?.copyWith(height: 1.8)))),
                              Row(children: [
                                const Text('تقدم الدراسة'),
                                Expanded(
                                    child: Slider(
                                        value: percentage,
                                        max: 100,
                                        divisions: 20,
                                        label: '${percentage.round()}%',
                                        onChanged: (v) =>
                                            update(() => percentage = v))),
                                Text('${percentage.round()}%')
                              ]),
                              HorizonFlow(
                                  alignment: WrapAlignment.end,
                                  spacing: 8,
                                  children: [
                                    TextButton.icon(
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          _notes(item);
                                        },
                                        icon: const Icon(
                                            Icons.sticky_note_2_outlined),
                                        label: const Text('الملاحظات')),
                                    OutlinedButton.icon(
                                        onPressed: () => _copy(
                                            LibraryCatalog.citation(item),
                                            'الاستشهاد'),
                                        icon: const Icon(Icons.format_quote),
                                        label: const Text('نسخ المرجع')),
                                    FilledButton(
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          _progress(item, percentage.round());
                                        },
                                        child: const Text('حفظ التقدم')),
                                  ]),
                            ]))))));
  }

  Future<void> _import() async {
    if (busy || error != null) return;
    final controller = TextEditingController();
    String? source;
    try {
      source = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('استيراد مكتبة JSON — استبدال بعد معاينة'),
                  content: SizedBox(
                      width: 660,
                      child: TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.bulk)
                          ],
                          controller: controller,
                          maxLines: 9,
                          decoration: const InputDecoration(
                              labelText: 'الصق JSON تم تصديره من المكتبة',
                              helperText:
                                  'لا تنفذ الاستعادة قبل التأكد من النسخة؛ تحتفظ بنسخة أخرى أولاً'))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, controller.text),
                        child: const Text('فحص المحتوى'))
                  ])));
    } finally {
      controller.dispose();
    }
    if (source == null) return;
    try {
      final decoded = LibraryCatalog.decodeJson(source);
      if (!mounted) return;
      final confirm = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تأكيد استبدال المكتبة المحلية'),
                  content: Text(
                      'تم التحقق من ${decoded[LibraryCatalog.itemsKey]!.length} مادة و'
                      '${decoded[LibraryCatalog.annotationsKey]!.length} ملاحظة. '
                      'سيُستبدل الفهرس المحلي الحالي بما فيه العلامات والتقدم. '
                      'احتفظ بنسخة JSON سابقة أولاً. هل تريد الاستمرار؟'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('استبدال بعد التحقق'))
                  ]));
      if (confirm == true) {
        if (await _save(decoded[LibraryCatalog.itemsKey]!,
            decoded[LibraryCatalog.annotationsKey]!)) {
          _toast('اكتمل استيراد السجلات محلياً');
        }
      }
    } catch (e) {
      _toast('ملف مكتبة غير صالح؛ لم تُعدّل أي سجلات: ${describeError(e)}');
    }
  }

  Widget _featureCard(
      BuildContext context, Map<String, dynamic> item, double width) {
    final theme = Theme.of(context);
    final color = switch (item['type']) {
      'book' => theme.colorScheme.primary,
      'video' => theme.colorScheme.tertiary,
      'course' => theme.colorScheme.secondary,
      'file' => const Color(0xFF168477),
      _ => const Color(0xFF9060A3),
    };
    final notesCount = annotations
        .where((a) => a['itemId'] == item['id'] && a['archived'] != true)
        .length;
    return SizedBox(
        width: width,
        child: HorizonPanel(
            padding: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: AcademyDesignMetrics.scaled(context, 20),
                side: BorderSide(color: theme.colorScheme.outlineVariant)),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                      height: 7,
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                              colors: [color, color.withValues(alpha: .35)]))),
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                      color: color.withValues(alpha: .12),
                                      borderRadius: AcademyDesignMetrics.scaled(
                                          context, 14)),
                                  child: Icon(
                                      _icons[item['type']] ??
                                          Icons.book_outlined,
                                      color: color)),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(item['title'].toString(),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.w700)),
                                    Text(
                                        '${LibraryCatalog.types[item['type']]} · ${item['collection']}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall),
                                  ])),
                              IconButton(
                                  tooltip: item['favorite'] == true
                                      ? 'إلغاء المفضلة'
                                      : 'إضافة إلى المفضلة',
                                  onPressed: busy
                                      ? null
                                      : () => _flag(item, 'favorite'),
                                  icon: Icon(
                                      item['favorite'] == true
                                          ? Icons.star_rounded
                                          : Icons.star_border,
                                      color: item['favorite'] == true
                                          ? const Color(0xFFD39A25)
                                          : null)),
                            ]),
                            const SizedBox(height: 10),
                            Text(
                                item['author'].toString().isEmpty
                                    ? 'المؤلف أو المصدر غير محدد'
                                    : item['author'].toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            Text(
                                item['description'].toString().isEmpty
                                    ? 'لا يوجد وصف بعد'
                                    : item['description'].toString(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall),
                            const SizedBox(height: 12),
                            Semantics(
                                label: 'نسبة التقدم ${item['progress']} بالمئة',
                                child: LinearProgressIndicator(
                                    value: (item['progress'] as int) / 100,
                                    minHeight: 6)),
                            const SizedBox(height: 6),
                            HorizonFlow(spacing: 6, runSpacing: 6, children: [
                              HorizonInfoChip(
                                  label: Text('التقدم ${item['progress']}%'),
                                  visualDensity: VisualDensity.compact),
                              HorizonInfoChip(
                                  label: Text('$notesCount ملاحظة'),
                                  visualDensity: VisualDensity.compact),
                              if ((item['text'] as String).isNotEmpty)
                                const HorizonInfoChip(
                                    label: Text('نص متاح دون اتصال'),
                                    visualDensity: VisualDensity.compact),
                            ]),
                            const SizedBox(height: 9),
                            Wrap(spacing: 5, runSpacing: 5, children: [
                              FilledButton.tonalIcon(
                                  onPressed: () => _read(item),
                                  icon: const Icon(
                                      Icons.chrome_reader_mode_outlined),
                                  label: const Text('قراءة / تقدم')),
                              OutlinedButton.icon(
                                  onPressed: () => _notes(item),
                                  icon: const Icon(Icons.note_alt_outlined),
                                  label: const Text('ملاحظات')),
                              IconButton(
                                  tooltip: 'تعديل بيانات المصدر',
                                  onPressed:
                                      busy ? null : () => _editItem(item),
                                  icon: const Icon(Icons.edit_outlined)),
                              IconButton(
                                  tooltip: item['archived'] == true
                                      ? 'استعادة المصدر'
                                      : 'أرشفة المصدر',
                                  onPressed: busy
                                      ? null
                                      : () => _flag(item, 'archived'),
                                  icon: Icon(item['archived'] == true
                                      ? Icons.unarchive_outlined
                                      : Icons.archive_outlined)),
                              if ((item['sourceUrl'] as String).isNotEmpty)
                                IconButton(
                                    tooltip: 'نسخ رابط المصدر الآمن',
                                    onPressed: () =>
                                        _copy(item['sourceUrl'], 'رابط المصدر'),
                                    icon: const Icon(Icons.link)),
                            ]),
                          ])),
                ])));
  }

  Widget _notice(IconData icon, String title, String body) {
    final theme = Theme.of(context);
    return HorizonPanel(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: theme.colorScheme.primary),
      const SizedBox(width: 12),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(body, style: theme.textTheme.bodySmall),
      ])),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = LibraryCatalog.metrics(items, annotations);
    final type = tab == 0
        ? 'book'
        : tab == 1
            ? 'video'
            : tab == 2
                ? 'course'
                : tab == 3
                    ? 'file'
                    : tab == 7
                        ? 'external'
                        : '';
    final found = LibraryCatalog.search(items,
        query: query,
        type: type,
        collection: collection,
        license: license,
        archived: archived,
        favoritesOnly: tab == 4,
        offlineTextOnly: tab == 5,
        sort: sort);
    final collections =
        items.map((e) => e['collection'] as String).toSet().toList()..sort();
    return Scaffold(
      appBar: AcademyAppBar(
          title: const Text('المكتبة الرقمية'),
          bottom: const HorizonAppBarAccent(),
          actions: [
            IconButton(
                tooltip: 'تحميل وقراءة كتب PDF',
                icon: const Icon(Icons.upload_file),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => LocalFilesScreen(store: widget.store)))),
            IconButton(
                tooltip: 'نسخ نسخة المكتبة JSON',
                onPressed: busy || error != null
                    ? null
                    : () => _copy(LibraryCatalog.exportJson(items, annotations),
                        'نسخة المكتبة JSON'),
                icon: const Icon(Icons.file_download_outlined)),
            IconButton(
                tooltip: 'استيراد نسخة المكتبة',
                onPressed: _import,
                icon: const Icon(Icons.file_upload_outlined)),
            IconButton(
                tooltip: 'إعادة تحميل المكتبة',
                onPressed: () => setState(_load),
                icon: const Icon(Icons.refresh)),
          ]),
      floatingActionButton: autoHideFab(error != null || busy
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _editItem(),
              icon: const Icon(Icons.add),
              label: const Text('إضافة مادة'))),
      body: error != null
          ? Center(
              child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: SelectableText(error!)))
          : HorizonListView.children(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
              children: [
                  ReferenceHeroDeck(
                      title: 'المكتبة الرقمية المتكاملة',
                      subtitle:
                          'كتب ودورات ومواد محفوظة ومصادر مُرخَّصة: فهرسة وقراءة وتقدم من بيانات جهازك دون ادعاء تنزيل وسائط غير محفوظة.',
                      icon: Icons.local_library_rounded,
                      metrics: [
                        PremiumStat(
                            label: 'مواد المكتبة',
                            count: data['total'] ?? 0,
                            icon: Icons.collections_bookmark_outlined),
                        PremiumStat(
                            label: 'الكتب',
                            count: data['books'] ?? 0,
                            icon: Icons.menu_book_rounded),
                        PremiumStat(
                            label: 'الملاحظات',
                            count: data['notes'] ?? 0,
                            icon: Icons.sticky_note_2_outlined),
                        PremiumStat(
                            label: 'المنجز',
                            count: data['finished'] ?? 0,
                            icon: Icons.check_circle_outline),
                      ],
                      actions: [
                        ReferenceQuickAction(
                            label: 'الكتب',
                            icon: Icons.menu_book_rounded,
                            selected: tab == 0,
                            onTap: () => setState(() {
                                  tab = 0;
                                  license = '';
                                })),
                        ReferenceQuickAction(
                            label: 'الدورات',
                            icon: Icons.school_outlined,
                            selected: tab == 2,
                            onTap: () => setState(() {
                                  tab = 2;
                                  license = '';
                                })),
                        ReferenceQuickAction(
                            label: 'المفضلة',
                            icon: Icons.star_border_rounded,
                            selected: tab == 4,
                            onTap: () => setState(() {
                                  tab = 4;
                                  license = '';
                                })),
                        ReferenceQuickAction(
                            label: 'قراءة ملف محلي',
                            icon: Icons.picture_as_pdf_outlined,
                            onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) => LocalFilesScreen(
                                        store: widget.store)))),
                      ]),
                  const SizedBox(height: 12),
                  DashboardVisualScope(
                      store: widget.store,
                      scope: 'library',
                      title: 'التحكم في مخططات المكتبة',
                      builder: (context, options) => options.showCharts
                          ? ReferenceAnalyticsGrid(children: [
                              ReferenceDonutChart(
                                  title: 'توزيع محتوى المكتبة',
                                  subtitle:
                                      'المصادر غير المؤرشفة؛ اضغط النوع للانتقال إلى قائمته.',
                                  metrics: [
                                    for (final entry
                                        in LibraryCatalog.types.entries)
                                      ReferenceMetric(
                                          entry.value,
                                          items
                                              .where((e) =>
                                                  e['archived'] != true &&
                                                  e['type'] == entry.key)
                                              .length)
                                  ],
                                  onSelect: (index) {
                                    final selected = LibraryCatalog.types.keys
                                        .elementAt(index);
                                    setState(() {
                                      tab = const {
                                            'book': 0,
                                            'video': 1,
                                            'course': 2,
                                            'file': 3,
                                            'external': 7
                                          }[selected] ??
                                          0;
                                      license = '';
                                      archived = false;
                                    });
                                  }),
                              ReferenceBarsChart(
                                  title: 'مؤشرات المكتبة المحلية',
                                  subtitle:
                                      'أعداد محفوظة من المكتبة دون بيانات افتراضية.',
                                  metrics: [
                                    ReferenceMetric(
                                        'مواد نشطة',
                                        items
                                            .where((e) => e['archived'] != true)
                                            .length),
                                    ReferenceMetric(
                                        'المفضلة',
                                        items
                                            .where((e) =>
                                                e['archived'] != true &&
                                                e['favorite'] == true)
                                            .length),
                                    ReferenceMetric(
                                        'المنجزة', data['finished'] ?? 0),
                                    ReferenceMetric(
                                        'المؤرشفة',
                                        items
                                            .where((e) => e['archived'] == true)
                                            .length),
                                  ]),
                            ])
                          : const HorizonNotice(
                              icon: Icons.visibility_off_outlined,
                              title: 'المخططات مخفية باختيارك',
                              body:
                                  'تظل الكتب والملاحظات والمصادر محفوظة دون تغيير.')),
                  const SizedBox(height: 14),
                  SizedBox(
                      height: 48,
                      child: HorizonListView.children(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (var i = 0; i < _tabs.length; i++)
                              Padding(
                                  padding:
                                      const EdgeInsetsDirectional.only(end: 7),
                                  child: ChoiceChip(
                                      label: Text(_tabs[i]),
                                      selected: tab == i,
                                      onSelected: (_) => setState(() {
                                            tab = i;
                                            license = '';
                                          })))
                          ])),
                  if (tab == 5)
                    _notice(
                        Icons.offline_pin_outlined,
                        'نصوص محفوظة فعلياً على الجهاز',
                        'هذه ليست ملفات PDF أو فيديو تم تنزيلها. يظهر هنا فقط النص الذي أدخلته وحُفظ في المكتبة.'),
                  if (tab == 6)
                    HorizonPanel(
                        padding: EdgeInsets.zero,
                        child: Padding(
                            padding: const EdgeInsets.all(15),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('مساحة المكتبة المحلية',
                                      style: theme.textTheme.titleLarge),
                                  Text(
                                      'حجم JSON التقريبي: ${((data['localBytesApprox'] ?? 0) / 1024).toStringAsFixed(1)} كيلوبايت'),
                                  Text(
                                      'مواد مؤرشفة: ${items.where((e) => e['archived'] == true).length}'),
                                  const Text(
                                      'هذا لا يقيس الحجم الفعلي لقاعدة Hive أو أي وسائط خارجية.'),
                                  const SizedBox(height: 7),
                                  FilledButton.tonalIcon(
                                      onPressed: () => _copy(
                                          LibraryCatalog.exportJson(
                                              items, annotations),
                                          'النسخة الاحتياطية'),
                                      icon: const Icon(Icons.save_alt),
                                      label: const Text(
                                          'نسخ بيانات المكتبة كاملة')),
                                ]))),
                  if (tab == 8)
                    _notice(Icons.gavel_outlined, 'حقوق المصادر أولوية',
                        'توصيف الترخيص معلومة أدخلها المستخدم، ولا يمنح إذناً بالنشر. لا ينزل التطبيق كتباً أو وسائط خارجية تلقائياً.'),
                  const SizedBox(height: 10),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: searchController,
                      onChanged: (value) {
                        _searchDebounce?.cancel();
                        _searchDebounce =
                            Timer(const Duration(milliseconds: 260), () {
                          if (mounted) setState(() => query = value);
                        });
                      },
                      decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          labelText:
                              'ابحث بالعنوان أو المؤلف أو النص أو الوسوم أو المصدر')),
                  const SizedBox(height: 10),
                  AcademyActionToolbar(children: [
                    FilterChip(
                        label: const Text('المؤرشفة'),
                        selected: archived,
                        onSelected: (v) => setState(() => archived = v)),
                    AcademyFilterMenu<String>(
                        tooltip: 'تصفية المجموعة',
                        icon: Icons.folder_outlined,
                        value: collection,
                        options: {
                          '': 'كل المجموعات',
                          for (final c in collections) c: c
                        },
                        onSelected: (v) => setState(() => collection = v)),
                    AcademyFilterMenu<String>(
                        tooltip: 'ترتيب النتائج',
                        icon: Icons.sort_rounded,
                        value: sort,
                        options: const {
                          'recent': 'آخر تعديل',
                          'title': 'العنوان',
                          'progress': 'التقدم'
                        },
                        onSelected: (v) => setState(() => sort = v)),
                    if (tab == 8)
                      AcademyFilterMenu<String>(
                          tooltip: 'الترخيص',
                          icon: Icons.gavel_outlined,
                          value: license,
                          options: {
                            '': 'كل الحالات',
                            ...LibraryCatalog.licenses
                          },
                          onSelected: (v) => setState(() => license = v)),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                        child: Text('المواد المطابقة: ${found.length}',
                            style: theme.textTheme.titleMedium)),
                    IconButton.filledTonal(
                        tooltip: _listLayout
                            ? 'عرض شبكة البطاقات'
                            : 'عرض قائمة عريضة',
                        onPressed: _layoutSaving
                            ? null
                            : () => _setListLayout(!_listLayout),
                        icon: Icon(_listLayout
                            ? Icons.grid_view_rounded
                            : Icons.view_agenda_outlined)),
                  ]),
                  const SizedBox(height: 8),
                  if (found.length > 120)
                    _notice(
                        Icons.info_outline,
                        'تُعرض أول 120 مادة حفاظاً على السرعة',
                        'استخدم البحث والمجموعات والوسوم لتضييق النتائج.'),
                  if (found.isEmpty)
                    const HorizonEmptyState(
                        icon: Icons.inbox_outlined,
                        title: 'لا توجد مواد مطابقة',
                        body:
                            'أضف مادة جديدة، أو عدّل البحث والتصفية، أو استعرض الأرشيف.'),
                  LayoutBuilder(builder: (context, box) {
                    final columns = _listLayout
                        ? 1
                        : HorizonResponsiveDesign.content(box.maxWidth,
                            textScale:
                                MediaQuery.textScalerOf(context).scale(1));
                    const gap = 12.0;
                    final cardWidth =
                        (box.maxWidth - (columns - 1) * gap) / columns;
                    return Wrap(spacing: gap, runSpacing: gap, children: [
                      for (final item in found.take(120))
                        _featureCard(context, item, cardWidth)
                    ]);
                  }),
                ]),
    );
  }
}
