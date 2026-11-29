import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_walk_job.dart';

class AcademyRecommendationWalkControls extends StatelessWidget {
  final AcademyRecommendationWalkJob? job;
  final bool loaded, busy, automatic;
  final VoidCallback onLoad, onStart, onStep, onBatch, onPause, onCancel;
  const AcademyRecommendationWalkControls(
      {super.key,
      required this.job,
      required this.loaded,
      required this.busy,
      required this.automatic,
      required this.onLoad,
      required this.onStart,
      required this.onStep,
      required this.onBatch,
      required this.onPause,
      required this.onCancel});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OutlinedButton.icon(
                onPressed: busy ? null : onLoad,
                icon: const Icon(Icons.refresh),
                label: const Text('استعراض حالة المهمة المحفوظة')),
            FilledButton.icon(
                onPressed: busy || !loaded ? null : onStart,
                icon: const Icon(Icons.play_circle_outline),
                label:
                    Text(job == null ? 'بدء مسح التسجيلات' : 'بدء جولة جديدة')),
            if (job?.scanning == true) ...[
              OutlinedButton(
                  onPressed: busy ? null : onStep,
                  child: const Text('تنفيذ الخطوة التالية')),
              FilledButton(
                  onPressed: busy ? null : onBatch,
                  child: const Text('تشغيل حتى 5 خطوات متتالية')),
              OutlinedButton(
                  onPressed: busy ? null : onCancel,
                  child: const Text('إلغاء الجولة'))
            ],
            if (automatic)
              OutlinedButton(
                  onPressed: onPause,
                  child: const Text('إيقاف بعد الطلب الجاري')),
            const Text(
                'التشغيل المتتالي اليدوي يعمل أثناء بقاء الشاشة مفتوحة. لتشغيل الخادم في الخلفية استخدم شاشة التحكم المستقلة.')
          ])));
}
