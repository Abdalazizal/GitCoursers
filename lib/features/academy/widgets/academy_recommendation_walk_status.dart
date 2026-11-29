import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_walk_job.dart';

class AcademyRecommendationWalkStatus extends StatelessWidget {
  final AcademyRecommendationWalkJob job;
  const AcademyRecommendationWalkStatus({super.key, required this.job});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(AcademyRecommendationWalkJob.statusLabel(job.status),
                style: Theme.of(context).textTheme.titleLarge),
            Text(
                'الخطوات: ${job.counts['steps']} / 5000 (حد تقني، وليس نسبة إكمال)'),
            Text('صفحات الدليل: ${job.counts['directoryPages']}'),
            Text('صفحات الدروس: ${job.counts['lessonPages']}'),
            Text('الدروس المفحوصة: ${job.counts['lessons']}'),
            Text(
                'سياقات الدورات التي انتهى المرور عليها: ${job.counts['courseContexts']}'),
            if (job.counts['unavailable']! > 0)
              Text('سياقات غير متاحة: ${job.counts['unavailable']}'),
            Text(
                'تنتهي المهلة UTC: ${DateTime.fromMillisecondsSinceEpoch(job.expiresAtMs, isUtc: true).toIso8601String()}'),
            const Text(
                'قد تتغير التسجيلات أو المحتويات أثناء الجولة. انتهاء المسح لا يعني إكمال الدورات أو التحقق من جميع التسجيلات المخفية أو غير المتاحة.')
          ])));
}
