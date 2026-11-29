import 'package:flutter/material.dart';

class AssistantUsagePanel extends StatelessWidget {
  const AssistantUsagePanel({super.key, required this.usage});
  final Map<String, dynamic> usage;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الاستخدام المحجوز خلال الفترة',
                style: Theme.of(context).textTheme.titleMedium),
            Text(
                'طلبات خارجية: ${usage['externalTotal']} • بحث محلي: ${usage['localTotal']}'),
            const Text(
                'هذه أعداد الحجوزات منذ الإصدار الجديد؛ تشمل الطلبات الفاشلة وليست فاتورة المزود.'),
            if (usage['items'] is List)
              for (final item in usage['items'] as List)
                if (item is Map)
                  ListTile(
                      dense: true,
                      title: Text('${item['day']} UTC'),
                      subtitle: Text(
                          'خارجي ${item['external']} • محلي ${item['local']}')),
          ])));
}
