import 'package:flutter/material.dart';
import '../../../app/widgets/horizon_surfaces.dart';

/// Explainable suggestions with explicit actions; no automated data changes.
class StudentDashboardRecommendationsPanel extends StatelessWidget {
  const StudentDashboardRecommendationsPanel(
      {super.key, required this.suggestions, required this.onAction});
  final List<Map<String, String>> suggestions;
  final void Function(String action) onAction;

  @override
  Widget build(BuildContext context) => HorizonPanel(
          child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('توصيات دراسية قابلة للتنفيذ',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 5),
          Text('اقتراحات محلية مبنية على السجلات، مع سبب واضح لكل اقتراح.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          for (final item in suggestions)
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                    child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(children: [
                          const Icon(Icons.lightbulb_outline),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(item['title'] ?? '',
                                    style:
                                        Theme.of(context).textTheme.titleSmall),
                                Text(item['reason'] ?? ''),
                              ])),
                          const SizedBox(width: 8),
                          IconButton(
                              tooltip: 'تنفيذ الاقتراح',
                              icon: const Icon(Icons.arrow_forward_ios),
                              onPressed: () =>
                                  onAction(item['action'] ?? 'refresh')),
                        ])))),
        ]),
      ));
}
