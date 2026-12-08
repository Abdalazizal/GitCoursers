import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/learning/content_links.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/storage/local_store.dart';
import '../../app/widgets/academy_select_field.dart';

import '../../core/errors/academy_error_text.dart';

class ContentLinksScreen extends StatefulWidget {
  const ContentLinksScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<ContentLinksScreen> createState() => _ContentLinksScreenState();
}

class _ContentLinksScreenState extends State<ContentLinksScreen> {
  static const sections = <String, String>{
    'stage3_notes': 'الملخصات',
    'stage3_books': 'المكتبة',
    'stage3_courses': 'الدورات',
    'stage3_projects': 'المشاريع التطبيقية',
    'stage3_experiments': 'التجارب',
    'stage3_research': 'الأبحاث',
    'stage3_skills': 'الكفاءات',
    'stage3_cases': 'دراسات الحالة',
    'stage3_questions': 'الأسئلة',
    'stage3_cards': 'بطاقات المراجعة',
    'stage3_interactive_lessons': 'الدروس',
    'stage3_restored_books': 'الكتب المنسقة',
  };
  late List<Map<String, dynamic>> nodes;
  late List<Map<String, dynamic>> links;
  final collections = <String, List<Map<String, dynamic>>>{};
  String? issue;
  bool readOnly = false;
  String? selectedNode;

  @override
  void initState() {
    super.initState();
    try {
      nodes = widget.store.readRecords(LearningGraph.key);
      links = widget.store.readRecords(ContentLinks.key);
      for (final key in sections.keys) {
        collections[key] = widget.store.readRecords(key);
      }
      final problems = LearningGraph.validate(nodes);
      if (problems.isNotEmpty) {
        readOnly = true;
        issue = 'بيانات خريطة المعرفة غير صالحة: ${problems.first}';
      }
      if (nodes.isNotEmpty) selectedNode = nodes.first['id'].toString();
    } catch (e) {
      nodes = [];
      links = [];
      readOnly = true;
      issue =
          'تعذرت قراءة البيانات، تم إيقاف التعديل لحمايتها: ${describeError(e)}';
    }
  }

