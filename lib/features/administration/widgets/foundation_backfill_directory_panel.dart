import 'package:flutter/material.dart';

class FoundationBackfillDirectoryPanel extends StatelessWidget {
  const FoundationBackfillDirectoryPanel(
      {super.key,
      required this.title,
      required this.rows,
      required this.idKey,
      required this.onSelect,
      required this.onMore,
      required this.hasMore,
      required this.busy});
  final String title, idKey;
  final List<Map<String, dynamic>> rows;
  final ValueChanged<String> onSelect;
  final VoidCallback onMore;
  final bool hasMore, busy;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (rows.isEmpty) const Text('لا نتائج مطابقة في الصفحة الحالية.'),
            for (final row in rows)
              ListTile(
                  title: Text('${row['title']}'),
                  subtitle: Text('${row[idKey]}'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: busy ? null : () => onSelect(row[idKey] as String)),
            if (hasMore)
              OutlinedButton(
                  onPressed: busy ? null : onMore,
                  child: const Text('الصفحة التالية'))
          ])));
}
