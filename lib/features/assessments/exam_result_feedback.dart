import 'package:flutter/material.dart';

/// Only the student's published grade is passed to this view.
class ExamResultFeedback extends StatelessWidget {
  const ExamResultFeedback(
      {super.key,
      required this.data,
      required this.questions,
      required this.officialRevision});

  final Map<String, dynamic> data;
  final List<Map<String, dynamic>> questions;
  final int officialRevision;

  @override
  Widget build(BuildContext context) {
    final items = data['items'];
    final outcomes = data['outcomes'];
    if (data['officialRevision'] != officialRevision ||
        items is! List ||
        outcomes is! List ||
        items.length != questions.length) {
      return const SizedBox.shrink();
    }
    final lines = <Widget>[];
    for (var i = 0; i < questions.length; i++) {
      final row = items[i];
      final q = questions[i];
      if (row is! Map ||
          row['id'] != q['id'] ||
          row['possible'] != q['points'] ||
          !_validPoints(row)) {
        return const SizedBox.shrink();
      }
      lines.add(ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${i + 1}. ${q['stem']}'),
          subtitle: Text('${row['earned']} من ${row['possible']}')));
    }
    final outcomeRows = <Widget>[];
    for (final row in outcomes) {
      if (row is! Map ||
          row['id'] is! String ||
          row['questions'] is! int ||
          (row['questions'] as int) < 1 ||
          !_validPoints(row)) {
        return const SizedBox.shrink();
      }
      outcomeRows.add(ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${row['id']}'),
          subtitle: Text(
              "${row['earned']} من ${row['possible']} • عدد الأسئلة ${row['questions']}")));
    }
    return ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('تفصيل درجاتي المعتمدة'),
        subtitle: Text('إصدار النتيجة $officialRevision'),
        children: [
          ...lines,
          if (outcomeRows.isNotEmpty) ...[
            Text('أدائي في نواتج هذا الاختبار',
                style: Theme.of(context).textTheme.titleMedium),
            ...outcomeRows,
          ],
        ]);
  }

  bool _validPoints(Map row) {
    final earned = row['earned'];
    final possible = row['possible'];
    return earned is int &&
        possible is int &&
        possible > 0 &&
        earned >= 0 &&
        earned <= possible;
  }
}
