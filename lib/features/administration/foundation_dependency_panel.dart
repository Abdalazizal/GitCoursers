import 'package:flutter/material.dart';
import 'foundation_design.dart';

/// Counts-only view of the server's metadata dependency analysis.
class FoundationDependencyPanel extends StatelessWidget {
  const FoundationDependencyPanel(
      {super.key, required this.plan, required this.labels});
  final Map<dynamic, dynamic> plan;
  final Map<String, String> labels;
  @override
  Widget build(BuildContext context) {
    if (plan['available'] != true) {
      return const Card(
          child: ListTile(
              leading: Icon(Icons.warning_amber),
              title: Text('تعذر ترتيب الاعتماد'),
              subtitle:
                  Text('توجد هوية أسبوع مكررة أو بيانات لا تسمح بالتخطيط.')));
    }
    final stages = plan['stages'] is List
        ? (plan['stages'] as List).whereType<Map>().toList()
        : <Map>[];
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(Icons.account_tree_outlined,
                        color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text('مراحل اعتماد السجلات',
                            style: Theme.of(context).textTheme.titleLarge))
                  ]),
                  const SizedBox(height: 8),
                  const Text(
                      'خطة وصفية فقط؛ لا تنقل البيانات أو تمنح الموافقة على الترحيل.'),
                  LayoutBuilder(builder: (ctx, box) {
                    final children = [
                      FoundationMetric(
                          title: 'المراحل',
                          value: '${plan['stageCount']}',
                          icon: Icons.layers_outlined),
                      FoundationMetric(
                          title: 'مرتبة',
                          value: '${plan['ordered']}',
                          icon: Icons.checklist),
                      FoundationMetric(
                          title: 'محجوبة',
                          value: '${plan['blocked']}',
                          icon: Icons.warning_amber,
                          warning: plan['blocked'] != 0)
                    ];
                    return Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final c in children)
                        SizedBox(
                            width: box.maxWidth >= 600
                                ? (box.maxWidth - 16) / 3
                                : box.maxWidth,
                            child: c)
                    ]);
                  }),
                  Text(
                      'سجلات لها مراجع غير موجودة أو غير مدعومة: ${plan['missingReferences']}'),
                  for (var i = 0; i < stages.length; i++)
                    ExpansionTile(
                        key: ValueKey('dependency-stage-$i'),
                        title: Text('المرحلة ${i + 1}'),
                        subtitle: Text('${stages[i]['count']} سجل'),
                        children: [
                          if (stages[i]['sections'] is Map)
                            for (final e
                                in (stages[i]['sections'] as Map).entries)
                              ListTile(
                                  dense: true,
                                  title: Text(labels[e.key] ?? '${e.key}'),
                                  trailing: Text('${e.value}'))
                        ]),
                  if (plan['truncated'] == true)
                    const Text(
                        'تعرض أول 20 مرحلة فقط؛ العدد الإجمالي يشمل البقية.'),
                ])));
  }
}
