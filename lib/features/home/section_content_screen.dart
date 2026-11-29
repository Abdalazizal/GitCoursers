import '../assessments/academy_exam_desk_screen.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import '../../core/storage/local_store.dart';
import '../../core/catalog/section_records.dart';
import '../../core/catalog/section_view_preferences.dart';
import '../../app/widgets/horizon_charts.dart';

/// A local-first content area for catalog entries that do not yet have a dedicated module.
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

class _SectionContentScreenState extends State<SectionContentScreen> {
  String? loadError;
  String? _loadedRaw;
  bool showArchived = false;
  bool showInsights = true;
  SectionViewOptions viewOptions = const SectionViewOptions();
  String? viewError;
  bool savingView = false;
  late final String keyName =
      'section_content_${widget.sectionId}_${widget.childId}';
  late List<Map<String, dynamic>> entries = _load();

  @override
  void initState() {
    super.initState();
    _readView();
  }

  void _readView() {
    try {
      viewOptions = SectionViewPreferences.read(
          widget.store.readRecords(SectionViewPreferences.key),
          widget.sectionId);
      viewError = null;
    } catch (e) {
      viewError = 'تعذر قراءة تخصيص القسم، لم يتم استبداله: $e';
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذر حفظ تخطيط القسم: $e')));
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

  Widget _recordTile(Map<String, dynamic> item) {
    // The filter returns original record references; the index is stable for
    // edits and archival, even after sorting the visible projection.
    final originalIndex = entries.indexOf(item);
    return HorizonPanel(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: EdgeInsets.all(switch (viewOptions.density) {
        'airy' => 20,
        'compact' => 9,
        'ultra' => 6,
        _ => 14,
      }),
      onTap: loadError == null ? () => _edit(originalIndex) : null,
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Icon(
            item['status'] == 'done'
                ? Icons.check_circle
                : item['status'] == 'active'
                    ? Icons.pending_actions
                    : Icons.article_outlined,
            color: widget.accentColor ?? Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item['title']?.toString() ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall),
          if (viewOptions.showDetails) ...[
            const SizedBox(height: 5),
            Text(
                '${item['body'] ?? ''}\n${item['extra'] ?? ''}\n${item['tags'] ?? ''}',
                maxLines: viewOptions.density == 'ultra' ? 1 : 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ])),
        IconButton(
            tooltip: SectionRecords.isArchived(item) ? 'استعادة' : 'أرشفة',
            icon: Icon(SectionRecords.isArchived(item)
                ? Icons.unarchive_outlined
                : Icons.archive_outlined),
            onPressed:
                loadError == null ? () => _toggleArchive(originalIndex) : null),
      ]),
    );
  }

  Widget _visibleRecords(List<Map<String, dynamic>> visible) {
    if (visible.isEmpty) {
      return const Center(
          child: Text('لا توجد سجلات مطابقة. اضغط إضافة للبدء.'));
    }
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final grid = viewOptions.layout == 'grid' ||
          (viewOptions.layout == 'inherit' && width >= 730);
      if (!grid || width < 500) {
        return HorizonListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: visible.length,
            itemBuilder: (_, index) => _recordTile(visible[index]));
      }
      final suggested = width >= 1100 ? 3 : 2;
      final count = (viewOptions.columns == 0 ? suggested : viewOptions.columns)
          .clamp(1, (width / 245).floor().clamp(1, 4))
          .toInt();
      final extent = switch (viewOptions.density) {
        'airy' => viewOptions.showDetails ? 200.0 : 144.0,
        'compact' => viewOptions.showDetails ? 142.0 : 105.0,
        'ultra' => viewOptions.showDetails ? 122.0 : 96.0,
        _ => viewOptions.showDetails ? 165.0 : 122.0,
      };
      return GridView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: visible.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: count,
              mainAxisExtent: extent,
              mainAxisSpacing: 7,
              crossAxisSpacing: 7),
          itemBuilder: (_, index) => _recordTile(visible[index]));
    });
  }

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
      loadError = null;
      return rows;
    } catch (e) {
      loadError =
          'سجلات القسم غير قابلة للقراءة. لن تُستبدل البيانات حتى تُحل المشكلة: $e';
      return [];
    }
  }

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
  String search = '';
  String filter = 'all';
  String sortBy = 'recent';
  Future<void> _commit(List<Map<String, dynamic>> next) async {
    if (loadError != null) return;
    try {
      await widget.store.writeRecordsBatch({keyName: next},
          expectedRaw: {keyName: _loadedRaw});
      if (mounted) {
        setState(() {
          entries = next;
          _loadedRaw = widget.store.read(keyName);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text('تعذر حفظ سجلات القسم. لم تُستبدل النسخة المحفوظة: $e')));
      }
    }
  }

  Future<void> _edit([int? index]) async {
    if (loadError != null) return;
    final old = index == null ? null : entries[index];
    final title = TextEditingController(text: old?['title']?.toString() ?? '');
    final body = TextEditingController(text: old?['body']?.toString() ?? '');
    final extra = TextEditingController(text: old?['extra']?.toString() ?? '');
    final tags = TextEditingController(text: old?['tags']?.toString() ?? '');
    var priority = old?['priority'] is int ? old!['priority'] as int : 2;
    var status = old?['status']?.toString() ?? 'new';
    try {
      final ok = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text(index == null ? 'إضافة محتوى' : 'تعديل المحتوى'),
                  content: SizedBox(
                      width: 520,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        TextField(
                            controller: title,
                            decoration:
                                const InputDecoration(labelText: 'العنوان')),
                        const SizedBox(height: 12),
                        TextField(
                            controller: body,
                            minLines: 5,
                            maxLines: 12,
                            decoration: const InputDecoration(
                                labelText: 'التفاصيل والملاحظات')),
                        const SizedBox(height: 12),
                        TextField(
                            controller: extra,
                            decoration: InputDecoration(labelText: extraLabel)),
                        const SizedBox(height: 12),
                        TextField(
                            controller: tags,
                            decoration: const InputDecoration(
                                labelText: 'وسوم بحث (افصل بفاصلة)')),
                        const SizedBox(height: 12),
                        StatefulBuilder(
                            builder: (ctx, update) => Column(children: [
                                  AcademySelectField<String>(
                                      label: 'حالة العمل',
                                      icon: Icons.task_alt_rounded,
                                      value: status,
                                      options: const {
                                        'new': 'جديد',
                                        'active': 'قيد العمل',
                                        'done': 'مكتمل'
                                      },
                                      onChanged: (v) {
                                        if (v != null) update(() => status = v);
                                      }),
                                  const SizedBox(height: 10),
                                  AcademySelectField<int>(
                                      label: 'أولوية السجل',
                                      icon: Icons.flag_outlined,
                                      value: priority,
                                      options: const {
                                        1: 'عالية',
                                        2: 'عادية',
                                        3: 'منخفضة'
                                      },
                                      onChanged: (v) {
                                        if (v != null) {
                                          update(() => priority = v);
                                        }
                                      }),
                                ])),
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حفظ'))
                  ]));
      if (ok != true || title.text.trim().isEmpty) return;
      final record = {
        'id': old?['id'] ?? DateTime.now().microsecondsSinceEpoch.toString(),
        'title': title.text.trim(),
        'body': body.text.trim(),
        'extra': extra.text.trim(),
        'tags': tags.text.trim(),
        'status': status,
        'priority': priority,
        'kind': kind,
        'updatedAt': DateTime.now().toIso8601String()
      };
      final next = entries.map((e) => Map<String, dynamic>.from(e)).toList();
      if (index == null) {
        next.insert(0, record);
      } else {
        next[index] = record;
      }
      await _commit(next);
    } finally {
      title.dispose();
      body.dispose();
      extra.dispose();
      tags.dispose();
    }
  }

  Future<void> _toggleArchive(int index) async {
    if (loadError != null) return;
    final record = entries[index];
    final archived = SectionRecords.isArchived(record);
    final approved = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(archived ? 'استعادة السجل؟' : 'أرشفة السجل؟'),
                content: const Text(
                    'يبقى المحتوى محفوظاً ويمكن استعادته لاحقاً من تبويب المؤرشف.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(archived ? 'استعادة' : 'أرشفة'))
                ]));
    if (approved != true || !mounted) return;
    final next = entries.map((e) => Map<String, dynamic>.from(e)).toList();
    next[index] = SectionRecords.setArchived(record,
        archived: !archived, now: DateTime.now());
    await _commit(next);
  }

  @override
  Widget build(BuildContext context) {
    final visible = SectionRecords.filtered(entries,
        query: search, status: filter, archived: showArchived);
    visible.sort((a, b) => sortBy == 'title'
        ? a['title'].toString().compareTo(b['title'].toString())
        : sortBy == 'priority'
            ? ((a['priority'] as int?) ?? 2)
                .compareTo((b['priority'] as int?) ?? 2)
            : (b['updatedAt'] ?? '')
                .toString()
                .compareTo((a['updatedAt'] ?? '').toString()));
    final current =
        entries.where((e) => !SectionRecords.isArchived(e)).toList();
    final done = current.where((e) => e['status'] == 'done').length;
    final active = current.where((e) => e['status'] == 'active').length;
    final newlyAdded = current.where((e) => e['status'] == 'new').length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), actions: [
        IconButton(
            tooltip: 'نسخ سجلات القسم بصيغة JSON',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(
                  text: const JsonEncoder.withIndent('  ').convert(entries)));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text(
                        'نُسخت بيانات هذا القسم إلى الحافظة؛ احتفظ بها في مكان آمن.')));
              }
            }),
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
        IconButton(
            tooltip: 'تحديث',
            onPressed: () => setState(() {
                  entries = _load();
                  _readView();
                }),
            icon: const Icon(Icons.refresh))
      ]),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: loadError == null ? () => _edit() : null,
          icon: const Icon(Icons.add),
          label: const Text('إضافة')),
      body: Column(children: [
        if (viewError != null)
          MaterialBanner(
              content: Text(viewError!),
              leading: const Icon(Icons.palette_outlined),
              actions: [
                TextButton(
                    onPressed: () => setState(_readView),
                    child: const Text('إعادة تحميل التخطيط')),
              ]),
        if (loadError != null)
          MaterialBanner(
              content: Text(loadError!),
              leading: const Icon(Icons.warning_amber_rounded),
              actions: [
                TextButton(
                    onPressed: () => setState(() => entries = _load()),
                    child: const Text('إعادة المحاولة')),
              ]),
        ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .50),
            child: SingleChildScrollView(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(children: [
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
                      TextField(
                          decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'ابحث في سجلات القسم'),
                          onChanged: (v) => setState(() => search = v)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        for (final f in const {
                          'all': 'الكل',
                          'new': 'جديد',
                          'active': 'قيد العمل',
                          'done': 'مكتمل'
                        }.entries)
                          ChoiceChip(
                              label: Text(f.value),
                              selected: filter == f.key,
                              onSelected: (_) =>
                                  setState(() => filter = f.key)),
                      ]),
                      Wrap(spacing: 8, children: [
                        Chip(label: Text('الإجمالي ${current.length}')),
                        FilterChip(
                            label: Text(
                                'الأرشيف (${entries.length - current.length})'),
                            selected: showArchived,
                            onSelected: (v) =>
                                setState(() => showArchived = v)),
                        Chip(label: Text('قيد العمل $active')),
                        Chip(label: Text('مكتمل $done')),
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
                                          filter = const [
                                            'new',
                                            'active',
                                            'done'
                                          ][index];
                                          showArchived = false;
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
                      AcademySelectField<String>(
                          label: 'ترتيب السجلات',
                          icon: Icons.sort_rounded,
                          value: sortBy,
                          options: const {
                            'recent': 'الأحدث أولاً',
                            'title': 'حسب العنوان',
                            'priority': 'حسب الأولوية'
                          },
                          onChanged: (value) =>
                              setState(() => sortBy = value ?? 'recent')),
                    ])))),
        Expanded(child: _visibleRecords(visible)),
      ]),
    );
  }
}
