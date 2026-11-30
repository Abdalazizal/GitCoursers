import '../../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import 'package:flutter/material.dart';

/// Filters only the issues actually returned by the server (not the unseen tail).
class FoundationReadinessIssueFilter extends StatelessWidget {
  const FoundationReadinessIssueFilter(
      {super.key,
      required this.issues,
      required this.labels,
      required this.section,
      required this.query,
      required this.onSection,
      required this.onQuery,
      required this.truncated});
  final List<Map> issues;
  final Map<String, String> labels;
  final String section, query;
  final ValueChanged<String> onSection, onQuery;
  final bool truncated;
  static List<Map> select(List<Map> issues, Map<String, String> labels,
      String section, String query) {
    final q = query.trim().toLowerCase();
    return issues.where((r) {
      if (section != 'all' && r['section'] != section) return false;
      return q.isEmpty ||
          [r['code'], r['id'], r['section'], labels[r['section']]]
              .any((v) => (v?.toString() ?? '').toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = select(issues, labels, section, query);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('تفاصيل المشكلات', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      AcademyDropdownFormField<String>(
          isExpanded: true,
          key: ValueKey(section),
          initialValue: section,
          decoration: const InputDecoration(labelText: 'القسم'),
          items: [
            const DropdownMenuItem(value: 'all', child: Text('جميع الأقسام')),
            for (final e in labels.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value))
          ],
          onChanged: (v) => onSection(v ?? 'all')),
      const SizedBox(height: 12),
      TextFormField(
          inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
          initialValue: query,
          onChanged: onQuery,
          decoration: const InputDecoration(
              labelText: 'بحث بالرمز أو المعرف أو القسم',
              prefixIcon: Icon(Icons.search))),
      const SizedBox(height: 8),
      Text(
          'النتائج المطابقة: ${visible.length} من ${issues.length} مشكلة محمّلة'),
      if (truncated)
        const Text(
            'البحث في أول 200 مشكلة فقط؛ العدد الإجمالي يشمل المشكلات الأخرى.'),
      if (visible.isEmpty)
        const Card(
            child: ListTile(
                leading: Icon(Icons.search_off),
                title: Text('لا توجد نتائج مطابقة ضمن القائمة المحمّلة'))),
      for (final item in visible)
        Card(
            child: ListTile(
                leading: const Icon(Icons.warning_amber),
                title: Text('${item['code']}'),
                subtitle: SelectableText(
                    '${labels[item['section']] ?? item['section']} • ${item['id'] ?? 'علاقة عامة'}'))),
    ]);
  }
}
