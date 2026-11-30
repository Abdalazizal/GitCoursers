import '../../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';

class AcademyDirectoryPageList extends StatelessWidget {
  const AcademyDirectoryPageList(
      {super.key,
      required this.rows,
      required this.busy,
      required this.more,
      required this.onSelect,
      required this.onMore});
  final List<Map<String, dynamic>> rows;
  final bool busy, more;
  final ValueChanged<Map<String, dynamic>> onSelect;
  final VoidCallback onMore;
  @override
  Widget build(BuildContext context) => Column(children: [
        if (rows.isEmpty && !busy)
          const ListTile(
              title: HorizonInlineEmpty(
                  'لا توجد نتائج مؤهلة في الصفحات المفحوصة.')),
        for (final row in rows)
          Card(
              child: ListTile(
                  enabled: !busy,
                  title: Text(row['title'] as String),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => onSelect(row))),
        if (more)
          OutlinedButton(
              onPressed: busy ? null : onMore,
              child: const Text('متابعة البحث في الصفحة التالية'))
      ]);
}
