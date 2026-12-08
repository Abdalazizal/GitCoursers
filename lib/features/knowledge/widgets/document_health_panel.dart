import '../../../app/widgets/horizon_info_chip.dart';
import '../../../app/widgets/horizon_flow.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/document_health.dart';
import '../../../core/knowledge/editor/template_quality.dart';

class DocumentHealthPanel extends StatelessWidget {
  const DocumentHealthPanel(
      {super.key, required this.health, this.template, this.onJump});
  final DocumentHealth health;
  final TemplateQuality? template;
  final ValueChanged<int>? onJump;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), s = health.stats;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HorizonFlow(spacing: 8, runSpacing: 6, children: [
        for (final item in [
          ('كلمات', s.words),
          ('محارف', s.characters),
          ('بايت', s.bytes),
          ('أسطر', s.lines),
          ('عناوين', s.headings)
        ])
          HorizonInfoChip(label: Text('${item.$1}: ${item.$2}'))
      ]),
      if (template != null)
        HorizonFlow(spacing: 6, children: [
          HorizonInfoChip(label: Text('حقول: ${template!.fields.length}')),
          HorizonInfoChip(
              label: Text('حقول متكررة: ${template!.repeatedFields}')),
          HorizonInfoChip(
              label: Text('علامات مريبة: ${template!.suspiciousMarkers}'))
        ]),
      ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
              health.totalIssues == 0
                  ? Icons.check_circle_outline
                  : Icons.info_outline,
              color: health.totalIssues == 0
                  ? t.colorScheme.primary
                  : t.colorScheme.error),
          title: Text(health.totalIssues == 0
              ? 'لا ملاحظات بنيوية ضمن الفحوص المدعومة'
              : '${health.totalIssues} ملاحظة بنيوية'),
          subtitle: const Text(
              'إرشادات تنظيمية لا تحكم على صحة المعلومات ولا تغير المحتوى.')),
      for (final issue in health.issues.take(30))
        ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(issue.message),
            subtitle: Text('الموضع ${issue.offset}'),
            trailing: onJump == null ? null : const Icon(Icons.arrow_forward),
            onTap: onJump == null ? null : () => onJump!(issue.offset)),
      if (health.totalIssues > 30) const Text('عرض أول 30 ملاحظة.'),
    ]);
  }
}
