import 'package:flutter/material.dart';
import '../../../app/widgets/academy_design_metrics.dart';

/// Compact semantic indicators from actual editor state, not mocked progress.
class ShareEditorStatusPanel extends StatelessWidget {
  const ShareEditorStatusPanel(
      {super.key,
      required this.revision,
      required this.canEdit,
      required this.dirty,
      required this.uncertain,
      required this.conflict,
      required this.checkpointActive,
      required this.message});
  final int revision;
  final bool canEdit, dirty, uncertain, conflict, checkpointActive;
  final String message;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme,
        attention = uncertain || conflict;
    return Container(
        decoration: BoxDecoration(
            color:
                attention ? scheme.errorContainer : scheme.secondaryContainer,
            borderRadius: AcademyDesignMetrics.borderRadius(context)),
        padding: const EdgeInsets.all(12),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(
                attention
                    ? Icons.warning_amber_rounded
                    : Icons.description_outlined,
                color: attention
                    ? scheme.onErrorContainer
                    : scheme.onSecondaryContainer),
            const SizedBox(width: 8),
            Expanded(
                child: Text(
                    'المراجعة $revision • ${canEdit ? 'تحرير' : 'قراءة فقط'}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: attention
                            ? scheme.onErrorContainer
                            : scheme.onSecondaryContainer)))
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            Chip(label: Text(dirty ? 'مسودة محلية' : 'النص مطابق للأساس')),
            if (checkpointActive) const Chip(label: Text('حفظ خاص مفعّل')),
            if (uncertain) const Chip(label: Text('طلب غير مؤكد')),
            if (conflict) const Chip(label: Text('مراجعة تعارض'))
          ]),
          Text(message,
              style: TextStyle(
                  color: attention
                      ? scheme.onErrorContainer
                      : scheme.onSecondaryContainer)),
        ]));
  }
}
