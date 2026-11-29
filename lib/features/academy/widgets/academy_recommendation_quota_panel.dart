import 'package:flutter/material.dart';
import '../../../core/academy/academy_saved_recommendation_response.dart';

class AcademyRecommendationQuotaPanel extends StatelessWidget {
  final AcademySavedRecommendationResponse data;
  const AcademyRecommendationQuotaPanel({super.key, required this.data});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                'الحصة المتبقية: ${data.quota.remaining} من ${data.quota.limit} جولات'),
            LinearProgressIndicator(
                value: data.quota.remaining / data.quota.limit),
            Text(
                'تجدد الحصة عند ${DateTime.fromMillisecondsSinceEpoch(data.quota.resetsAtMs, isUtc: true).toIso8601String()} UTC'),
            Text(
                'سياسة حفظ الجولة الجديدة: ${data.policy.retentionDays} يومًا'),
            Text(data.policy.enabled
                ? 'المسح مسموح وفق السياسة'
                : 'المسح متوقف مؤسسيًا؛ يمكن مراجعة النتائج السابقة')
          ])));
}
