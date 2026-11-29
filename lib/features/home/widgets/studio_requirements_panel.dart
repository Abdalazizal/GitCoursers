import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/home/studio_requirement_audit.dart';

/// Read-only readiness evidence. Source code is not treated as an accepted test.
class StudioRequirementsPanel extends StatefulWidget {
  const StudioRequirementsPanel(
      {super.key, required this.cards, required this.groups});
  final int cards;
  final int groups;

  @override
  State<StudioRequirementsPanel> createState() =>
      _StudioRequirementsPanelState();
}

class _StudioRequirementsPanelState extends State<StudioRequirementsPanel> {
  StudioRequirementState? filter;

  static const labels = <StudioRequirementState, String>{
    StudioRequirementState.codePresent: 'منفذ برمجيًا • غير معتمد',
    StudioRequirementState.inProgress: 'قيد التنفيذ',
    StudioRequirementState.blocked: 'متوقف بانتظار التحقق',
    StudioRequirementState.needsDecision: 'يحتاج قرارًا',
  };

  @override
  Widget build(BuildContext context) {
    final totals = StudioRequirementAudit.counts();
    final selected = StudioRequirementAudit.requirements
        .where((item) => filter == null || item.state == filter)
        .toList();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: false,
        leading: const Icon(Icons.fact_check_outlined),
        title: const Text('حالة المتطلبات الاحترافية للاستوديو'),
        subtitle: Text(
            '${StudioRequirementAudit.requirements.length} متطلبًا • '
            '${totals[StudioRequirementState.codePresent]} منفذ برمجيًا بانتظار الاختبار • 0 معتمد للإنتاج'),
        children: [
          Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                      'هذه قائمة تدقيق وليست شهادة اكتمال: لا يتم اعتماد أي مطلب '
                      'بمجرد وجود ملفات المصدر. تشغيل Flutter وAndroid والويب لم يُتحقق منه في هذه الدفعة.'),
                  const SizedBox(height: 6),
                  const Text(
                      'القرار التنفيذي: يمنع اعتماد الإنتاج قبل تحليل Flutter، اختبار Android/Web، اختبارات Firebase Emulator، نشر قواعد الوصول، وتوثيق تجربة جهازين. تم حسم سياسة الاعتماد، ولم تُنفذ اختبارات الإطلاق بعد.'),
                  const SizedBox(height: 12),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    FilterChip(
                        label: const Text('الجميع'),
                        selected: filter == null,
                        onSelected: (_) => setState(() => filter = null)),
                    for (final state in StudioRequirementState.values)
                      FilterChip(
                        label: Text('${labels[state]} (${totals[state]})'),
                        selected: filter == state,
                        onSelected: (_) => setState(() => filter = state),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  for (final requirement in selected)
                    Card(
                      margin: const EdgeInsets.only(bottom: 7),
                      child: ExpansionTile(
                        leading: Icon(switch (requirement.state) {
                          StudioRequirementState.codePresent => Icons.code,
                          StudioRequirementState.inProgress =>
                            Icons.engineering_outlined,
                          StudioRequirementState.blocked =>
                            Icons.block_outlined,
                          StudioRequirementState.needsDecision =>
                            Icons.help_outline,
                        }),
                        title: Text('${requirement.id} • ${requirement.title}'),
                        subtitle: Text(labels[requirement.state]!),
                        children: [
                          Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    SelectableText(
                                        'مرجع المصدر: ${requirement.evidence}'),
                                    const SizedBox(height: 8),
                                    Text(
                                        'دليل القبول المطلوب: ${requirement.acceptance}'),
                                  ])),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy_all_outlined),
                    label: const Text('نسخ محضر حالة المتطلبات JSON'),
                    onPressed: () async {
                      final document = StudioRequirementAudit.snapshot(
                          cards: widget.cards, groups: widget.groups);
                      await Clipboard.setData(ClipboardData(
                          text: const JsonEncoder.withIndent('  ')
                              .convert(document)));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text(
                                'نُسخ محضر التدقيق؛ المتطلبات غير معتمدة تشغيليًا.')));
                      }
                    },
                  ),
                ],
              )),
        ],
      ),
    );
  }
}
