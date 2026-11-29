import 'package:flutter/material.dart';
import '../../../core/knowledge/knowledge_share_presence.dart';
import '../../../app/widgets/academy_design_metrics.dart';

class SharePresencePanel extends StatelessWidget {
  const SharePresencePanel(
      {super.key,
      required this.enabled,
      required this.onChanged,
      required this.peer,
      required this.error});
  final bool enabled, error;
  final ValueChanged<bool>? onChanged;
  final KnowledgeSharePresence? peer;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = peer;
    final label = error
        ? 'تعذر تحديث إشارة الحضور'
        : p == null || !p.active
            ? 'لا توجد إشارة حديثة من الطرف الآخر'
            : '${p.role == 'owner' ? 'المالك' : 'المشارك'} • ${p.mode == 'editing' ? 'يحرر مسودة' : 'يعرض المستند'} • ${p.sessionCount} جلسة';
    return Container(
        decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: AcademyDesignMetrics.borderRadius(context)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SwitchListTile(
              value: enabled,
              onChanged: onChanged,
              title: const Text('مؤشر الحضور التعاوني'),
              subtitle: const Text(
                  'اختياري؛ أثناء عرض المحرر فقط. حتى ثماني جلسات لكل طرف (الإصدار القديم يحسب جلسة واحدة). لا يرسل النص أو موضع المؤشر.')),
          if (enabled)
            ListTile(
                leading: Icon(
                    p?.active == true && !error
                        ? Icons.people_alt_outlined
                        : Icons.person_outline,
                    color: scheme.primary),
                title: Text(label),
                subtitle: const Text(
                    'الإشارة تقريبية وتنتهي خلال 45 ثانية. عدد الجلسات ليس عدد الأجهزة المادية. ليست قفلًا للتحرير.')),
        ]));
  }
}
