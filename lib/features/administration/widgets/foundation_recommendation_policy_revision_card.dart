import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_policy_revision.dart';

class FoundationRecommendationPolicyRevisionCard extends StatelessWidget {
  final AcademyRecommendationPolicyRevision row;
  final VoidCallback? onRestore;
  const FoundationRecommendationPolicyRevisionCard(
      {super.key, required this.row, this.onRestore});
  @override
  Widget build(BuildContext context) {
    final p = row.policy;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('المراجعة ${p.revision}',
                  style: Theme.of(context).textTheme.titleMedium),
              Text(
                  'المسح: ${p.enabled ? "مفعّل" : "متوقف"} • الخلفية: ${p.automaticAllowed ? "مسموحة" : "متوقفة"}'),
              Text(
                  'الحصة ${p.dailyStarts} | الاحتفاظ ${p.retentionDays} يومًا'),
              Text('المسؤول: ${row.actor}'),
              Text('السبب: ${row.reason}'),
              Text(DateTime.fromMillisecondsSinceEpoch(row.updatedAtMs)
                  .toLocal()
                  .toString()),
              OutlinedButton(
                  onPressed: onRestore,
                  child: const Text('استعادة القيم كمراجعة جديدة'))
            ])));
  }
}
