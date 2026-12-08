import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/academy/curriculum_prerequisite_governance.dart';
import '../../core/academy/academy_duration.dart';
import '../../core/academy/curriculum_audit_export.dart';
import 'package:flutter/services.dart';
import '../../app/widgets/academy_select_field.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/curriculum_quality.dart';
import '../../core/academy/curriculum_publication.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Shows data-backed diagnostics and study coverage, never fictitious KPIs.
class CurriculumQualityScreen extends StatefulWidget {
  const CurriculumQualityScreen(
      {super.key, required this.store, required this.canEdit});
  final LocalStore store;
  final bool canEdit;
  @override
  State<CurriculumQualityScreen> createState() =>
      _CurriculumQualityScreenState();
}

class _CurriculumQualityScreenState extends State<CurriculumQualityScreen> {
  String filter = 'all', query = '';
  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    if (!widget.canEdit) {
      return const Scaffold(
          body: Center(
              child: Text('لا توجد صلاحية لمراجعة سجلات إعداد المناهج.')));
    }
    final theme = Theme.of(context);
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('جودة المناهج وتغطية الدراسة'),
            actions: [
              IconButton(
                  tooltip: 'نسخ تقرير جودة المناهج دون بيانات المتعلمين',
                  icon: const Icon(Icons.copy_all_outlined),
                  onPressed: () async {
                    try {
                      final nodes =
                          widget.store.readRecords(AcademyCurriculum.nodesKey);
                      final links =
                          widget.store.readRecords(AcademyCurriculum.linksKey);
                      final report = CurriculumAuditExport.encode(
                          nodes: nodes, links: links);
                      await Clipboard.setData(ClipboardData(text: report));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text(
                                'نُسخ تقرير الجودة المحلي دون سجلات تقدم المتعلمين')));
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content:
                                Text('تعذر نسخ التقرير: ${describeError(e)}')));
                      }
                    }
                  }),
            ]),
        body: ValueListenableBuilder<int>(
            valueListenable: widget.store.revision,
            builder: (context, _, __) {
              try {
                final nodes =
                    widget.store.readRecords(AcademyCurriculum.nodesKey);
                final links =
                    widget.store.readRecords(AcademyCurriculum.linksKey);
                final progress = widget.store.readRecords(LessonProgress.key);
                final issues = [
                  ...AcademyCurriculum.validateAll(nodes, links),
                  ...LessonProgress.validate(progress)
                ];
                if (issues.isNotEmpty) throw FormatException(issues.first);
                final status = CurriculumQuality.statusCounts(nodes);
                final study = CurriculumQuality.lessonCoverage(nodes, progress);
                final coverageIndex =
                    CurriculumQuality.coverageIndex(nodes, progress);
                final selected = nodes.where((n) {
                  if (filter != 'all' && n['type'] != filter) return false;
                  return query.trim().isEmpty ||
                      n['title']
                          .toString()
                          .toLowerCase()
                          .contains(query.trim().toLowerCase());
                }).toList();
                return HorizonListView
                    .children(padding: const EdgeInsets.all(16), children: [
                  HorizonPanel(
                      padding: EdgeInsets.zero,
                      variant: HorizonPanelVariant.filled,
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('تقرير من سجلات الجهاز',
                                    style: theme.textTheme.titleLarge),
                                const Text(
                                    'الإنجاز هنا يعني إقرار دراسة، وليس شهادة إتقان أو اعتماداً مؤسسياً.'),
                                const SizedBox(height: 12),
                                HorizonFlow(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      HorizonInfoChip(
                                          label: Text(
                                              'منشور: ${status['published']}')),
                                      HorizonInfoChip(
                                          label: Text(
                                              'قيد المراجعة: ${status['in_review']}')),
                                      HorizonInfoChip(
                                          label: Text(
                                              'مسودة: ${status['draft']}')),
                                      HorizonInfoChip(
                                          label: Text(
                                              'دروس مرئية: ${study['publishedLessons']}')),
                                      HorizonInfoChip(
                                          label: Text(
                                              'دروس مسجلة مكتملة: ${study['completed']}')),
                                    ]),
                              ]))),
                  const SizedBox(height: 12),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      decoration: const InputDecoration(
                          labelText: 'بحث في المناهج',
                          prefixIcon: Icon(Icons.search)),
                      onChanged: (v) => setState(() => query = v)),
                  const SizedBox(height: 10),
                  AcademySelectField<String>(
                      label: 'مستوى المنهج',
                      value: filter,
                      icon: Icons.school_outlined,
                      options: {
                        'all': 'جميع المستويات',
                        for (final type in AcademyCurriculum.types)
                          type: AcademyCurriculum.titles[type]!
                      },
                      onChanged: (v) => setState(() => filter = v ?? 'all')),
                  const SizedBox(height: 12),
                  if (selected.isEmpty)
                    HorizonEmptyState(
                        icon: Icons.inbox_outlined,
                        title: 'لا توجد سجلات مطابقة'),
                  for (final node in selected)
                    _nodeCard(node, nodes, links, coverageIndex),
                ]);
              } catch (e) {
                return Center(
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: SelectableText(
                            'بيانات غير قابلة للفحص. لم نعدّل أي سجل: ${describeError(e)}')));
              }
            }));
  }

  Widget _nodeCard(
      Map<String, dynamic> node,
      List<Map<String, dynamic>> nodes,
      List<Map<String, dynamic>> links,
      Map<String, StudyCoverage> coverageIndex) {
    final issues = CurriculumQuality.nodeIssues(node, nodes, links);
    final coverage =
        coverageIndex[node['id'].toString()] ?? StudyCoverage.empty;
    final publicationIssues = node['status'] == 'approved'
        ? CurriculumPublication.issues(node: node, nodes: nodes, links: links)
        : const <String>[];
    final nodeId = node['id'].toString();
    final isDependency = node['type'] == 'lesson' || node['type'] == 'skill';
    final affected = isDependency
        ? CurriculumPrerequisiteGovernance.affectedDependents(
            id: nodeId, nodes: nodes, links: links)
        : const <String>[];
    final missing = isDependency
        ? CurriculumPrerequisiteGovernance.unpublishedRequirements(
            id: nodeId, nodes: nodes, links: links)
        : const <String>[];
    final isTree = {
      'field',
      'discipline',
      'track',
      'program',
      'course',
      'unit',
      'week'
    }.contains(node['type']);
    return HorizonPanel(
        padding: EdgeInsets.zero,
        child: ExpansionTile(
            leading: Icon(issues.isEmpty
                ? Icons.check_circle_outline
                : Icons.rule_outlined),
            title: Text(node['title'].toString()),
            subtitle: Text(
                '${AcademyCurriculum.titles[node['type']] ?? node['type']} · '
                '${AcademyCurriculum.stateLabels[node['status']] ?? node['status']} · '
                '${issues.length} ملاحظات جودة'),
            childrenPadding: const EdgeInsets.all(16),
            children: [
              if (isDependency) ...[
                HorizonListRow(
                    leading: const Icon(Icons.account_tree_outlined),
                    title: Text(
                        'تأثير تغيير المتطلبات: ${affected.length} عنصر تابع'),
                    subtitle: affected.isEmpty
                        ? const HorizonInlineEmpty('لا توجد تبعيات لاحقة')
                        : Text(affected.join('، '))),
                if (missing.isNotEmpty)
                  HorizonListRow(
                      leading: const Icon(Icons.warning_amber_outlined),
                      title:
                          Text('متطلبات سابقة غير منشورة: ${missing.length}'),
                      subtitle: Text(missing.join('، '))),
              ],
              if (node['status'] == 'approved')
                HorizonListRow(
                    leading: Icon(publicationIssues.isEmpty
                        ? Icons.verified_outlined
                        : Icons.rule_outlined),
                    title: Text(publicationIssues.isEmpty
                        ? 'جاهز للنشر المحلي بعد التأكيد'
                        : 'عوائق النشر المحلي: ${publicationIssues.length}'),
                    subtitle: publicationIssues.isEmpty
                        ? null
                        : Text(publicationIssues.join(' • '))),
              if (isTree || node['type'] == 'lesson') ...[
                Row(children: [
                  Expanded(
                      child: Text(
                          'دروس منشورة في هذا الفرع: ${coverage.total} · '
                          'أكمل المتعلم ${coverage.completed} · قيد الدراسة ${coverage.active}'))
                ]),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: coverage.fraction, minHeight: 7),
                const SizedBox(height: 8),
                Text(
                    'المدة المخططة للدروس: ${AcademyDuration.format(coverage.plannedSeconds)}'),
              ],
              if (issues.isEmpty)
                const HorizonListRow(
                    leading: Icon(Icons.verified_outlined),
                    title: Text('لا توجد ملاحظات من الفحوص المحلية المتاحة'),
                    subtitle:
                        Text('ليس اعتماداً علمياً أو أمنياً أو اختبار تشغيل.')),
              for (final reason in issues)
                HorizonListRow(
                    dense: true,
                    leading: const Icon(Icons.info_outline),
                    title: Text(reason)),
            ]));
  }
}
