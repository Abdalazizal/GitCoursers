import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_automation.dart';

class AcademyRecommendationAutomationPanel extends StatelessWidget {
  final AcademyRecommendationAutomationResponse data;
  final bool busy;
  final VoidCallback onEnable, onPause;
  const AcademyRecommendationAutomationPanel(
      {super.key,
      required this.data,
      required this.busy,
      required this.onEnable,
      required this.onPause});
  @override
  Widget build(BuildContext context) {
    final c = data.control,
        active = c != null && c.jobId == data.currentJobId && c.enabled;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(data.allowed
                      ? 'التشغيل الخلفي متاح وفق السياسة'
                      : 'التشغيل الخلفي غير مسموح وفق السياسة'),
                  if (c != null) ...[
                    Text(
                        'الحالة المسجلة: ${AcademyRecommendationAutomation.outcomes[c.outcome]}'),
                    Text('الإخفاقات المتتالية: ${c.failures}'),
                    if (active)
                      Text(
                          'الاستحقاق التالي: ${DateTime.fromMillisecondsSinceEpoch(c.nextRunMs).toLocal()}')
                  ],
                  if (data.currentJobId != null)
                    FilledButton(
                        onPressed:
                            busy || active || !data.allowed ? null : onEnable,
                        child: const Text('الموافقة على التشغيل الخلفي')),
                  if (active)
                    OutlinedButton(
                        onPressed: busy ? null : onPause,
                        child: const Text('إيقاف التشغيل الخلفي'))
                ])));
  }
}