  Future<void> addLink() async {
    if (readOnly || selectedNode == null) return;
    var section = sections.keys.first;
    String? recordId;
    final result = await horizonShowDialog<Map<String, String>>(
        context: context,
        builder: (context) => StatefulBuilder(builder: (context, refresh) {
              final records = collections[section]!;
              return AlertDialog(
                title: const Text('ربط محتوى بالمسار'),
                content: SizedBox(
                    width: 520,
                    child: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      AcademySelectField<String>(
                        label: 'نوع المحتوى',
                        icon: Icons.category_outlined,
                        value: section,
                        options: sections,
                        onChanged: (value) {
                          if (value != null) {
                            refresh(() {
                              section = value;
                              recordId = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      if (records.isEmpty)
                        const HorizonInlineEmpty(
                            'لا توجد سجلات في هذا القسم. أنشئ المحتوى أولاً.'),
                      if (records.isNotEmpty)
                        AcademySelectField<String>(
                          label: 'السجل',
                          icon: Icons.description_outlined,
                          value: recordId,
                          options: {
                            for (final record in records)
                              record['id'].toString():
                                  record['title']?.toString() ?? 'بدون عنوان'
                          },
                          onChanged: (value) => refresh(() => recordId = value),
                        ),
                    ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: recordId == null
                          ? null
                          : () => Navigator.pop(context, {
                                'collectionKey': section,
                                'recordId': recordId!
                              }),
                      child: const Text('ربط'))
                ],
              );
            }));
    if (result == null || !mounted) return;
    final candidate = <String, dynamic>{
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'title': 'ارتباط محتوى',
      'nodeId': selectedNode!,
      ...result,
      'createdAt': DateTime.now().toIso8601String(),
    };
    final proposed = [...links, candidate];
    final errors = ContentLinks.validate(proposed, nodes, collections);
    if (errors.isNotEmpty) {
      setState(() => issue = errors.first);
      return;
    }
    try {
      await widget.store.writeRecords(ContentLinks.key, proposed);
      if (mounted) {
        setState(() {
          links = proposed;
          issue = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => issue = 'فشل الحفظ: ${describeError(e)}');
    }
  }

  Future<void> removeLink(Map<String, dynamic> link) async {
    if (readOnly) return;
    final proposed = links.where((l) => l['id'] != link['id']).toList();
    try {
      await widget.store.writeRecords(ContentLinks.key, proposed);
      if (mounted) {
        setState(() {
          links = proposed;
          issue = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => issue = 'فشل الحفظ: ${describeError(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final byNode = {for (final node in nodes) node['id'].toString(): node};
    final problems = ContentLinks.validate(links, nodes, collections);
    final active = links.where((l) => l['nodeId'] == selectedNode).toList();
    return Scaffold(
      appBar: AcademyAppBar(title: const Text('الربط التعليمي المتقدم')),
      floatingActionButton: autoHideFab(readOnly || selectedNode == null
          ? null
          : FloatingActionButton.extended(
              onPressed: addLink,
              icon: const Icon(Icons.link),
              label: const Text('ربط محتوى'))),
      body: HorizonListView
          .children(padding: const EdgeInsets.all(16), children: [
        const HorizonNotice(
            icon: Icons.hub_outlined,
            title: 'ربط المحتوى بالمعرفة',
            body:
                'اربط الدروس والكتب والمشاريع والتجارب والاختبارات بعناصر خريطة المعرفة. الربط لا يغيّر المحتوى الأصلي.'),
        if (issue != null)
          HorizonNotice(
              icon: Icons.error_outline, title: issue!, isError: true),
        if (problems.isNotEmpty)
          HorizonNotice(
              icon: Icons.warning_amber,
              title: 'تنبيه: ${problems.length} ارتباطات تحتاج مراجعة.',
              body: problems.first),
        if (nodes.isEmpty)
          const Padding(
              padding: EdgeInsets.all(20),
              child: Text('أنشئ عناصر خريطة المعرفة أولاً من مركز الدراسة.')),
        if (nodes.isNotEmpty)
          AcademySelectField<String>(
            label: 'العنصر المعرفي',
            icon: Icons.hub_outlined,
            value: selectedNode,
            options: {
              for (final node in nodes)
                node['id'].toString():
                    '${node['title']} — ${LearningGraph.levels[node['level'] as int]}'
            },
            onChanged: (value) => setState(() => selectedNode = value),
          ),
        const SizedBox(height: 16),
        Text('المحتوى المرتبط (${active.length})',
            style: Theme.of(context).textTheme.titleLarge),
        if (active.isEmpty)
          const Padding(
              padding: EdgeInsets.all(20),
              child: Text('لا توجد روابط لهذا العنصر حتى الآن.')),
        for (final link in active)
          Builder(builder: (context) {
            final section = link['collectionKey']?.toString() ?? '';
            final recordId = link['recordId']?.toString() ?? '';
            Map<String, dynamic>? record;
            for (final item
                in collections[section] ?? <Map<String, dynamic>>[]) {
              if (item['id']?.toString() == recordId) {
                record = item;
                break;
              }
            }
            return HorizonListRow(
                leading: Icon(record == null
                    ? Icons.warning_amber
                    : Icons.menu_book_outlined),
                title:
                    Text(record?['title']?.toString() ?? 'سجل مفقود أو محذوف'),
                subtitle: Text(
                    '${sections[section] ?? section} • ${byNode[link['nodeId']]?['title'] ?? 'عنصر مفقود'}'),
                trailing: IconButton(
                    tooltip: 'إزالة الارتباط فقط',
                    icon: const Icon(Icons.link_off),
                    onPressed: readOnly ? null : () => removeLink(link)));
          }),
        const SizedBox(height: 90),
      ]),
    );
  }
}
