import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/document_line_difference.dart';

class DocumentConflictDetail extends StatefulWidget {
  const DocumentConflictDetail(
      {super.key, required this.cloud, required this.local});
  final Map<String, dynamic> cloud, local;
  @override
  State<DocumentConflictDetail> createState() => _DocumentConflictDetailState();
}

class _DocumentConflictDetailState extends State<DocumentConflictDetail> {
  int limit = 40;
  @override
  Widget build(BuildContext context) {
    final cloud = widget.cloud, local = widget.local;
    final diff = DocumentLineDifference.compare(
        cloud['markdown'] as String? ?? '', local['markdown'] as String? ?? '');
    final scheme = Theme.of(context).colorScheme;
    const labels = {
      'title': 'العنوان',
      'folder': 'المجلد',
      'sourceRef': 'المرجع',
      'status': 'الحالة',
      'version': 'المراجعة',
      'archived': 'الأرشفة'
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final e in labels.entries)
        if (cloud[e.key] != local[e.key])
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                  '${e.value}: السحابي ${cloud[e.key] ?? '—'} | المحلي ${local[e.key] ?? '—'}')),
      Text(
          'أسطر متطابقة في البداية: ${diff.commonPrefix}، وفي النهاية: ${diff.commonSuffix}'),
      if (diff.changes.isEmpty)
        const HorizonInlineEmpty(
            'لا يوجد اختلاف في نص المستند؛ قد تختلف البيانات أو المراجعات.'),
      for (final c in diff.changes.take(limit))
        Container(
            padding: const EdgeInsets.all(6),
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
                color: c.kind == 'cloud'
                    ? scheme.errorContainer
                    : c.kind == 'local'
                        ? scheme.secondaryContainer
                        : scheme.surfaceContainerLow,
                borderRadius: AcademyDesignMetrics.scaled(context, 6)),
            child: Text(
                '${c.kind == 'cloud' ? 'سحابي' : c.kind == 'local' ? 'محلي' : 'مشترك'}: ${c.text.isEmpty ? 'سطر فارغ' : c.text.length > 500 ? '${c.text.substring(0, 500)}…' : c.text}',
                style: TextStyle(
                    color: c.kind == 'cloud'
                        ? scheme.onErrorContainer
                        : c.kind == 'local'
                            ? scheme.onSecondaryContainer
                            : scheme.onSurface))),
      if (diff.changes.length > limit)
        OutlinedButton(
            onPressed: () => setState(() => limit += 40),
            child:
                Text('عرض المزيد من الأسطر (${diff.changes.length - limit})')),
      if (diff.truncated)
        const Text(
            'معاينة محدودة لحماية الأداء؛ لا يُقتطع المستند عند المزامنة.'),
    ]);
  }
}
