import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_archive_entry.dart';

class AcademyRecommendationArchiveEntryCard extends StatelessWidget {
  final AcademyRecommendationArchiveEntry entry;
  final VoidCallback? onOpen, onDelete;
  const AcademyRecommendationArchiveEntryCard(
      {super.key, required this.entry, this.onOpen, this.onDelete});
  @override
  Widget build(BuildContext context) => Card(
      child: ListTile(
          title: Text('${entry.label} • ${entry.items} توصية'),
          subtitle: Text(
              'حفظ: ${DateTime.fromMillisecondsSinceEpoch(entry.archivedAtMs).toLocal()}\nانتهاء: ${DateTime.fromMillisecondsSinceEpoch(entry.expiresAtMs).toLocal()}\nمرات الإغفال: ${entry.omitted}'),
          onTap: onOpen,
          trailing: IconButton(
              tooltip: 'حذف النسخة المؤرشفة',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline))));
}
