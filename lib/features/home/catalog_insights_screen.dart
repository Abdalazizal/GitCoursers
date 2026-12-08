import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/reference_design_shell.dart';
import '../../app/widgets/reference_analytics.dart';
import '../../app/widgets/premium_stat_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/catalog/catalog_insights.dart';
import '../../core/catalog/catalog_visuals.dart';
import '../../core/catalog/section_repository.dart';
import '../../core/storage/local_store.dart';
import 'section_content_screen.dart';
import '../../core/knowledge/knowledge_studio.dart';
import '../../core/calendar/academic_calendar.dart';
import '../knowledge/knowledge_studio_screen.dart';
import '../calendar/academic_calendar_screen.dart';
import '../../core/library/library_catalog.dart';
import '../library/library_studio_screen.dart';
import '../../core/projects/project_tracker.dart';
import '../projects/project_tracker_screen.dart';
import '../../core/catalog/section_records.dart';

import '../../core/errors/academy_error_text.dart';

/// On-demand local search/report across all generic child workspaces.
class CatalogInsightsScreen extends StatefulWidget {
  const CatalogInsightsScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<CatalogInsightsScreen> createState() => _CatalogInsightsScreenState();
}

class _CatalogInsightsScreenState extends State<CatalogInsightsScreen> {
  late final repository = SectionRepository(widget.store);
  List<Map<String, dynamic>> sections = [];
  Map<String, List<Map<String, dynamic>>> records = {};
  List<Map<String, dynamic>> knowledge = [],
      calendar = [],
      library = [],
      projects = [],
      projectTasks = [];
  bool loading = true;
  String? error;
  String search = '', status = 'all';
  String? filterSection;
  final List<String> unreadable = [];
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final source = await repository.load();
      final next = <String, List<Map<String, dynamic>>>{};
      final invalid = <String>[];
      for (final section in source) {
        for (final child in (section['children'] as List)) {
          if (child is! Map) continue;
          final key = CatalogInsights.workspaceKey(
              section['id'].toString(), child['id'].toString());
          try {
            final raw = widget.store.read(key);
            if (raw == null) continue;
            final parsed = jsonDecode(raw);
            if (parsed is! List) {
              throw const FormatException('Wrong record type');
            }
            next[key] =
                parsed.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          } catch (_) {
            invalid.add(key);
          }
        }
      }
      List<Map<String, dynamic>> notes = [], schedule = [];
      try {
        notes = widget.store.readRecords(KnowledgeStudio.key);
        final problems = KnowledgeStudio.validate(notes);
        if (problems.isNotEmpty) throw FormatException(problems.first);
      } catch (_) {
        invalid.add(KnowledgeStudio.key);
        notes = [];
      }
      try {
        schedule = widget.store.readRecords(AcademicCalendar.key);
        final problems = AcademicCalendar.validate(schedule);
        if (problems.isNotEmpty) throw FormatException(problems.first);
      } catch (_) {
        invalid.add(AcademicCalendar.key);
        schedule = [];
      }
      List<Map<String, dynamic>> catalog = [];
      try {
        catalog = widget.store.readRecords(LibraryCatalog.itemsKey);
        final marks = widget.store.readRecords(LibraryCatalog.annotationsKey);
        final issues = LibraryCatalog.validateAll(catalog, marks);
        if (issues.isNotEmpty) throw FormatException(issues.first);
      } catch (_) {
        invalid.add(LibraryCatalog.itemsKey);
        catalog = [];
      }
      List<Map<String, dynamic>> p = [], taskItems = [];
      try {
        p = widget.store.readRecords(ProjectTracker.projectsKey);
        taskItems = widget.store.readRecords(ProjectTracker.tasksKey);
        final issues = ProjectTracker.validateAll(p, taskItems);
        if (issues.isNotEmpty) throw FormatException(issues.first);
      } catch (_) {
        invalid.add(ProjectTracker.projectsKey);
        p = [];
        taskItems = [];
      }
      if (mounted) {
        setState(() {
          sections = source;
          records = next;
          knowledge = notes;
          calendar = schedule;
          library = catalog;
          projects = p;
          projectTasks = taskItems;
          unreadable
            ..clear()
            ..addAll(invalid);
          loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = CatalogInsights.summarize(sections, records);
    final found = CatalogInsights.search(sections, records,
        query: search, status: status, sectionId: filterSection);
    final notesFound = filterSection == null || filterSection == 'section_04'
        ? KnowledgeStudio.search(knowledge, query: search)
        : <Map<String, dynamic>>[];
    final libraryFound = filterSection == null || filterSection == 'section_07'
        ? LibraryCatalog.search(library, query: search)
        : <Map<String, dynamic>>[];
    final matchingProjects =
        filterSection == null || filterSection == 'section_13'
            ? ProjectTracker.searchProjects(projects, query: search)
            : <Map<String, dynamic>>[];
    final taskResults = filterSection == null || filterSection == 'section_13'
        ? projectTasks
            .where((t) => SectionRecords.normalized(
                    '${t['title']} ${t['description']} ${t['assignee']}')
                .contains(SectionRecords.normalized(search)))
            .toList()
        : <Map<String, dynamic>>[];
    final calendarFound =
        (filterSection == null || filterSection == 'section_08')
            ? calendar
                .where((e) =>
                    e['archived'] != true &&
                    '${e['title']} ${e['notes']}'
                        .toLowerCase()
                        .contains(search.toLowerCase()))
                .toList()
            : <Map<String, dynamic>>[];
    final topSections = (summary['sections'] as List)
        .cast<Map<String, dynamic>>()
        .where((section) => (section['total'] as int) > 0)
        .toList()
      ..sort((a, b) => (b['total'] as int).compareTo(a['total'] as int));
    final leadingSections = topSections.take(5).toList();
    final notesCount = knowledge.where((e) => e['archived'] != true).length;
    final calendarCount = calendar
        .where((e) => e['archived'] != true && e['status'] != 'cancelled')
        .length;
    final libraryCount = library.where((e) => e['archived'] != true).length;
    final projectCount = projects.where((e) => e['archived'] != true).length;
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('البحث والتقارير المؤسسية المحلية'),
            actions: [
              IconButton(
                  tooltip: 'تحديث التقارير',
                  onPressed: _load,
                  icon: const Icon(Icons.refresh)),
              IconButton(
                  tooltip: 'نسخ تقرير مساحات العمل العامة CSV',
                  icon: const Icon(Icons.copy_all_outlined),
                  onPressed: loading || error != null
                      ? null
                      : () async {
                          await Clipboard.setData(ClipboardData(
                              text: CatalogInsights.toCsv(summary)));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content:
                                        Text('تم نسخ تقرير CSV إلى الحافظة')));
                          }
                        }),
            ]),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
                ? Center(child: Text('تعذر تحميل التقرير: $error'))
                : HorizonListView
                    .children(padding: const EdgeInsets.all(18), children: [
                    ReferenceHeroDeck(
                        title: 'لوحة التقارير المحلية',
                        subtitle:
                            'نظرة واحدة على السجلات والمحتوى المحفوظ على جهازك، دون افتراض أعداد مستخدمين أو بيانات خادم مؤسسي.',
                        icon: Icons.admin_panel_settings_outlined,
                        metrics: [
                          PremiumStat(
                              label: 'السجلات العامة',
                              count: summary['total'] as int,
                              icon: Icons.inventory_2_outlined),
                          PremiumStat(
                              label: 'قيد التنفيذ',
                              count: summary['active'] as int,
                              icon: Icons.pending_actions_outlined),
                          PremiumStat(
                              label: 'المكتملة',
                              count: summary['done'] as int,
                              icon: Icons.check_circle_outline),
                          PremiumStat(
                              label: 'المصادر غير المقروءة',
                              count: unreadable.length,
                              icon: Icons.warning_amber_outlined),
                        ],
                        actions: [
                          ReferenceQuickAction(
                              label: 'تحديث البيانات',
                              icon: Icons.refresh,
                              onTap: _load,
                              selected: true),
                          ReferenceQuickAction(
                              label: 'عرض كل السجلات',
                              icon: Icons.all_inbox_outlined,
                              onTap: () => setState(() {
                                    status = 'all';
                                    filterSection = null;
                                    search = '';
                                  })),
                        ]),
                    const SizedBox(height: 14),
                    ReferenceAnalyticsGrid(children: [
                      ReferenceDonutChart(
                          title: 'توزيع حالات السجلات',
                          subtitle:
                              'مساحات العمل المحلية العامة فقط؛ اضغط على حالة لتصفية النتائج.',
                          metrics: [
                            ReferenceMetric('جديد', summary['new'] as int),
                            ReferenceMetric(
                                'قيد التنفيذ', summary['active'] as int),
                            ReferenceMetric('مكتمل', summary['done'] as int),
                          ],
                          onSelect: (index) => setState(() =>
                              status = const ['new', 'active', 'done'][index])),
                      ReferenceBarsChart(
                          title: 'أكثر الأقسام نشاطًا',
                          subtitle:
                              'عدد السجلات في كل قسم؛ اضغط لتصفية البحث على القسم.',
                          metrics: [
                            for (final section in leadingSections)
                              ReferenceMetric(section['title'].toString(),
                                  section['total'] as int)
                          ],
                          onSelect: (index) => setState(() => filterSection =
                              leadingSections[index]['id'].toString())),
                      ReferenceBarsChart(
                          title: 'مصادر المحتوى',
                          subtitle:
                              'عدادات مستقلة عن السجلات العامة؛ الانتقال إلى شاشة المصدر.',
                          metrics: [
                            ReferenceMetric('الملخصات', notesCount),
                            ReferenceMetric('المواعيد', calendarCount),
                            ReferenceMetric('المكتبة', libraryCount),
                            ReferenceMetric('المشاريع', projectCount),
                          ],
                          onSelect: (index) async {
                            switch (index) {
                              case 0:
                                await Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) => KnowledgeStudioScreen(
                                            store: widget.store)));
                                break;
                              case 1:
                                await Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) => AcademicCalendarScreen(
                                            store: widget.store)));
                                break;
                              case 2:
                                await Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) => LibraryStudioScreen(
                                            store: widget.store)));
                                break;
                              case 3:
                                await Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) => ProjectTrackerScreen(
                                            store: widget.store)));
                                break;
                            }
                            if (mounted) _load();
                          }),
                    ]),
                    const SizedBox(height: 14),
                    HorizonFlow(spacing: 8, runSpacing: 8, children: [
                      HorizonInfoChip(
                          avatar: const Icon(Icons.folder_outlined),
                          label: Text('السجلات ${summary['total']}')),
                      HorizonInfoChip(
                          avatar: const Icon(Icons.pending_actions_outlined),
                          label: Text('الجارية ${summary['active']}')),
                      HorizonInfoChip(
                          avatar: const Icon(Icons.check_circle_outline),
                          label: Text('المكتملة ${summary['done']}')),
                      HorizonInfoChip(
                          avatar: const Icon(Icons.edit_note_outlined),
                          label: Text('الجديدة ${summary['new']}')),
                      HorizonInfoChip(
                          avatar: const Icon(Icons.auto_stories_outlined),
                          label: Text(
                              'الملخصات ${knowledge.where((e) => e['archived'] != true).length}')),
                      HorizonInfoChip(
                          avatar: const Icon(Icons.event_outlined),
                          label: Text(
                              'المواعيد ${calendar.where((e) => e['archived'] != true && e['status'] != 'cancelled').length}')),
                      HorizonInfoChip(
                          avatar: const Icon(Icons.local_library_outlined),
                          label: Text(
                              'المكتبة ${library.where((e) => e['archived'] != true).length}')),
                      HorizonInfoChip(
                          avatar: const Icon(Icons.view_kanban_outlined),
                          label: Text(
                              'المشاريع ${projects.where((e) => e['archived'] != true).length}')),
                    ]),
                    if (unreadable.isNotEmpty)
                      HorizonListRow(
                          leading: const Icon(Icons.warning_amber_outlined),
                          title: Text(
                              '${unreadable.length} مصدر بيانات غير قابل للقراءة'),
                          subtitle: const Text(
                              'لم يُحذف أو يستبدل أي سجل؛ المصدر غير المقروء مستبعد من التقرير.')),
                    const SizedBox(height: 10),
                    Text('الإنجاز حسب القسم',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    for (final entry in (summary['sections'] as List)
                        .cast<Map<String, dynamic>>())
                      if ((entry['total'] as int) > 0)
                        HorizonPanel(
                            padding: EdgeInsets.zero,
                            child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          '${entry['title']} • ${entry['done']}/${entry['total']} مكتمل'),
                                      const SizedBox(height: 7),
                                      LinearProgressIndicator(
                                          value: (entry['done'] as int) /
                                              (entry['total'] as int),
                                          minHeight: 8),
                                    ]))),
                    if (summary['total'] == 0)
                      const HorizonListRow(
                          leading: Icon(Icons.info_outline),
                          title: Text(
                              'لم تُسجل بيانات في مساحات العمل العامة بعد'),
                          subtitle: Text(
                              'مؤشرات الدروس والاختبارات والخطط المتخصصة تُتابع من أنظمتها الأصلية.')),
                    const SizedBox(height: 18),
                    Text('بحث متقدم',
                        style: Theme.of(context).textTheme.titleLarge),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText:
                                'ابحث بعنوان السجل أو محتواه أو اسم القسم'),
                        onChanged: (value) => setState(() => search = value)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final option in const [
                        ('all', 'الكل'),
                        ('new', 'جديد'),
                        ('active', 'قيد العمل'),
                        ('done', 'مكتمل')
                      ])
                        ChoiceChip(
                            label: Text(option.$2),
                            selected: status == option.$1,
                            onSelected: (_) =>
                                setState(() => status = option.$1)),
                    ]),
                    const SizedBox(height: 8),
                    AcademySelectField<String>(
                        key: ValueKey(filterSection),
                        label: 'تصفية بحسب القسم الرئيسي',
                        icon: Icons.filter_alt_outlined,
                        value: filterSection ?? 'all',
                        options: {
                          'all': 'جميع الأقسام',
                          for (final section in sections)
                            section['id'].toString():
                                section['title'].toString()
                        },
                        onChanged: (v) => setState(
                            () => filterSection = v == 'all' ? null : v)),
                    const SizedBox(height: 10),
                    Text(
                        'نتائج البحث (${found.length + notesFound.length + calendarFound.length + libraryFound.length + matchingProjects.length + taskResults.length})'),
                    if (notesFound.isNotEmpty) ...[
                      Text('الملخصات المرتبطة بالبحث (${notesFound.length})',
                          style: Theme.of(context).textTheme.titleMedium),
                      for (final note in notesFound.take(80))
                        HorizonListRow(
                            leading: const Icon(Icons.auto_stories),
                            title: Text(note['title'].toString()),
                            subtitle: Text(
                                'مجلد: ${note['folder']} · الإصدار ${note['version']}\n'
                                '${note['markdown']}',
                                maxLines: 2),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () async {
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => KnowledgeStudioScreen(
                                          store: widget.store)));
                              if (mounted) await _load();
                            }),
                    ],
                    if (libraryFound.isNotEmpty) ...[
                      Text('مصادر المكتبة (${libraryFound.length})',
                          style: Theme.of(context).textTheme.titleMedium),
                      for (final entry in libraryFound.take(80))
                        HorizonListRow(
                            leading: const Icon(Icons.local_library_outlined),
                            title: Text(entry['title'].toString()),
                            subtitle: Text(
                                '${LibraryCatalog.types[entry['type']]} · ${entry['author']} · التقدم ${entry['progress']}%',
                                maxLines: 2),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () async {
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => LibraryStudioScreen(
                                          store: widget.store)));
                              if (mounted) await _load();
                            }),
                    ],
                    if (matchingProjects.isNotEmpty ||
                        taskResults.isNotEmpty) ...[
                      Text(
                          'المشاريع والمهام (${matchingProjects.length + taskResults.length})',
                          style: Theme.of(context).textTheme.titleMedium),
                      for (final p in matchingProjects.take(50))
                        HorizonListRow(
                            leading: const Icon(Icons.rocket_launch_outlined),
                            title: Text(p['title'].toString()),
                            subtitle: Text(
                                ProjectTracker.statuses[p['status']] ??
                                    'مشروع'),
                            onTap: () async {
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => ProjectTrackerScreen(
                                          store: widget.store)));
                              if (mounted) await _load();
                            }),
                      for (final t in taskResults.take(80))
                        HorizonListRow(
                            leading: const Icon(Icons.task_alt_outlined),
                            title: Text(t['title'].toString()),
                            subtitle: Text(
                                'مهمة · ${ProjectTracker.taskStatuses[t['status']]}'),
                            onTap: () async {
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => ProjectTrackerScreen(
                                          store: widget.store, initialTab: 1)));
                              if (mounted) await _load();
                            }),
                    ],
                    if (calendarFound.isNotEmpty) ...[
                      Text('المواعيد (${calendarFound.length})',
                          style: Theme.of(context).textTheme.titleMedium),
                      for (final event in calendarFound.take(80))
                        HorizonListRow(
                            leading: const Icon(Icons.event_note_outlined),
                            title: Text(event['title'].toString()),
                            subtitle: Text(
                                'بداية: ${event['startUtc']} · ${AcademicCalendar.types[event['type']]}'),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () async {
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => AcademicCalendarScreen(
                                          store: widget.store, initialTab: 4)));
                              if (mounted) await _load();
                            }),
                    ],
                    if (found.isEmpty &&
                        notesFound.isEmpty &&
                        calendarFound.isEmpty &&
                        libraryFound.isEmpty &&
                        matchingProjects.isEmpty &&
                        taskResults.isEmpty)
                      HorizonEmptyState(
                          icon: Icons.inbox_outlined,
                          title: 'لا توجد سجلات مطابقة'),
                    for (final row in found.take(250))
                      HorizonListRow(
                          leading: Icon(Icons.article_outlined,
                              color: CatalogVisuals.color(row['_color'])),
                          title: Text(row['title']?.toString() ?? 'سجل'),
                          subtitle: Text(
                              '${row['_sectionTitle']} ← ${row['_childTitle']}\n'
                              '${row['body'] ?? ''}',
                              maxLines: 3),
                          trailing: const Icon(Icons.arrow_forward_ios_rounded,
                              size: 16),
                          onTap: () async {
                            await Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => SectionContentScreen(
                                    store: widget.store,
                                    sectionId: row['_sectionId'].toString(),
                                    childId: row['_childId'].toString(),
                                    title: row['_childTitle'].toString(),
                                    sectionKind: row['_childKind']?.toString(),
                                    accentColor:
                                        CatalogVisuals.color(row['_color']))));
                            if (mounted) await _load();
                          }),
                    if (found.length > 250)
                      Text(
                          'عرض أول 250 نتيجة من ${found.length}؛ ضيّق البحث لتحديد السجلات.'),
                    const SizedBox(height: 14),
                    const Text(
                        'نطاق التقرير: بيانات محلية على هذا الجهاز. أرقام الإنجاز وCSV أعلاه تخص مساحات العمل العامة، '
                        'والملخصات والتقويم والمكتبة والمشاريع تظهر بأعداد منفصلة. البحث لا يشمل محتوى الحسابات الأخرى أو الخدمات السحابية.'),
                  ]));
  }
}
