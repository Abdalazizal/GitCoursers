import 'package:flutter/material.dart';
import '../../../app/widgets/horizon_motion_list.dart';
import '../../../core/home/home_metric_evidence.dart';
import '../../../app/widgets/horizon_surfaces.dart';

/// Read-only metric with an auditable source and disclosed limitations.
class MetricEvidenceCard extends StatelessWidget {
  const MetricEvidenceCard({super.key, required this.metric});
  final HomeMetricEvidence metric;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '${metric.title}: ${metric.display}',
      child: HorizonPanel(
          padding: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(17),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(
                    metric.unavailable
                        ? Icons.warning_amber_rounded
                        : Icons.analytics_outlined,
                    color: metric.unavailable ? scheme.error : scheme.primary),
                const SizedBox(width: 9),
                Expanded(
                    child: Text(metric.title,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold))),
                Tooltip(
                    message: 'اضغط لقراءة مصدر الرقم وطريقة حسابه',
                    child: IconButton(
                        tooltip: 'شرح المؤشر ومصدره',
                        icon: const Icon(Icons.info_outline),
                        onPressed: () => horizonShowDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                                  title: Text(metric.title),
                                  content: SingleChildScrollView(
                                      child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        SelectableText(
                                            'المصدر المحلي: ${metric.sourceKey}'),
                                        const SizedBox(height: 12),
                                        Text('طريقة الحساب: ${metric.formula}'),
                                        const SizedBox(height: 12),
                                        Text(
                                            'حدود التفسير: ${metric.description}'),
                                      ])),
                                  actions: [
                                    TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: const Text('إغلاق'))
                                  ],
                                )))),
              ]),
              const SizedBox(height: 7),
              Text(metric.display,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color:
                          metric.unavailable ? scheme.error : scheme.primary)),
              if (metric.percentage != null) ...[
                const SizedBox(height: 7),
                LinearProgressIndicator(
                    minHeight: 7, value: metric.percentage! / 100),
              ],
              const SizedBox(height: 9),
              Text(
                  metric.unavailable
                      ? 'المصدر تالف أو غير قابل للقراءة؛ لا يُعرض صفر مضلل.'
                      : metric.description,
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              Text('المصدر: ${metric.sourceKey}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall),
            ]),
          )),
    );
  }
}
