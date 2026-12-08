import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';

/// Advisory metrics returned by the exam preview; never gates publication.
class ExamQualityCard extends StatelessWidget {
  const ExamQualityCard({super.key, required this.quality});
  final Map quality;

  String _percent(Object? value) =>
      value is num ? '$value٪' : 'غير قابل للحساب';
  String _issue(Map issue) {
    final index = issue['questionIndex'];
    final question =
        index is int && index >= 0 ? 'السؤال ${index + 1}' : 'سؤال';
    switch (issue['code']) {
      case 'question_without_outcome':
        return '$question: غير مرتبط بمخرج تعلم';
      case 'question_with_undeclared_outcome':
        return '$question: مرتبط بمخرج غير معلن';
      case 'question_without_positive_points':
        return '$question: لا يحمل نقاطًا موجبة';
      case 'duplicate_question_stem':
        return '$question: نص مكرر لسؤال سابق';
      case 'uncovered_outcome':
        return 'مخرج غير مغطى: ${issue['outcomeId'] ?? 'غير محدد'}';
      default:
        return 'تنبيه جودة غير معروف';
    }
  }

  @override
  Widget build(BuildContext context) {
    final raw = quality['issues'];
    final issues = raw is List ? raw.whereType<Map>().toList() : <Map>[];
    final affected = issues
        .map((i) => i['questionIndex'])
        .whereType<int>()
        .where((i) => i >= 0)
        .toSet()
        .length;
    final counts = <String, int>{};
    for (final issue in issues) {
      final code = issue['code'];
      if (code is String) counts[code] = (counts[code] ?? 0) + 1;
    }
    const labels = <String, String>{
      'question_without_outcome': 'أسئلة بلا مخرج',
      'question_with_undeclared_outcome': 'أسئلة بمخرج غير معلن',
      'question_without_positive_points': 'أسئلة بلا نقاط موجبة',
      'uncovered_outcome': 'مخرجات غير مغطاة',
      'duplicate_question_stem': 'نصوص أسئلة مكررة',
    };
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('جودة الاختبار',
                    style: Theme.of(context).textTheme.titleMedium),
                const Text('مؤشرات إرشادية لا تمنع النشر.'),
                Text(
                    'تغطية المخرجات: ${_percent(quality['outcomeCoveragePercent'])}'),
                Text(
                    'محاذاة الأسئلة: ${_percent(quality['questionAlignmentPercent'])}'),
                Text(
                    'محاذاة النقاط: ${_percent(quality['pointAlignmentPercent'])}'),
                if (raw is List) ...[
                  const SizedBox(height: 8),
                  HorizonFlow(spacing: 8, runSpacing: 4, children: [
                    HorizonInfoChip(
                        label: Text('إجمالي التنبيهات: ${issues.length}')),
                    HorizonInfoChip(label: Text('الأسئلة المتأثرة: $affected')),
                    for (final entry in counts.entries)
                      HorizonInfoChip(
                          label: Text(
                              '${labels[entry.key] ?? entry.key}: ${entry.value}')),
                  ]),
                ],
                if (issues.isNotEmpty)
                  ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text('تنبيهات الجودة (${issues.length})'),
                      children: [
                        for (final issue in issues)
                          ListTile(
                              dense: true,
                              leading: const Icon(Icons.info_outline),
                              title: Text(_issue(issue)))
                      ]),
                if (raw is List && issues.isEmpty)
                  const HorizonInlineEmpty('لا توجد تنبيهات جودة مسجلة.'),
              ],
            )));
  }
}
