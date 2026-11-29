import 'package:flutter/material.dart';
import 'assistant_quota_status_model.dart';

class AssistantQuotaCard extends StatelessWidget {
  const AssistantQuotaCard({super.key, required this.status});
  final AssistantQuotaStatusModel? status;
  Widget _meter(BuildContext context, String name, int remaining, int maximum) {
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$name: $remaining / $maximum',
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 5),
          Semantics(
              label: name,
              value: '$remaining من $maximum',
              child: LinearProgressIndicator(
                  value: maximum == 0 ? 0 : remaining / maximum))
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final s = status;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('الحصة المتبقية',
                  style: Theme.of(context).textTheme.titleMedium),
              if (s == null)
                const Text('تعذر تحديث الحصة.')
              else ...[
                Text('${s.dayUtc} UTC'),
                _meter(context, 'بحث محلي', s.localRemaining,
                    s.policy.localEnabled ? s.policy.localDailyLimit : 0),
                _meter(context, 'مزود خارجي', s.externalRemaining,
                    s.policy.externalEnabled ? s.policy.dailyLimit : 0)
              ],
              const Text('الحصة تقديرية حتى لحظة حجز الطلب في الخادم.')
            ])));
  }
}
